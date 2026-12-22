# LAN Access 0.1.0 — development preview

Native macOS 15+ menu-bar application. Open Package.swift in Xcode.
Build the application bundle with `bash scripts/build.sh`, then run
`bash scripts/test.sh`. Open `out/LANAccess.app` rather than the raw
SwiftPM executable: the bundle contains the worker. Local ad-hoc signature
only. No installer, login item, elevation, telemetry or automatic network activity.

Open the network icon, then 打开管理窗口. Start the built-in offline worker
and inspect its session UUID and PID. Closing the window keeps the service.
安全退出 requests confirmation, closes the control pipe and waits for termination.
A timeout cancels quit. No signals are sent to unknown processes.

The MainActor manager serializes actions, tracks a Process handle and checks
generation IDs on callbacks. The worker holds a nonblocking exclusive lock
in its user temporary directory and exits at stdin EOF, including parent loss.
This contract applies only to the bundled worker, not arbitrary CLI tools.
The indicator reflects worker readiness, never LAN authorization.
Network diagnosis opens a single TCP connection only on request to a specified RFC 1918 IPv4 and port. No application payload. If the privacy prompt is pending, decide and retry. Results describe LAN Access only. No external discovery or adapters yet.

Tests use the packaged worker with a temporary directory. Run tests without
an existing development instance. Real network permission testing is confined
to disposable guests. Never execute archived probes on the physical host.

## External inspection
Choose a local app or a standalone 64-bit Mach-O in 外部诊断.
The inspector reads disk signature integrity (not notarization), LC_UUID
for modern little-endian slices, and up to 64 bundled helper candidates.
It matches visible same-user executable paths and current parent links.
It never reads command lines or environment variables. PID 1 is ambiguous:
a login service may be legitimate. No historical launch or privacy decision
can be derived from this snapshot. No automatic control or attachment.
The export is a whitelist of status and counts, not a dump of the screen.

Build synthetic fixtures with bash scripts/inspect-fixture.sh. Only run check
inside a disposable offline guest with fixture.zip extracted in /tmp.

Select 1–16 local targets. UUID matches across distinct paths indicate shared
binaries, not a privacy decision. Instance evidence ranks exact executable
paths above bundle containment above ancestry. User, machine and embedded
LaunchAgent declarations and embedded login apps are hints only. Neither
registration nor enabled state is inferred.

Offline guest GUI check: select Alpha alone (zero cross-target matches),
verify the embedded agent path and unknown login status, then select Alpha
and Bravo together (one shared UUID for copies of the same fixture).

### 0.1.0 foreground adapter preview

The Services form accepts a display name and local working directory for
one bundled offline adapter. The directory is not scanned by the worker.
The fixed foreground command takes a fresh session UUID, echoes it in its
readiness message and exits at stdin EOF. It has a separate instance lock.
The app checks visible matching processes and LaunchAgent hints before
confirmation. This snapshot is advisory; the lock arbitrates concurrent
starts. No arbitrary executable, shell arguments or existing service adoption.
The network test remains separate and describes LAN Access only.

After building, run bash scripts/foreground-fixture.sh. In an isolated
disposable arm64 guest only, extract out/fgqa/app.zip under /Applications
and run the copied check binary. Verify menu, foreground confirmation,
instance details, cancel and safe quit in the guest GUI.

### Service profiles (0.1.0 development preview)

Build with scripts/build.sh. The standalone out/LANAgent is a cooperative
test client, not a third-party tool. In a disposable guest select that
executable in 服务配置 and choose a working directory. Profiles are stored
locally under Application Support/org.lanaccess.desktop/services-v1.json.
No launch on load. Only one foreground slot is available. The menu-bar
checkmark means ready, not authorized. The adapter accepts only the same
SHA-256 as the bundled LANAgent. It checks visible processes and startup
hints before confirmation and repeats the content check before launch.
Use a trusted, non-shared path: path verification and execution are not
atomic. Do not run untrusted files or enable arbitrary commands.

