# LAN Access — PoC 002

Arm64 macOS AppKit host and two nested Swift helpers. No installed service.
baseline.log is historical PoC 001 (gateway, inconclusive).
poc002.log records an undecided/blocked baseline, NOT explicit user denial.
Control nc succeeded; host and helpers reported localNetworkDenied, also
after early exit on helper retry. Waiting callbacks may repeat. No inference
about allowed access, revocation, or third-party services.

## Disposable guest reproduction
Build with bash build.sh. Use two new disposable Tart Tahoe clones named
lan002a and lan002b only. Run python3 pair.py; the socket pair connects
only these guests. A now uses a visible guest console for manual decisions.
In A and B respectively add temporary en0 aliases 10.77.0.1/24 and
10.77.0.2/24 with sudo ifconfig en0 alias inside the guests only.
In B run nc -lk 41882. Run guest.sh inside A via tart exec using Bash.
Use only the guest system UI to choose consent; rerun with a settled
decision after each change. Compare both lifecycle cases and control.
Use a fresh clone to distinguish initial refusal from revocation.
Stop and delete only the two disposable clones afterward.
