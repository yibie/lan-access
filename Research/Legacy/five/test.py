import socket,os,time
for _ in range(600):
    s=open('/Users/admin/lan005/phase').read()
    if s=='stop': break
    try:
        socket.create_connection(('10.77.0.2',41882),2).close()
        r='ok'
    except OSError as e: r=str(e.errno)
    print(s,'python',os.getpid(),os.getppid(),r,flush=True)
    time.sleep(1)