Idle is offline. Verify takes one explicitly selected RFC1918 IPv4 endpoint
as process arguments (visible locally, not written to the profile). The
agent connects once before waiting for stdin EOF. A prompt may outlast
that attempt. After granting consent, stop and run the check again.
The separate 网络诊断 page still tests only the host.

Guest ProfileCheck writes a synthetic user profile. Run only in a clean
disposable VM with LANAccess.app in /Applications and the matching LANAgent
on the admin desktop. Never run against a real user profile.

### Typed adapter registry (0.1.0)

Old profiles without kind still mean LANAgent. Node requires the node code
identifier and the pinned Developer ID team; Python requires the canonical
Apple Command Line Tools python3 and Apple signature. Neither runtime is
bundled. Only use trusted local installations, not shared writable paths.
The registry is compiled into the app, not extensible from profile data.
The interpreter executes a fixed idle/one-shot probe, never a user script.
Python uses isolated mode without site initialization. Generic socket
failure does not prove local network denial. No secrets in arguments.

External inspection can prefill an unsaved runtime profile after verification
when no matching process or startup hint was found. This is conservative:
an unrelated Node process using the same interpreter can block launch.
Names are advisory only. Never stop an existing tool based on a name match.

Upstream boundaries (source review, no installed agent accessed):
- [Paseo CLI](https://github.com/getpaseo/paseo/blob/main/public-docs/cli.md):
  daemon run stays attached; daemon start supervises in background. A timeout
  is not a stop signal. Need instance-specific status and shutdown.
- [OpenClaw](https://github.com/openclaw/openclaw/blob/main/src/cli/gateway-cli/run.ts):
  gateway lock recovery and supervision are not a generic EOF protocol.
- [Codex](https://developers.openai.com/codex/app-server/) and
  [Python MCP](https://github.com/modelcontextprotocol/python-sdk/blob/main/src/mcp/server/stdio.py):
  structured transports need protocol-specific clients. No generic pipe takeover.

Only in fresh disposable guests: install the app, copy the matching LANAgent
and an official signed arm64 node to the admin desktop. Build guest harnesses
with scripts/foreground-fixture.sh. Run check, profilecheck, runtimecheck.
The last two replace synthetic profiles. With a private peer at
10.77.0.2:41882, runtimecheck --isolated-peer exercises both clients.
Launching via Tart and via the menu app can show different privacy prompts;
repeat manually from the app. Never infer an AI tool's authorization.

### AI tool adapters — 0.1.0 laboratory

ToolView is read-only. Pick the installed package root containing package.json,
not a user data directory. Name, version and entry presence are not authentication.
ToolAdapter defines version-specific foreground plans; no production start action.

Only use Tests/Guest/ToolCheck.swift in an offline disposable macOS guest.
Use anonymous registry downloads with separate explicit npm --prefix paths,
empty local manifests, no lifecycle scripts or user configuration. Never execute
third-party binaries on the host. The experiment used Node 24.24.0 arm64,
@getpaseo/cli 0.22.2 and openclaw 2026.12.17. Under /Users/admin/lab the
runtime is patch/bin/node and the npm prefixes are paseo and claw.
The launcher requires a read-only QA share with patch.tgz and --guest.
Each run creates fresh per-tool homes. No inherited credentials. Loopback
only, relay disabled, gateway uses a per-run random token. The harness never
publishes raw tool logs, keys or state. Destroy the guest after testing.

First HTTP response alone was insufficient: early Paseo shutdown returned 1
even with stop code 0 and worker exit 0. A second check six seconds later
followed by daemon stop --home finished cleanly twice. Not a general readiness
guarantee. OpenClaw exited after TERM to the child Process. A successful
HTTP response does not prove instance ownership. Before enabling management:
verify package provenance, bind listeners to child identities, validate health
payloads, handle owner loss, collision, retries and stop timeouts. No LAN
authorization or authenticated model calls were tested by these trials.
