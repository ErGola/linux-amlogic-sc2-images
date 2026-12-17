#!/usr/bin/env python3
"""Offline editor for the Amlogic U-Boot env partition used on Jio JMSx STBs.

Layout: two redundant 64 KiB copies at 0x0 and 0x10000 of /dev/block/env.
Each copy: CRC32 (LE) over bytes [4:0x10000], then NUL-separated name=value
pairs, terminated by a double NUL, padded with zeros.

Usage:
  ubootenv.py dump  IN.img
  ubootenv.py get   IN.img NAME
  ubootenv.py edit  IN.img OUT.img [--set NAME=VALUE ...] [--set-file NAME=PATH ...] [--unset NAME ...]
  ubootenv.py diff  A.img B.img

edit writes both copies, rechecks the CRCs, and keeps everything after
0x20000 byte-for-byte from IN.img.
"""
import argparse
import struct
import sys
import zlib

COPY = 0x10000
OFFSETS = (0x0, 0x10000)


def parse_copy(buf):
    crc = struct.unpack("<I", buf[:4])[0]
    data = buf[4:COPY]
    ok = (zlib.crc32(data) & 0xFFFFFFFF) == crc
    end = data.find(b"\x00\x00")
    body = data[:end] if end >= 0 else data
    env = {}
    order = []
    for item in body.split(b"\x00"):
        if not item:
            continue
        k, _, v = item.partition(b"=")
        k = k.decode("latin1")
        if k not in env:
            order.append(k)
        env[k] = v.decode("latin1")
    return ok, env, order


def build_copy(env, order):
    body = b"".join(f"{k}={env[k]}".encode("latin1") + b"\x00" for k in order) + b"\x00"
    if len(body) > COPY - 4:
        sys.exit(f"env too large: {len(body)} > {COPY - 4}")
    data = body + b"\x00" * (COPY - 4 - len(body))
    return struct.pack("<I", zlib.crc32(data) & 0xFFFFFFFF) + data


def load(path):
    raw = open(path, "rb").read()
    if len(raw) < 2 * COPY:
        sys.exit(f"{path}: too small ({len(raw)} bytes)")
    copies = [parse_copy(raw[o:o + COPY]) for o in OFFSETS]
    good = [c for c in copies if c[0]]
    if not good:
        sys.exit(f"{path}: no copy with a valid CRC")
    if len(good) == 2 and good[0][1] != good[1][1]:
        print("warning: both copies valid but different; using copy 0", file=sys.stderr)
    return raw, good[0][1], good[0][2], [c[0] for c in copies]


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("dump"); p.add_argument("img")
    p = sub.add_parser("get"); p.add_argument("img"); p.add_argument("name")
    p = sub.add_parser("diff"); p.add_argument("a"); p.add_argument("b")
    p = sub.add_parser("edit"); p.add_argument("img"); p.add_argument("out")
    p.add_argument("--set", action="append", default=[])
    p.add_argument("--set-file", action="append", default=[])
    p.add_argument("--unset", action="append", default=[])
    a = ap.parse_args()

    if a.cmd == "dump":
        _, env, order, crcs = load(a.img)
        print(f"# crc copy0={'ok' if crcs[0] else 'BAD'} copy1={'ok' if crcs[1] else 'BAD'}", file=sys.stderr)
        for k in order:
            print(f"{k}={env[k]}")
    elif a.cmd == "get":
        _, env, _, _ = load(a.img)
        if a.name not in env:
            sys.exit(1)
        print(env[a.name])
    elif a.cmd == "diff":
        _, ea, _, _ = load(a.a)
        _, eb, _, _ = load(a.b)
        for k in sorted(set(ea) | set(eb)):
            if ea.get(k) != eb.get(k):
                print(f"- {k}={ea.get(k)}" if k in ea else f"  (absent in A) {k}")
                print(f"+ {k}={eb.get(k)}" if k in eb else f"  (absent in B) {k}")
    elif a.cmd == "edit":
        raw, env, order, _ = load(a.img)
        sets = [s.split("=", 1) for s in a.set]
        for spec in a.set_file:
            k, path = spec.split("=", 1)
            val = open(path, encoding="utf-8").read().strip().replace("\r", "")
            sets.append([k, " ".join(line.strip() for line in val.split("\n") if line.strip() and not line.strip().startswith("#"))])
        for k, v in sets:
            if k not in env:
                order.append(k)
            env[k] = v
        for k in a.unset:
            if k in env:
                del env[k]
                order.remove(k)
        copy = build_copy(env, order)
        out = bytearray(raw)
        for o in OFFSETS:
            out[o:o + COPY] = copy
        open(a.out, "wb").write(out)
        _, env2, _, crcs = load(a.out)
        assert all(crcs) and env2 == env, "roundtrip failed"
        print(f"wrote {a.out}: {len(order)} vars, both CRCs ok")


if __name__ == "__main__":
    main()
