#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export TEST_WORKER="$PWD/out/LANAccess.app/Contents/Helpers/LANWorker"
test -x "$TEST_WORKER"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
export TMPDIR="$d/"
swift test
python3 - <<'PY'
import os,subprocess,sys,time
# A disposable parent exits without closing the manager pipe explicitly.
parent = """
import os, subprocess
p=subprocess.Popen([os.environ['TEST_WORKER']], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
assert p.stdout.readline()==b'ready\\n'
print(p.pid, flush=True)
os._exit(42)
"""
r=subprocess.run([sys.executable,'-c',parent],stdout=subprocess.PIPE,timeout=10)
assert r.returncode==42
pid=int(r.stdout)
for _ in range(100):
    try: os.kill(pid,0)
    except ProcessLookupError: break
    time.sleep(.03)
else: raise AssertionError('orphan worker survived')
print('Parent loss: worker exited')
PY
