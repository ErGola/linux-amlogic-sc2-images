#!/usr/bin/env python3
"""Build Linux boot artifacts for the JMSC200A vendor-U-Boot `bootm` path.

  mkbootv2.py kernel BOOT_V3.img OUT_KERNEL.gz
      Extract the (gzip) kernel from a stock ANDROID! v3 boot image.
  mkbootv2.py cpio ROOTDIR OUT.cpio.gz [--dev NAME:c:MAJ:MIN ...]
      Pack a directory into a newc cpio.gz (all files root-owned, mode from a
      MODES file in ROOTDIR if present: "path octal-mode" per line).
  mkbootv2.py image KERNEL.gz RAMDISK.cpio.gz OUT.img [--os-version-from BOOT_V3.img]
      ANDROID! v2 image, page 4096, kernel_addr 0x01080000,
      ramdisk_addr 0x13000000, tags 0x100, no dtb section (U-Boot supplies it).
"""
import argparse
import gzip
import hashlib
import os
import stat
import struct
import sys

PAGE = 4096
KERNEL_ADDR = 0x01080000
RAMDISK_ADDR = 0x13000000
TAGS_ADDR = 0x100


def md5(b):
    return hashlib.md5(b).hexdigest()


def extract_kernel(boot, out):
    d = open(boot, "rb").read()
    assert d[:8] == b"ANDROID!", "not an ANDROID! image"
    ver = struct.unpack_from("<I", d, 40)[0]
    assert ver in (3, 4), f"expected header v3/v4, got {ver}"
    ksize = struct.unpack_from("<I", d, 8)[0]
    k = d[PAGE:PAGE + ksize]
    assert k[:2] == b"\x1f\x8b", "kernel is not gzip"
    isize = struct.unpack("<I", k[-4:])[0]
    open(out, "wb").write(k)
    print(f"{out}: {len(k)} B gzip, uncompressed {isize} B ({isize/2**20:.1f} MiB), md5 {md5(k)}")
    end = KERNEL_ADDR + isize
    print(f"  decompressed kernel spans {KERNEL_ADDR:#x}..{end:#x} (must stay below loadaddr 0x3080000)")
    assert end < 0x3080000, "kernel would overlap the compressed image at 0x3080000"


def newc(name, mode, data, ino, rdev=(0, 0)):
    f = [ino, mode, 0, 0, 1, 0, len(data), 0, 0, rdev[0], rdev[1], len(name) + 1, 0]
    h = b"070701" + b"".join(f"{v:08X}".encode() for v in f) + name.encode() + b"\0"
    h += b"\0" * (-len(h) % 4)
    return h + data + b"\0" * (-len(data) % 4)


def make_cpio(root, out, devs):
    modes = {}
    mf = os.path.join(root, "MODES")
    if os.path.exists(mf):
        for line in open(mf):
            if line.strip() and not line.startswith("#"):
                p, m = line.split()
                modes[p] = int(m, 8)
    entries = []
    for dp, dns, fns in os.walk(root):
        dns.sort(); fns.sort()
        rel = os.path.relpath(dp, root).replace("\\", "/")
        if rel != ".":
            entries.append((rel, stat.S_IFDIR | modes.get(rel, 0o755), b""))
        for fn in fns:
            if rel == "." and fn == "MODES":
                continue
            p = fn if rel == "." else f"{rel}/{fn}"
            data = open(os.path.join(dp, fn), "rb").read()
            if p.endswith(".sh") or p == "init":
                data = data.replace(b"\r\n", b"\n")
            entries.append((p, stat.S_IFREG | modes.get(p, 0o644), data))
    buf = b""
    ino = 1
    for p, m, d in entries:
        buf += newc(p, m, d, ino); ino += 1
    for spec in devs:
        name, typ, ma, mi = spec.split(":")
        m = (stat.S_IFCHR if typ == "c" else stat.S_IFBLK) | 0o600
        buf += newc(name, m, b"", ino, (int(ma), int(mi))); ino += 1
    buf += newc("TRAILER!!!", 0, b"", 0)
    gz = gzip.compress(buf, 9, mtime=0)
    open(out, "wb").write(gz)
    print(f"{out}: {len(entries)} entries + {len(devs)} dev nodes, {len(gz)} B, md5 {md5(gz)}")
    for p, m, d in entries:
        print(f"  {oct(m)} {len(d):>8} {p}")


def make_image(kernel, ramdisk, out, osv_from):
    k = open(kernel, "rb").read()
    r = open(ramdisk, "rb").read()
    osv = 0
    if osv_from:
        osv = struct.unpack_from("<I", open(osv_from, "rb").read(PAGE), 16)[0]
    hdr = struct.pack("<8s10I", b"ANDROID!", len(k), KERNEL_ADDR, len(r), RAMDISK_ADDR,
                      0, 0, TAGS_ADDR, PAGE, 2, osv)
    hdr += b"\0" * 16                      # name
    hdr += b"\0" * 512                     # cmdline (U-Boot env supplies bootargs)
    hdr += hashlib.sha1(k + struct.pack("<I", len(k)) + r + struct.pack("<I", len(r))
                        + struct.pack("<I", 0)).digest() + b"\0" * 12   # id
    hdr += b"\0" * 1024                    # extra_cmdline
    hdr += struct.pack("<IQI", 0, 0, 1660)  # recovery_dtbo_size/offset, header_size
    hdr += struct.pack("<IQ", 0, 0)        # dtb_size, dtb_addr
    assert len(hdr) == 1660, len(hdr)
    img = hdr + b"\0" * (PAGE - len(hdr))
    img += k + b"\0" * (-len(k) % PAGE)
    img += r + b"\0" * (-len(r) % PAGE)
    open(out, "wb").write(img)
    print(f"{out}: {len(img)} B ({len(img):#x}), md5 {md5(img)}")
    print(f"  kernel {len(k)} B @ {KERNEL_ADDR:#x}, ramdisk {len(r)} B @ {RAMDISK_ADDR:#x}, os_version {osv:#x}")
    if len(img) > 64 * 2**20:
        sys.exit("image larger than the 64 MiB boot partition")


def main():
    ap = argparse.ArgumentParser()
    s = ap.add_subparsers(dest="c", required=True)
    p = s.add_parser("kernel"); p.add_argument("boot"); p.add_argument("out")
    p = s.add_parser("cpio"); p.add_argument("root"); p.add_argument("out"); p.add_argument("--dev", action="append", default=[])
    p = s.add_parser("image"); p.add_argument("kernel"); p.add_argument("ramdisk"); p.add_argument("out"); p.add_argument("--os-version-from")
    a = ap.parse_args()
    if a.c == "kernel":
        extract_kernel(a.boot, a.out)
    elif a.c == "cpio":
        make_cpio(a.root, a.out, a.dev)
    else:
        make_image(a.kernel, a.ramdisk, a.out, a.os_version_from)


if __name__ == "__main__":
    main()
