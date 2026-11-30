import Foundation

final class TranscriptScanner: @unchecked Sendable {
    private struct CachedFile {
        let mtime: TimeInterval
        let size: UInt64
        let records: [UsageStepRecord]
    }

    private let fm = FileManager.default
    private var cache: [String: CachedFile] = [:]
    private let queue = DispatchQueue(label: "com.local.antigravity-usage-widget.scanner", qos: .utility)

    private lazy var brainRoots: [URL] = {
        let home = fm.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent(".gemini/antigravity/brain"),
            home.appendingPathComponent(".gemini/antigravity-cli/brain"),
            home.appendingPathComponent(".gemini/antigravity-ide/brain"),
        ]
    }()

    func scanAsync(completion: @escaping @Sendable (UsageSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            let snapshot = self.scanSync()
            completion(snapshot)
        }
    }

    private func classifyGroup(_ model: String) -> ModelGroup {
        let lower = model.lowercased()
        if lower.contains("gemini") || lower.contains("argon") || lower.contains("carbon") || lower.contains("neon") || lower.contains("hydrogen") {
            return .gemini
        }
        return .claudeGpt
    }

    private func parseFile(url: URL, conversationId: String) -> [UsageStepRecord] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let content = String(data: data, encoding: .utf8) else {
            return []
        }

        var results: [UsageStepRecord] = []
        results.reserveCapacity(64)

        let fFrac = ISO8601DateFormatter()
        fFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fPlain = ISO8601DateFormatter()
        fPlain.formatOptions = [.withInternetDateTime]

        for rawLine in content.split(separator: "\n", omittingEmptySubsequences: true) {
            if !rawLine.contains("input_tokens") && !rawLine.contains("output_tokens") {
                continue
            }
            guard let lineData = rawLine.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }

            let inTok = (obj["input_tokens"] as? NSNumber)?.int64Value ?? 0
            let cacheTok = (obj["cache_read_tokens"] as? NSNumber)?.int64Value ?? 0
            let outTok = (obj["output_tokens"] as? NSNumber)?.int64Value ?? 0
            if inTok == 0 && cacheTok == 0 && outTok == 0 {
                continue
            }

            let model = (obj["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "unknown"
            let status = (obj["status"] as? String) ?? ""
            let tsStr = (obj["created_at"] as? String) ?? ""
            guard let ts = fFrac.date(from: tsStr) ?? fPlain.date(from: tsStr) else {
                continue
            }

            results.append(UsageStepRecord(
                conversationId: conversationId,
                timestamp: ts,
                model: model,
                group: classifyGroup(model),
                inputTokens: inTok,
                cacheReadTokens: cacheTok,
                outputTokens: outTok,
                status: status
            ))
        }
        return results
    }

    private func discoverTranscriptFiles() -> [(url: URL, convId: String)] {
        var found: [(URL, String)] = []
        var seenPaths = Set<String>()

        for root in brainRoots {
            guard fm.fileExists(atPath: root.path),
                  let entries = try? fm.contentsOfDirectory(
                      at: root,
                      includingPropertiesForKeys: [.isDirectoryKey],
                      options: [.skipsHiddenFiles]
                  ) else {
                continue
            }

            for dir in entries {
                let candidate = dir
                    .appendingPathComponent(".system_generated")
                    .appendingPathComponent("logs")
                    .appendingPathComponent("transcript.jsonl")
                let path = candidate.path
                if !seenPaths.contains(path), fm.fileExists(atPath: path) {
                    seenPaths.insert(path)
                    found.append((candidate, dir.lastPathComponent))
                }
            }
        }
        return found
    }

    /// Simulates Antigravity's fixed-duration quota cycle triggered by the first request in each window.
    /// Once `now >= cycleEnd`, the cycle has refreshed and usage resets to 0 until the next request.
    private func computeFixedCycleStats(
        records: [UsageStepRecord],
        duration: TimeInterval,
        now: Date
    ) -> GroupWindowStats {
        guard !records.isEmpty else { return GroupWindowStats() }

        var cycleStart: Date? = nil
        var cycleEnd: Date? = nil
        var stats = GroupWindowStats()

        for rec in records {
            if let end = cycleEnd, rec.timestamp < end {
                stats.add(rec)
            } else {
                cycleStart = rec.timestamp
                cycleEnd = rec.timestamp.addingTimeInterval(duration)
                stats = GroupWindowStats()
                stats.cycleStart = cycleStart
                stats.cycleEnd = cycleEnd
                stats.add(rec)
            }
        }

        // If the most recent cycle already expired before `now`, quota has refreshed
        if let end = stats.cycleEnd, now >= end {
            return GroupWindowStats()
        }
        return stats
    }

    private func scanSync() -> UsageSnapshot {
        let now = Date()
        let cutoff24h = now.addingTimeInterval(-24 * 3600)
        let cutoff7d = now.addingTimeInterval(-7 * 86400)
        let liveCutoff = now.addingTimeInterval(-15 * 60)

        let files = discoverTranscriptFiles()
        var currentPaths = Set<String>()
        var allRecords: [UsageStepRecord] = []
        var convRecordsMap: [String: [UsageStepRecord]] = [:]

        for (url, convId) in files {
            let path = url.path
            currentPaths.insert(path)

            guard let attrs = try? fm.attributesOfItem(atPath: path) else { continue }
            let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0

            let records: [UsageStepRecord]
            if let cached = cache[path], cached.mtime == mtime, cached.size == size {
                records = cached.records
            } else {
                records = parseFile(url: url, conversationId: convId)
                cache[path] = CachedFile(mtime: mtime, size: size, records: records)
            }

            if !records.isEmpty {
                allRecords.append(contentsOf: records)
                convRecordsMap[convId, default: []].append(contentsOf: records)
            }
        }

        for key in Array(cache.keys) where !currentPaths.contains(key) {
            cache.removeValue(forKey: key)
        }

        // Sort chronologically for exact fixed-cycle simulation
        allRecords.sort { $0.timestamp < $1.timestamp }

        let geminiRecs = allRecords.filter { $0.group == .gemini }
        let claudeRecs = allRecords.filter { $0.group == .claudeGpt }

        var snapshot = UsageSnapshot()
        snapshot.lastUpdated = now
        snapshot.scannedFilesCount = files.count

        // Fixed 5h and 7d quota cycles with estimated refresh timestamps
        snapshot.gemini5h = computeFixedCycleStats(records: geminiRecs, duration: 5 * 3600, now: now)
        snapshot.gemini7d = computeFixedCycleStats(records: geminiRecs, duration: 7 * 86400, now: now)
        snapshot.claude5h = computeFixedCycleStats(records: claudeRecs, duration: 5 * 3600, now: now)
        snapshot.claude7d = computeFixedCycleStats(records: claudeRecs, duration: 7 * 86400, now: now)

        var activeConvSet = Set<String>()
        var breakdown24hMap: [String: (ModelGroup, Int, Int64, Int64, Int64, Int64)] = [:]
        var breakdown7dMap: [String: (ModelGroup, Int, Int64, Int64, Int64, Int64)] = [:]

        for rec in allRecords {
            if rec.timestamp >= liveCutoff {
                activeConvSet.insert(rec.conversationId)
            }

            if rec.timestamp >= cutoff7d {
                snapshot.weekTotalTokens += rec.totalTokens
                snapshot.weekCalls += 1

                var w = breakdown7dMap[rec.model] ?? (rec.group, 0, 0, 0, 0, 0)
                w.1 += 1
                w.2 += rec.inputTokens
                w.3 += rec.cacheReadTokens
                w.4 += rec.outputTokens
                w.5 += rec.effectiveBurnTokens
                breakdown7dMap[rec.model] = w
            }

            if rec.timestamp >= cutoff24h {
                snapshot.last24hTotalTokens += rec.totalTokens
                snapshot.last24hEffectiveTokens += rec.effectiveBurnTokens
                snapshot.last24hCalls += 1

                var d = breakdown24hMap[rec.model] ?? (rec.group, 0, 0, 0, 0, 0)
                d.1 += 1
                d.2 += rec.inputTokens
                d.3 += rec.cacheReadTokens
                d.4 += rec.outputTokens
                d.5 += rec.effectiveBurnTokens
                breakdown24hMap[rec.model] = d
            }
        }

        snapshot.activeConversationsCount = activeConvSet.count

        if let latest = allRecords.last {
            let convRecs = convRecordsMap[latest.conversationId] ?? [latest]
            let sessionTotal = convRecs.reduce(Int64(0)) { $0 + $1.totalTokens }
            let denom = max(Int64(1), latest.inputTokens + latest.cacheReadTokens)
            let hitRate = Double(latest.cacheReadTokens) / Double(denom)

            snapshot.activeSession = ActiveSessionInfo(
                conversationId: latest.conversationId,
                model: latest.model,
                group: latest.group,
                lastTimestamp: latest.timestamp,
                contextTokens: latest.contextTokens,
                contextLimit: UsageFormatter.contextLimitForModel(latest.model),
                cacheHitRate: hitRate,
                isLive: latest.timestamp >= liveCutoff,
                sessionSteps: convRecs.count,
                sessionTotalTokens: sessionTotal
            )
        }

        snapshot.modelBreakdown24h = breakdown24hMap.map { model, val in
            ModelBreakdownItem(
                model: model,
                group: val.0,
                calls: val.1,
                inputTokens: val.2,
                cacheReadTokens: val.3,
                outputTokens: val.4,
                effectiveBurnTokens: val.5
            )
        }.sorted { $0.effectiveBurnTokens > $1.effectiveBurnTokens }

        snapshot.modelBreakdown7d = breakdown7dMap.map { model, val in
            ModelBreakdownItem(
                model: model,
                group: val.0,
                calls: val.1,
                inputTokens: val.2,
                cacheReadTokens: val.3,
                outputTokens: val.4,
                effectiveBurnTokens: val.5
            )
        }.sorted { $0.effectiveBurnTokens > $1.effectiveBurnTokens }

        return snapshot
    }
}
