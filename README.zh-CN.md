# LAN Access

[English](README.md) | **简体中文**

原生 macOS 15+ 菜单栏宿主应用，以稳定的签名应用身份托管本地 AI 工具服务，解决 macOS **本地网络（Local Network）** 权限不稳定或无法授权的问题。

> **当前版本：** [v0.1.0（公开预览版）](https://github.com/yibie/lan-access/releases/tag/v0.1.0) · 支持 macOS 15+（已在 Apple Silicon 实机验证）

---

## 为什么需要 LAN Access

在 macOS 15+ 上，直接通过终端、Node.js 或脚本启动的本地 AI 守护进程缺少稳定的签名应用身份，经常导致「系统设置 → 隐私与安全性 → 本地网络」无法正常弹窗、授权失效或反复重置。

**LAN Access** 作为原生签名的 macOS 应用壳，通过受控的 Supervisor / Custodian 生命周期托管本地服务，让受管服务稳定承接 LAN Access 的本地网络权限；在系统设置中切换权限开关时，运行中的服务实时生效，无需重启。

---

## 核心特性

- **服务级本地网络权限传递**：在「系统设置 → 隐私与安全性 → 本地网络」中允许、撤销或重新授权 **LAN Access**，运行中的受管服务进程在 PID 不变的情况下即时生效。
- **多工具并行运行**：Paseo 与 OpenClaw 各自拥有独立槽位、独占锁与启停控制；菜单栏「安全退出」可并行优雅停止全部受管槽位。
- **持久配置与已有目录复用**：
  - 默认使用托管持久目录（`~/Library/Application Support/LANAccess/Profiles/<tool>/state`），重启后保留配置与 OpenClaw Gateway Token。
  - 支持手动指定已有配置目录进行复用（若 `openclaw.json` 已包含 Token，不会覆盖原有密钥）。
  - 默认仅监听回环地址（`127.0.0.1`），支持自定义端口（`1024–65535`）。
- **安全生命周期与异常恢复**：启动前自动校验入口文件、最低兼容版本与端口占用；绝不抢占或强杀外部进程；若守护进程异常退出，界面提供向导复查锁、进程与端口并安全归档恢复。
- **中英双语界面**：默认跟随系统语言，可在「设置」页即时切换简体中文 / English；研发自检与外部诊断页面默认收纳在「显示高级与研发诊断页面」开关下。

---

## 支持的工具

| 工具 | 包名 | 最低兼容版本 | 默认回环端口 |
| :--- | :--- | :--- | :--- |
| **Paseo** | `@getpaseo/cli` | `0.22.2` | `26799` |
| **OpenClaw** | `openclaw` | `2026.12.17` | `28789` |

只读自动发现会检查常见本机安装目录（`~/Runtime`、`~/.npm-global`、`/opt/homebrew`、`/usr/local` 及 `~/.nvm/versions/node/*`），绝不执行 `npm` 或运行未确认的外部程序。

---

## 安装与使用

1. 前往 [Releases](https://github.com/yibie/lan-access/releases/tag/v0.1.0) 下载 `LANAccess-0.1.0.dmg`。
2. 打开镜像并将 `LAN Access.app` 拖入 `/Applications` 后启动。
3. 在「AI 工具」页选择或自动发现包含 `bin/node` 和对应工具包的可信运行时目录。
4. 确认配置目录与监听端口后点击启动；首次访问局域网时，在 macOS 系统弹窗中允许 **LAN Access** 访问本地网络。

---

## 从源码构建、测试与打包

```bash
# 构建 Release 应用包（out/LANAccess.app）
bash scripts/build.sh

# 运行单元测试与孤儿进程退出校验
bash scripts/test.sh

# 使用钥匙串中的 Developer ID 证书签名并打包 DMG（配置 NOTARY_PROFILE 时自动公证）
bash scripts/package.sh
```

> 若本地无 Developer ID 证书，可通过 `ALLOW_ADHOC=1 bash scripts/package.sh` 打包本地测试镜像。

---

## 安全与隐私边界

- **零遥测、零自动联网**：仅在用户主动触发检测或启动服务时发生网络行为。
- **启动前显式确认**：每次启动前展示实际执行的 `bin/node`、包路径、监听端口与配置目录。
- **不接管、不强杀外部进程**：检测到端口或锁冲突时直接阻断提示，不影响其他运行中的服务。
- **实验与验证归档**：历史机制验证日志与一次性虚拟机测试脚本保留在 [`Research/`](Research/README.md) 与 [`Tests/`](Tests/) 中。
