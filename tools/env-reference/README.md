# Boot-settings reference implementation

`mknative_env.py` (with `ubootenv.py`) is the original, readable implementation of the Linux boot
chain that is added to a box's U-Boot `env`. The installer does not use it: on the box,
`jmsc200a-env native` (C, `tools/jmsc200a-env/`) builds the same env. Both must produce
**byte-identical** images; check after every change with

```
build/test-env.sh ENV_DUMP.img BLKDEVPARTS.txt
```

`ENV_DUMP.img` is a full 8 MiB dump of a box's `env` partition (for example `env.img` from an
installer backup), `BLKDEVPARTS.txt` one line `blkdevparts=...` from the box's Android
`/proc/cmdline`. Both are unit-specific: don't commit them.
