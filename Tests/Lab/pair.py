import socket,subprocess,os
a,b=socket.socketpair(socket.AF_UNIX,socket.SOCK_DGRAM)
ps=[]
for name,s in zip(('la11a','la11b'),(a,b)):
    extra=['--no-graphics'] if name.endswith('b') else ['--dir=QA:'+os.path.abspath('out/la11')+':ro']
    ps.append(subprocess.Popen(['tart','run',*extra,'--no-clipboard','--net-fd='+str(s.fileno()),name],pass_fds=(s.fileno(),)))
for p in ps:p.wait()
