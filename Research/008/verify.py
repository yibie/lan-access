"""Validate stable samples before lifecycle trials (never infer liveness from log tails)."""
from pathlib import Path
import json
data=Path('evidence.log').read_text().split('\nworker\n')[0]
rows=data.split('Connection to 10.77.0.2 port 41882 [tcp/*] succeeded!')[-6:]
seen={}
results=[]
for stage,row in zip(['deny','allow','revoke','agentonly','both','again'],rows):
    lines=row.strip().splitlines()
    assert len(lines)==16
    for role in ['host','worker','leaf','node','python','shell','detach','agent']:
        vals=[s.split() for s in lines if s.split()[1]==role]
        assert len(vals)==2 and vals[0]==vals[1]
        phase,_,pid,parent,outcome=vals[0]
        assert phase==stage and seen.setdefault(role,(pid,parent))==(pid,parent)
        ok=stage in (['both','agentonly'] if role=='agent' else ['allow','both','again'])
        denied={'node':'EHOSTUNREACH','python':'65','detach':'65','shell':'failed'}.get(role,'localNetworkDenied')
        assert outcome==('ok' if ok else denied),vals
    results.append(dict(name=stage+' · 8 roles × 2 samples',status='passed'))
assert len(results)==6
print(json.dumps(results,ensure_ascii=False))
