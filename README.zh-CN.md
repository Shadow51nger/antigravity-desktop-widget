# Antigravity Desktop Widget

> 一个**100% 本地只读、零封号风险**的 Google Antigravity 原生桌面小组件与右上角极简菜单栏监控器——以干净的参考工程 + **BYOA（自带 Agent 适配）** 蓝图模式提供。

[English](README.md) · [简体中文](README.zh-CN.md) · [Agent 自助适配手册 (`AGENT_ADAPT.md`)](AGENT_ADAPT.md)

<p align="center">
  <img src="assets/preview-zh.png" alt="Antigravity Desktop Widget 桌面预览" width="100%" />
</p>

---

## 项目定位与适用人群

本项目聚焦一个清晰、克制的需求：**在不牺牲账号安全与桌面专注度的前提下，随时瞥一眼 Antigravity 的实时用量。**

### 适合谁用
- **重视账号合规与本地安全的 Antigravity 用户**：希望实时查看滚动 24h 消耗与 5h/7d 刷新节奏，但明确拒绝 OAuth 凭据提取、未公开本地 RPC 探测或 CDP 注入。
- **macOS 桌面原生体验偏好者**：希望小组件像 Apple 原生小组件一样**嵌入桌面底层**、不挡任何窗口也不影响调度，并在右上角菜单栏保留一个极窄的快捷入口。
- **Agent-Native 开发者**：认可“把干净的参考工程与数据契约交给自己的 Coding Agent，按本机环境自行微调”的工作流。

### 推荐环境与实测基线

| 维度 | 推荐 / 实测基线 | 说明 |
| :--- | :--- | :--- |
| **参考实现目标系统** | **macOS 14 Sonoma 及以上**（已在 macOS 26/27 实测） | 基于系统原生 AppKit + SwiftUI（`NSVisualEffectView`、`kCGDesktopIconWindowLevel + 2`） |
| **芯片架构** | **Apple Silicon (`arm64`)** 首选；兼容 Intel (`x86_64`) | `build.sh` 自动按 `uname -m` 匹配目标架构 |
| **编译环境** | 仅需 **Xcode Command Line Tools**（`swiftc`） | 零 npm / Node / Electron 依赖，无需安装完整 Xcode |
| **覆盖的 Antigravity 形态** | **Antigravity 2.0 桌面端** / **IDE** / **CLI** | 只读标准 `~/.gemini/*/brain/<id>/.system_generated/logs/transcript.jsonl` |
| **Windows / Linux** | **交由你的 Agent 自行移植** | 本仓库不提供预构建二进制；`AGENT_ADAPT.md` 已给出完整本地数据契约与移植要点 |

---

## 为什么坚持纯本地只读？

常见第三方监控工具多依赖读取 OAuth 凭据、调用未公开本地 Language Server RPC，或为宿主加上 `--remote-debugging-port` 进行 CDP 注入。本项目有意识地选择了**零风险合规与极低资源占用**的架构取舍：

| 对比维度 | 常见第三方监控插件 | 本项目 |
| :--- | :---: | :---: |
| 仅只读本地 `transcript.jsonl` | 部分 | **是（100% 本地只读）** |
| 触碰 OAuth / 提取二进制密钥 / 直连云端 | 部分存在高风险 | **绝不触碰** |
| 探测未公开本地 RPC / `csrfToken` | 普遍依赖 | **绝不触碰** |
| 开启 `--remote-debugging-port` / CDP 注入 | 普遍依赖 | **绝不触碰** |
| 联网请求 | 有 | **零网络请求（纯离线）** |
| 桌面形态 | 悬浮窗 / 注入宿主顶栏 | **原生嵌入 macOS 桌面小组件图层** |
| 运行时依赖 | Node / npm / Electron | **零外部依赖（原生 Swift 编译产物）** |

### 核心特性
- **真正嵌入桌面底层**：与 macOS 原生「通知中心」桌面小组件位于完全相同的窗口层级（`kCGDesktopIconWindowLevel + 2`），始终处于普通应用窗口之下，不占 Dock、不参与 `Cmd+Tab` 与窗口调度，磨砂玻璃自然融入左上角 Apple 小组件，支持直接拖拽定位。
- **5h / 7d 双进度圆环 + 明确刷新周期比**：`Gemini Models` 与 `Claude & GPT` 均提供独立的 **5h** 与 **7d** 进度圆环和细进度条，并直接以 `剩余时间 / 周期`（如 `4h22m / 5h 后刷新`、`6d23h / 7d 后刷新`）展示双周期刷新进度。
- **右上角极简菜单栏入口**：仅占一个动态彩色迷你圆环 + 单项极简数值（可切换 `5h 最低余量 %` / `7d 最低余量 %` / `24h Token`），左键展开详情面板、右键快捷操作。
- **多会话并行可靠的 24h & 7d 统计**：主动舍弃在多聊天窗口切换时极易跳动失真的“单一会话上下文”，聚焦全会话聚合的滚动 **24 小时** / **7 天**总 Token、综合缓存命中率与各模型消耗明细。
- **一键按官方 % 校准**：在菜单栏弹出面板填入一次官方 `Settings → Models` 页面看到的剩余百分比，即可自动反推并贴合你当前账号的配额刻度。

---

## 快速开始

### 方式一：交给你的 Agent 自助适配（推荐 — BYOA 工作流）

与其为不同分辨率、已有桌面小组件排布、系统版本和套餐档位维护沉重的通用安装包，本仓库以**参考蓝图 + `AGENT_ADAPT.md` 适配规范**的形式交付，让每个用户自己的 Agent 完成“最后一公里”的本机定制。

直接复制下面这句话发给你的 Antigravity / Claude Code / Cursor：

```text
克隆 https://github.com/Shadow51nger/antigravity-desktop-widget，阅读 AGENT_ADAPT.md，根据我这台电脑的系统、桌面小组件排布和本地日志帮我适配、编译并安装好。
```

### 方式二：macOS 直接本地编译

仅需 macOS 14+ 与系统命令行工具（`xcode-select --install`）：

```bash
git clone https://github.com/Shadow51nger/antigravity-desktop-widget.git
cd antigravity-desktop-widget
chmod +x build.sh
./build.sh
open ~/Applications/AntigravityUsageWidget.app
```

---

## 数据边界说明

坚持 **100% 本地只读、零网络** 带来的明确边界：
- **精确数据**：全会话汇总的滚动 24h / 7d Token 总量、综合缓存命中率、调用轮次及各模型明细均直接来自本地日志，100% 精确；
- **可校准估算数据**：由于服务端配额上限不会落盘到本地，5h / 7d 剩余百分比基于本机加权消耗（`input + output + 0.1 × cache_read`）计算，并支持在面板内随时对照官方页面一键校准；
- **单机范围**：同一账号在其他设备上产生的消耗不会出现在本机日志中。

---

## 维护方式与开源协议

本仓库定位为**轻量、清晰、可审计的参考工程与 Agent 适配蓝图**，而非面面俱到的跨平台成品软件；基础架构与数据契约保持干净克制，个性化适配与后续演进建议直接交由你自己的 Agent 完成。

采用 [MIT License](LICENSE) 开源。
