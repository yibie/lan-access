import os,sys,select,time,socket
role=sys.argv[1]
base='/Users/admin/lan008/'
if role=='detach':
    if os.fork():sys.exit()
    os.setsid()
    os.close(0)
for _ in range(600):
    s=open(base+'phase').read()
    if s=='end':break
    try:
        socket.create_connection(('10.77.0.2',41882),2).close()
        result='ok'
    except OSError as e:result=str(e.errno)
    print(s,role,os.getpid(),os.getppid(),result,flush=True)
    if role=='detach':time.sleep(1)
    elif select.select([0],[],[],1)[0]:break
