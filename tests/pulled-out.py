# Marks an NTFS volume in a file the way Windows leaves it when its stick is pulled out without "eject".
# pulled-out.py FILE START-IN-BYTES
import struct, sys
name, start = sys.argv[1], int(sys.argv[2])
with open(name, "r+b") as f:
    f.seek(start); boot = f.read(512)
    cluster = struct.unpack_from("<H", boot, 11)[0] * boot[13]
    for table in struct.unpack_from("<QQ", boot, 48):  # the file table and its copy
        record = start + table * cluster + 3 * 1024  # number 3 describes the volume
        f.seek(record); data = f.read(1024); at = struct.unpack_from("<H", data, 20)[0]
        while (kind := struct.unpack_from("<I", data, at)[0]) != 0x70:
            assert kind != 0xFFFFFFFF; at += struct.unpack_from("<I", data, at + 4)[0]
        f.seek(record + at + struct.unpack_from("<H", data, at + 20)[0] + 10); f.write(b"\x01\x00")
