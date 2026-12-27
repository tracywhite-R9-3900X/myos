"""Which names did the test PC look up on the internet? Reads the traffic that qemu recorded.
Usage: asked-names.py TRAFFIC.pcap"""
import struct, sys

data = open(sys.argv[1], 'rb').read()
names, at = [], 24
while at + 16 <= len(data):
    size = struct.unpack_from('<I', data, at + 8)[0]
    packet = data[at + 16:at + 16 + size]
    at += 16 + size
    kind = packet[12:14]
    if kind == b'\x08\x00' and packet[23:24] == b'\x11': start = 14 + (packet[14] & 15) * 4
    elif kind == b'\x86\xdd' and packet[20:21] == b'\x11': start = 54
    else: continue
    if packet[start + 2:start + 4] != b'\x00\x35': continue  # only questions to a name server
    question, labels = packet[start + 20:], []
    while question and 0 < question[0] < 64:
        labels.append(question[1:1 + question[0]].decode('ascii', 'replace'))
        question = question[1 + question[0]:]
    name = '.'.join(labels).lower()
    if name and name not in names: names.append(name)
print('\n'.join(names))
