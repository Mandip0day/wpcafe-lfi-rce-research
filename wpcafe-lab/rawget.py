#!/usr/bin/env python3
import socket, sys

host, port, target = sys.argv[1], int(sys.argv[2]), sys.argv[3]
req = ("GET %s HTTP/1.1\r\nHost: %s:%d\r\nUser-Agent: lab\r\n"
       "Connection: close\r\nAccept: */*\r\n\r\n" % (target, host, port)).encode("latin-1")
s = socket.create_connection((host, port), timeout=30)
s.sendall(req)
data = b""
while True:
    try:
        chunk = s.recv(65536)
    except socket.timeout:
        break
    if not chunk:
        break
    data += chunk
s.close()
sys.stdout.buffer.write(data)
