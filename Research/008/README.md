# 008 — runtime and ownership matrix

Offline research only, not bundled with LAN Access. Same isolated pair as
007 (replace 007 with 008 throughout). Use fresh local clones, read-only
Probe share, no clipboard. Build with bash build.sh; copy node and test.*
beside Helper in guest A. For the matrix use five/parent-only.sh as test.sh.
For lifecycle trials switch to five/test.sh (EOF watcher). The initial
Bash read-timeout prototype exited early and is excluded. Guest B listens
on TCP 41882 with nc -lk; no application payload. Socket success is
client-side evidence, not a server-attributed request or an existing session.

In A run the signed LANProbe with --guest via LaunchServices. Bootstrap
the same external Helper in the guest GUI domain with --guest agent,
RunAtLoad, label org.lan008.control (temporary plist, no KeepAlive).
Deny both prompts. Reopen clean workers before measurements. Use System
Settings inside the VM only. Label phase without newline after each change:
deny (00), allow (10), revoke (00), agentonly (01), both (11), again (10);
bits are LANProbe and Helper. Check a separate nc control and last two
samples per role after settling. python3 verify.py checks these checkpoints
and stable PIDs, not every connection. Native probes record NW reasons;
errno 65, EHOSTUNREACH and nc failure alone do not establish denial.

In the guest use life.sh worker, host, normal, slow in order. Inspect live
ps rows, not potentially stale log tails. SIGKILL is limited to the test
host/worker by recorded PID and executable check in the disposable guest.
Raw evidence includes aborted lifecycle attempts due to a stale shared
script expecting a removed agent.log, and retries. Use worker and final-*
sections. The repeat bootout is redundant after the first removal.
A startup Python timeout outside the stable matrix is not a denial.

## Adapter admission contract

- Require explicit user opt-in, verified executable identity, fixed arguments,
  single-instance lease and a fresh generation token. Never adopt by PID/name.
- Only accept foreground cooperative services. Check readiness independently
  of new-connection reachability; on denial show evidence, no alternate route.
- Require EOF on owner loss and a bounded shutdown acknowledgement covering
  descendants. On timeout retain ownership, block duplicate start, report
  pending shutdown; never signal unknown processes. Shell watcher is a test
  fixture, not proof of process identity.
- Reject daemonization for managed mode. Independent launchd jobs remain
  read-only. No assumption about other OS builds, real apps or existing sockets.

Observed: all foreground roles and detached Python tracked LANProbe at
the six checkpoints; the independent agent tracked Helper alone. The
detached process survived both crashes and normal exit until the fixture
end signal. Foreground roles disappeared. Duplicate launch was rejected;
slow leaf delayed completion past four seconds, then exited. Startup
also included a Swift 'other' outside the checkpoints. One VM pair only.
