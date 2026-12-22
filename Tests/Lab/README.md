# LAN Access Lab 0.1.0 — la11

Experimental only. build.sh links the production ToolAdapter into a separate
ad-hoc signed app. Do not launch on a physical Mac. No production launch
permission or takeover of existing instances. Keep npm resolution and installation
inside disposable guests only.

Run setup: two fresh guests connected only via pair.py, no default route.
Peer 10.77.0.2 runs peer.py; 10.77.0.1 uses /Applications/LANAccessLab.app
and fresh per-service homes. Clean guest fixtures: Node 24.24.0, Paseo CLI
0.22.2, OpenClaw 2026.12.17. No accounts. Use --guest for supervised
operation, --guest --baseline for direct launch. Only toggle LANAccessLab in
guest System Settings. Destroy both guests after each experiment.

probe.cjs preloads into real Node processes. Target sample.<pid> only after
matching the loopback listener (26799 Paseo, 28789 OpenClaw). The peer checks
synthetic labels and reports the PID supplied by the probe, not an authenticated
remote PID. This tests new TCP connections, not existing sessions or AI tasks.

Run python3 Tests/Lab/verify.py to check Research/Tools/la11*.log offline.
Baseline deny/allow/revoke/again: 809 and 804. Guarded guard/settled/restored:
1239 and 1235. Two trials each. Ignore initial (before decision), guardoff and
guardon (attempted switch did not turn on; visually confirmed off). Only
restored followed verified reauthorization. Independent guest control remained
reachable. Phase names reflect manual observations, not OS permission queries.

Normal exit closed both ports. Duplicate launch and occupied ports refused.
Killing baseline owner 1044 left both services listening after 9 seconds;
restart refused takeover. Cleaned those test instances separately. Killing
owner 1227 with supervisor 1229 closed the owner pipe and stopped both services.
This does not cover supervisor loss, startup races, PID reuse or atomic port
reservation. Keep production adapters read-only until separately validated.

## PoC 012
Run early12.sh only once in a new offline guest with the QA fixture share.
fault12.sh requires a separate prepared guest with empty journal and extracted
packages. The archived fault run also includes a preliminary FIFO experiment
stopped manually via the lab stop file; do not interpret it as EOF evidence.
Use anonymous pipes for cancellation. Killing the supervisor leaves listeners
alive. The marker blocks relaunch, not automatic recovery. Destroy the guest.
The early log shows premature scoped stop succeeding while Paseo remained.
After scoped cleanup and checking both ports, the retry used new homes and
waited for readiness before stopping. Both listeners closed despite nonzero
exit statuses. The readiness wait is bounded by iterations, not wall time.
Gate12 tests stale UUID on the same Process, not actual kernel PID reuse.
The port log covers existing listeners only, not atomic bind races.

## PoC 013
Use fault13.sh only in a disposable guest with fresh ~/lab, empty journal and
the same extracted archives as PoC 012. Identity13.swift is a separate guest
fixture compiled with LifecycleGate.swift. See Research/Tools/la13-run.log.
The supervisor delegates actual Process handles and lease to a custodian.
Supervisor death closes the anonymous pipe. Only the custodian stops its own
sessions. The JSON record contains launch-time evidence for direct children,
not nested daemon identities or a verified executable signature. Any record
left behind blocks new launches. No PID from disk can authorize a signal.
This does not repair simultaneous loss of both processes or custodian death.
Manager uses volatile snapshots for callbacks only. No production disk recovery.

## PoC 014
Use fault14.sh instead of fault13.sh in a new disconnected guest, with the same
fresh archive layout. Copy lifetime.cjs from QA to ~/lab before starting.
This lab build replaces the earlier network preload; do not use it to replay
PoC 011. Only the direct Node CLI attaches to its private stdin. On EOF the
Paseo CLI requests stop for its unique home and the gateway signals itself.
The custodian kill test is after readiness, not during startup. No automatic
recovery of arbitrary Node processes. A missing EOF handler or a process that
ignores shutdown remains a possible failure. The experiment requires a fresh
journal and isolated guest; destroy the guest afterward.

Compile Slot14.swift with LifecycleGate.swift and run only in the guest.
The app uses HelperSlot for direct cooperative foreground/self-test helpers.
Only an absent PID (ESRCH) permits archiving a valid single-helper snapshot.
This does not guarantee descendants are absent. Live, inaccessible or malformed
records block startup. Stale archives stay local. No signal is sent to an
external service. Lab multi-service records are not imported into the app.

## Integration 015
Build with scripts/build.sh. Inside a disposable offline guest only, extract
the clean Node distribution and package fixtures. Place bin/node under
~/Library/Application Support/LANAccess/Runtime and node_modules under
Runtime/paseo and Runtime/openclaw respectively. No account data. Check
versions and provenance separately: manifest matching is not authentication.
The guest smoke script expects LANAccess.app in ~/lab. The app launches one
tool at a time, using a fresh home each time. Data and events remain there
until the guest is destroyed. A remaining uncertain marker blocks relaunch;
the helper slot recheck does not remove that marker or adopt any daemon.
Only the explicit network panel probes LAN connectivity for the app.
The tool health endpoint tests loopback, not LAN permission. The QA build
opened the tools window and drove Manager programmatically; it did not click
the confirmation dialog or test the OS permission switch. Guest system
prompts obscured the window. Do not count this as complete GUI acceptance.

## Integration 016
Two isolated guests using pair.py with fresh names. Put bin/node and
{paseo,openclaw}/node_modules under ~/Runtime in guest A. Select ~/Runtime
in the real app and confirm the executable paths. State stays separate in
Application Support/LANAccess/Runtime. Guest B listens on 10.77.0.2:41882.
Manual GUI checks: permission prompt, allow, revoke, re-enable, reconnect;
choose directory and start/stop Paseo. Guest tools16.sh exercises both tools.
crash16.sh is destructive to these test instances only: run last in a clean
guest with the app under ~/lab. It expects uncertain records to remain after
custodian loss and relaunch to be blocked. Do not infer service-level network
authorization from app-level TCP checks. No real machine execution.
