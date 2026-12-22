# LAN Access

**English** | [简体中文](README.zh-CN.md)

Native macOS 15+ menu-bar host that runs local AI tool daemons under a signed app identity so macOS **Local Network** permissions work reliably.

> **Current release:** [v0.1.0 (Public Preview)](https://github.com/yibie/lan-access/releases/tag/v0.1.0) · Requires macOS 15+ (Apple Silicon verified)

---

## Why LAN Access

On macOS 15+, local AI daemons launched directly from Terminal, Node.js, or shell scripts often lack a stable signed app identity, causing **System Settings → Privacy & Security → Local Network** permissions to fail, reset, or never trigger cleanly.

**LAN Access** provides a signed native macOS host bundle with isolated supervisor/custodian lifecycle management so managed services inherit LAN Access's Local Network authorization without restarting when permissions change.

---

## Key Features

- **Real Service-Level Local Network Permission**: Toggling **LAN Access** in *System Settings → Privacy & Security → Local Network* grants, revokes, and restores LAN access for running managed service processes in place (same PID, no restart required).
- **Parallel Multi-Slot Management**: Each supported tool runs in its own isolated slot with independent locks, status, and start/stop controls. *Safe Quit* stops all active managed slots cleanly in parallel.
- **Persistent State & Existing Config Reuse**:
  - Defaults to managed persistent directories (`~/Library/Application Support/LANAccess/Profiles/<tool>/state`) so settings and OpenClaw Gateway tokens persist across restarts.
  - Supports selecting an existing state directory (never overwrites an existing token inside `openclaw.json`).
  - Loopback-only by default (`127.0.0.1`), with customizable ports (`1024–65535`).
- **Safe Lifecycle & Recovery**: Verifies package entry, minimum compatible version, and port availability before launch; never kills or takes over external processes; provides guided verification and record archiving if a managed helper exits abnormally.
- **Bilingual UI (English & Simplified Chinese)**: Follows system language by default with instant in-app switching under **Settings**. Developer inspection and self-test pages stay hidden behind **Show Advanced & Lab Pages**.

---

## Supported Tools

| Tool | Package | Minimum Version | Default Loopback Port |
| :--- | :--- | :--- | :--- |
| **Paseo** | `@getpaseo/cli` | `0.22.2` | `26799` |
| **OpenClaw** | `openclaw` | `2026.12.17` | `28789` |

Read-only runtime auto-discovery checks common local prefixes (`~/Runtime`, `~/.npm-global`, `/opt/homebrew`, `/usr/local`, and `~/.nvm/versions/node/*`) without running `npm` or executing untrusted binaries.

---

## Installation

1. Download `LANAccess-0.1.0.dmg` from [Releases](https://github.com/yibie/lan-access/releases/tag/v0.1.0).
2. Drag `LAN Access.app` into `/Applications` and launch it.
3. Under **AI Tools**, select or auto-detect a trusted Node.js runtime prefix containing `bin/node` and your tool packages.
4. Review the state directory and loopback port, click **Start**, and allow **LAN Access** when macOS prompts for Local Network access.

---

## Build, Test & Package from Source

```bash
# Build Release app bundle (out/LANAccess.app)
bash scripts/build.sh

# Run unit tests and orphan-process exit check
bash scripts/test.sh

# Build Developer ID signed DMG (auto-detects keychain certificate; notarizes if NOTARY_PROFILE is set)
bash scripts/package.sh
```

> Use `ALLOW_ADHOC=1 bash scripts/package.sh` for local unsigned/ad-hoc DMG testing without a Developer ID certificate.

---

## Security & Privacy Boundaries

- **Zero telemetry / zero automatic network activity**: Network checks run only when explicitly triggered by the user.
- **Explicit confirmation before launch**: Displays the exact `bin/node`, package path, loopback port, and state directory before starting any tool.
- **No takeover or force-kill of external processes**: Port/lock conflicts block launch safely rather than terminating unknown processes.
- **Isolated testing**: Historical experiments, logs, and disposable VM harnesses live under [`Research/`](Research/README.md) and [`Tests/`](Tests/).
