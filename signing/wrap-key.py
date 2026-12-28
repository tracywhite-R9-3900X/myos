#!/usr/bin/python3 -I
"""Wraps a private key the way podman and skopeo want it, without any program from outside touching it.

wrap-key.py PASSWORD-FILE <key.der >key.wrapped

They only read keys that are locked with a password, in the format of the project "sigstore": scrypt makes a key out of the password, NaCl's
"secretbox" (XSalsa20 and Poly1305) locks the content. Here the password lies in the next file and both live for a minute, so the lock protects
nothing. What protects the key is GitHub's store for secrets. A mistake in here can only mean that signing does not work.
"""
import base64, hashlib, json, os, struct, sys

M = 0xFFFFFFFF


def rounds(x):
    x = list(x)

    def quarter(a, b, c, d):
        for to, one, two, by in ((b, a, d, 7), (c, b, a, 9), (d, c, b, 13), (a, d, c, 18)):
            t = (x[one] + x[two]) & M
            x[to] ^= ((t << by) & M) | (t >> (32 - by))

    for _ in range(10):
        for four in ((0, 4, 8, 12), (5, 9, 13, 1), (10, 14, 2, 6), (15, 3, 7, 11), (0, 1, 2, 3), (5, 6, 7, 4), (10, 11, 8, 9), (15, 12, 13, 14)):
            quarter(*four)
    return x


def start(key, middle):
    c, k, m = struct.unpack("<4I", b"expand 32-byte k"), struct.unpack("<8I", key), struct.unpack("<4I", middle)
    return [c[0], *k[:4], c[1], *m, c[2], *k[4:], c[3]]


def stream(key, nonce, length):
    x = rounds(start(key, nonce[:16]))
    key, out = struct.pack("<8I", *(x[i] for i in (0, 5, 10, 15, 6, 7, 8, 9))), b""
    for block in range(length // 64 + 1):
        before = start(key, nonce[16:] + struct.pack("<Q", block))
        out += struct.pack("<16I", *((a + b) & M for a, b in zip(before, rounds(before))))
    return out[:length]


def lock(message, nonce, key):
    pad = stream(key, nonce, 32 + len(message))
    locked = bytes(a ^ b for a, b in zip(message, pad[32:]))
    r, s, total = int.from_bytes(pad[:16], "little") & 0x0FFFFFFC0FFFFFFC0FFFFFFC0FFFFFFF, int.from_bytes(pad[16:32], "little"), 0
    for i in range(0, len(locked), 16):
        total = (total + int.from_bytes(locked[i:i + 16] + b"\1", "little")) * r % ((1 << 130) - 5)
    return ((total + s) % (1 << 128)).to_bytes(16, "little") + locked


def main():
    with open(sys.argv[1], "rb") as f:
        password = f.read().strip()
    salt, nonce, b64 = os.urandom(32), os.urandom(24), lambda b: base64.b64encode(b).decode()
    key = hashlib.scrypt(password, salt=salt, n=32768, r=8, p=1, maxmem=64 * 1024 * 1024, dklen=32)
    box = {"kdf": {"name": "scrypt", "params": {"N": 32768, "r": 8, "p": 1}, "salt": b64(salt)},
           "cipher": {"name": "nacl/secretbox", "nonce": b64(nonce)}, "ciphertext": b64(lock(sys.stdin.buffer.read(), nonce, key))}
    body = b64(json.dumps(box).encode())
    print("-----BEGIN ENCRYPTED SIGSTORE PRIVATE KEY-----", *(body[i:i + 64] for i in range(0, len(body), 64)), "-----END ENCRYPTED SIGSTORE PRIVATE KEY-----", sep="\n")


main()
