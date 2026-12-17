#!/usr/bin/env python3
"""Build the "native Linux" U-Boot env image for a JMSC200A from its own env dump.

  mknative_env.py LIVE_ENV.img OUT.img [--tries N] [--disable]

LIVE_ENV.img: a full 8 MiB dump of the unit's own env partition (both copies).
bootcmd = run linux_boot; run storeboot
linux_boot (every cold boot):
  linux_off=1            -> skip (Android)
  linux_tries 4          -> skip (Android; stays until reset)
  linux_tries 3          -> rescue system on cache (jroot=cache), tries=4
  linux_tries unset/0/1/2  -> main system on userdata, tries+1
The main system resets linux_tries=0 after a successful boot (jmsc200a-boot-ok
service, via `jmsc200a-env set`). If anything in linux_boot fails or bootm
returns, `run storeboot` boots Android as before.
--disable restores bootcmd=run storeboot (keeps the linux_* vars).
--tries N sets the initial linux_tries (default 0; install stage 1 uses 3 so
the next boot is the rescue system, which finishes the installation).

Safety: refuses unless the source env is unlocked (lock=10100000) and has the
Amlogic boot chain (storeboot/common_dtb_load/storeargs). Everything beyond the
two 64 KiB copies is preserved byte-for-byte. The result is checked (CRC,
unlock state, bootcmd) before the file is written.

Write the result with: jmsc200a-env write /dev/block/env NEW.img <md5 of live>
(the md5 precheck aborts if Android changed the env since the dump was taken).
"""
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "jmsc200a-env"))
import ubootenv as u  # noqa: E402  (tools/jmsc200a-env/ubootenv.py, unchanged from dev unit)

READ_SIZE = 0x1800000          # fixed: covers boot_a images up to 24 MiB; 0x3080000+size < 0x5000000
assert 0x3080000 + READ_SIZE < 0x5000000

LINUX_BOOT = (
    'if test "${linux_off}" = "1"; then echo linux_boot: off; else '
    'if test "${linux_tries}" = "4"; then echo linux_boot: failed 3x plus rescue, booting Android; else '
    'if test "${linux_tries}" = "3"; then setenv linux_tries 4; setenv linux_root jroot=cache; setenv linux_k vendor; '
    'else if test "${linux_tries}" = "2"; then setenv linux_tries 3; setenv linux_root; setenv linux_k vendor; '
    'else if test "${linux_tries}" = "1"; then setenv linux_tries 2; setenv linux_root; setenv linux_k ${linux_default}; '
    'else setenv linux_tries 1; setenv linux_root; setenv linux_k ${linux_default}; fi; fi; fi; '
    'if test "${linux_next}" = "vendor"; then setenv linux_k vendor; setenv linux_next; fi; '
    'if test "${linux_next}" = "mainline"; then setenv linux_k mainline; setenv linux_next; fi; '
    'if fdt addr ${dtb_mem_addr}; then else run common_dtb_load; fi; '
    'if test "${outputmode}" = "576cvbs"; then setenv outputmode 1080p60hz; setenv hdmimode 1080p60hz; setenv vout_init enable; fi; '
    'run storeargs; '
    'if test "${linux_k}" = "mainline"; then saveenv; run mainline_boot; fi; '
    f'if store read ${{loadaddr_kernel}} boot_a 0 {READ_SIZE:#x}; then '
    'setenv bootargs ${bootargs} video=TV-1:d ${linux_root} linux_tries=${linux_tries}; saveenv; '
    'bootm ${loadaddr_kernel}; fi; '
    'echo linux_boot: returned, booting Android; fi; fi;'
)

ML_IMG_OFF = 0x1800000
ML_DTB_OFF = 0x3000000
ML_ARGS = ("console=ttyS0,921600n8 rw panic=10 loglevel=7 clk_ignore_unused pd_ignore_unused "
           "coherent_pool=2M softlockup_panic=1 hardlockup_panic=1 "
           "sysctl.kernel.panic_on_rcu_stall=1 "
           "jkernel=mainline")
MAINLINE_BOOT = (
    f'if store read ${{dtb_mem_addr}} boot_a {ML_DTB_OFF:#x} 0x40000; then '
    f'if store read ${{loadaddr_kernel}} boot_a {ML_IMG_OFF:#x} {READ_SIZE:#x}; then '
    'fdt addr ${dtb_mem_addr}; '
    'setenv bootargs ${ml_args} ${ml_parts} mac=${mac} linux_tries=${linux_tries}; '
    'bootm ${loadaddr_kernel}; fi; fi; '
    'echo mainline_boot: returned, reloading vendor dtb; run common_dtb_load; run storeargs;'
)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    src, out = sys.argv[1], sys.argv[2]
    disable = "--disable" in sys.argv
    tries = "0"
    if "--tries" in sys.argv:
        tries = sys.argv[sys.argv.index("--tries") + 1]
        assert tries in ("0", "1", "2", "3"), "tries must be 0-3"
    raw, env, order, _ = u.load(src)
    assert env.get("lock") == "10100000", "lock var missing or changed; refusing"
    assert "storeboot" in env and "common_dtb_load" in env and "storeargs" in env
    assert env.get("loadaddr_kernel") == "0x3080000", "unexpected loadaddr_kernel"
    assert env.get("dtb_mem_addr") == "0x1000000", "unexpected dtb_mem_addr"

    def put(k, v):
        if k not in env:
            order.append(k)
        env[k] = v

    if disable:
        put("bootcmd", "run storeboot")
    else:
        put("linux_boot", LINUX_BOOT)
        put("mainline_boot", MAINLINE_BOOT)
        put("ml_args", ML_ARGS)
        default = "vendor" if "--default-vendor" in sys.argv else "mainline"
        put("linux_default", default)
        if "--ml-parts" in sys.argv:
            parts = open(sys.argv[sys.argv.index("--ml-parts") + 1]).read().strip()
            assert re.match(r"blkdevparts=mmcblk[0-9]:", parts) and len(parts) < 1024, "bad ml_parts"
            put("ml_parts", parts)
        assert "ml_parts" in env, "pass --ml-parts FILE (the unit's partition table)"
        put("bootcmd", "run linux_boot; run storeboot")
        put("linux_tries", tries)
    # the one-shot test chain must not stay armed
    if "update_orig" in env:
        put("update", env["update_orig"])
    copy = u.build_copy(env, order)
    buf = bytearray(raw)
    for o in u.OFFSETS:
        buf[o:o + u.COPY] = copy
    open(out, "wb").write(buf)
    _, env2, _, crcs = u.load(out)
    assert all(crcs) and env2["lock"] == "10100000" and env2["bootcmd"] == env["bootcmd"]
    print(f"wrote {out}: bootcmd={env2['bootcmd']!r} linux_tries={env2.get('linux_tries')} "
          f"linux_boot={len(env2.get('linux_boot', ''))} chars")


if __name__ == "__main__":
    main()
