import socket,subprocess,os
a,b=socket.socketpair(socket.AF_UNIX,socket.SOCK_DGRAM)
ps=[]
for name,s in zip(('lan008a','lan008b'),(a,b)):
    ps.append(subprocess.Popen(['tart','run',*(['--no-graphics'] if name.endswith('b') else []),'--no-clipboard','--net-fd='+str(s.fileno()),'--dir=Probe:'+os.path.abspath('out/five')+':ro',name],pass_fds=(s.fileno(),)))
for p in ps:p.wait()
