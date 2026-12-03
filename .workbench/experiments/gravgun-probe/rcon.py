"""Send console commands to a Source server over RCON and print each reply: rcon.py PASSWORD CMD..."""
import socket
import struct
import sys


def packet(ident: int, kind: int, body: str) -> bytes:
    data = struct.pack("<ii", ident, kind) + body.encode() + b"\0\0"
    return struct.pack("<i", len(data)) + data


def receive(sock: socket.socket) -> str:
    size = struct.unpack("<i", sock.recv(4))[0]
    data = b""
    while len(data) < size:
        data += sock.recv(size - len(data))
    return data[8:-2].decode(errors="replace")


def main() -> None:
    password, commands = sys.argv[1], sys.argv[2:]
    sock = socket.create_connection(("127.0.0.1", 27015), timeout=30)
    sock.sendall(packet(1, 3, password))
    receive(sock)
    receive(sock)
    for command in commands:
        sock.sendall(packet(2, 2, command))
        print(receive(sock))


if __name__ == "__main__":
    main()
