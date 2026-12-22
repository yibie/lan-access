"""Replay only the archived la11 fixture, not live processes."""
from collections import Counter
from pathlib import Path
import re

root = Path(__file__).resolve().parents[2] / "Research/Tools"
life = (root / "la11-life.log").read_text()
peer = (root / "la11peer.log").read_text().splitlines()
# Tart reports transport closure when the disposable peer is destroyed.
if peer and peer[-1] == "Error: unavailable (14): Transport became inactive":
    peer.pop()
rows = re.findall(r"^(\w+) (\d+) (ack|EHOSTUNREACH)$", life, re.M)
assert Counter(peer) == Counter(f"{p} {pid}" for p,pid,r in rows if r == "ack")
for phases, ids in [("deny allow revoke again", ["804","809"]),
                    ("guard settled restored", ["1235","1239"])]:
    for phase in phases.split():
        result = "EHOSTUNREACH" if phase in ("deny","revoke","settled") else "ack"
        for n in ("1","2"):
            assert sorted((pid,r) for p,pid,r in rows if p == phase+n) == [(pid,result) for pid in ids]
assert len(peer) == 16
assert "duplicate blocked" in life
for name in ("paseo","openclaw"):
    assert "port conflict "+name in life
    assert life.count(f"stopped {name} exit 0 listener false") == 2
assert "owner pipe closed" in life and life.rstrip().endswith("no-processes\nno-listeners")
print("Archived paired probes and shutdown checks passed")
