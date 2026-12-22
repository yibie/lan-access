# 007 — Cooperative foreground launcher

Disposable guests only. Build with bash build.sh. pair.py expects two fresh
lan007a/b Tart clones. Only the socketpair joins their NICs. Assign en0
10.77.0.1 and .2/24 respectively. On b run nc -lk 41882. In a extract
Probe/probe.zip to /Applications and copy Helper into ~/lan007. Set phase
there to start (no newline). Open LANProbe.app via LaunchServices with
--args --guest. Do not execute the probes on a physical Mac.

Use guest UI to deny, allow, revoke and allow. After each decision label
phase and sample the last two lines per role plus an independent nc control.
Each attempt uses a new TCP connection. See evidence.log and guest.txt.
Set phase to stop; verify EOF markers and absent PIDs. Archive markers and
logs, restart and repeat with abrupt termination of the verified test host.

One run. Not evidence about existing sockets, independent launchd services,
uncooperative clients, or the system's internal responsible identity.
The sample starts workers even when denied to measure denial. Product
adapters should require explicit consent, foreground operation, separate
readiness tests and a verified stop contract. No production integration.
