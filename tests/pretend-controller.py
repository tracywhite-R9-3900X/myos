#!/usr/bin/env python3
"""Plugs a pretend Xbox 360 controller into the system it runs on, and presses A every other second. Run as root.

The kernel can use USB devices of another PC (vhci-hcd). This is the other PC: it answers what a real controller would."""
import select
import socket
import struct
import time

DEVICE = bytes.fromhex("1201 0002 ffffff 08 5e04 8e02 1401 01 02 03 01")
CONFIG = bytes.fromhex("0902 2000 01 01 00 a0 fa"  "0904 00 00 02 ff 5d 01 00"  "0705 81 03 2000 04"  "0705 02 03 2000 08")
NAMES = {1: "Pretend", 2: "Controller", 3: "1"}
SUBMIT, UNLINK, SUBMITTED, UNLINKED = 1, 2, 3, 4
STALL, RESET = -32, -104


def control(setup):
    """What the controller says when it is asked about itself."""
    kind, request, value, _index, length = struct.unpack("<BBHHH", setup)
    if (kind, request) == (0x80, 6):
        what, number = value >> 8, value & 255
        if what == 1:
            return 0, DEVICE[:length]
        if what == 2:
            return 0, CONFIG[:length]
        if what == 3:
            text = b"\x09\x04" if number == 0 else NAMES.get(number, "?").encode("utf-16-le")
            return 0, (bytes([len(text) + 2, 3]) + text)[:length]
    if request == 0 and kind & 0x80:
        return 0, bytes(2)
    if request in (9, 11) and not kind & 0x80:
        return 0, b""
    return STALL, b""


def report():
    pressed = int(time.monotonic()) % 2
    return bytes([0, 20, 0, 0x10 if pressed else 0]) + bytes(16)


def take(line, size):
    data = b""
    while len(data) < size:
        part = line.recv(size - len(data))
        if not part:
            raise SystemExit("unplugged")
        data += part
    return data


def main():
    ours, kernels = socket.socketpair()
    with open("/sys/devices/platform/vhci_hcd.0/attach", "w", encoding="ascii") as attach:
        attach.write(f"0 {kernels.fileno()} 65538 2")  # port, line, id, full speed
    waiting = []  # questions about the buttons, answered 50 times a second

    def submitted(number, status, data=b"", size=None):
        ours.sendall(struct.pack(">5I iiiii 8x", SUBMITTED, number, 0, 0, 0, status, len(data) if size is None else size, 0, 0, 0) + data)

    while True:
        if select.select([ours], [], [], 0.02)[0]:
            head = take(ours, 48)
            command, number, _id, reads, endpoint = struct.unpack(">5I", head[:20])
            if command == UNLINK:
                target = struct.unpack(">I", head[20:24])[0]
                status = RESET if target in waiting else 0
                waiting = [n for n in waiting if n != target]
                ours.sendall(struct.pack(">5I i 24x", UNLINKED, number, 0, 0, 0, status))
            elif command == SUBMIT:
                size = struct.unpack(">I", head[24:28])[0]
                sent = b"" if reads else take(ours, size)
                if endpoint == 0:
                    status, data = control(head[40:48])
                    submitted(number, status, data if reads else b"", None if reads else len(sent))
                elif reads:
                    waiting.append(number)
                else:
                    submitted(number, 0, size=len(sent))
        else:
            for number in waiting:
                submitted(number, 0, report())
            waiting = []


main()
