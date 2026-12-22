import socket
s=socket.socket()
s.bind(('10.77.0.2',41882))
s.listen()
while True:
    c,addr=s.accept()
    with c:
        c.settimeout(2)
        try:
            data=c.recv(90)
            if addr[0]=='10.77.0.1' and data:
                print(data.decode('ascii').strip(),flush=True)
                c.sendall(b'ack')
        except (OSError,UnicodeError): pass
