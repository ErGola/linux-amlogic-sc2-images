// SPDX-License-Identifier: GPL-2.0-only
/*
 * jmsc200a-fw - extract the RTL8822E Wi-Fi firmware embedded in the box's own
 * vendor Android driver module (8822es.ko / 8822cs.ko), so every unit installs
 * firmware taken from itself and nothing is redistributed.
 *
 *   jmsc200a-fw MODULE.ko OUT_DIR
 *
 * The vendor modules are unstripped relocatable AArch64 ELF objects. The Wi-Fi
 * firmware sits in .data as:
 *   array_mp_8822e_fw_nic   (GLOBAL OBJECT) + array_length_mp_8822e_fw_nic (u32)
 * (optionally array_mp_8822e_fw_wowlan for wake-on-wlan). This tool only reads
 * the ELF symbol/section tables and copies those arrays to:
 *   OUT_DIR/rtw8822e_fw.bin        (and rtw8822e_wow_fw.bin if present)
 * Exit codes: 0 ok, 1 not found / bad module, 2 usage or I/O error.
 */
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint16_t rd16(const unsigned char *p) { return (uint16_t)(p[0] | p[1] << 8); }
static uint32_t rd32(const unsigned char *p)
{
	return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}
static uint64_t rd64(const unsigned char *p)
{
	return (uint64_t)rd32(p) | (uint64_t)rd32(p + 4) << 32;
}

struct sec {
	uint32_t type;
	uint64_t flags, addr, off, size, entsize;
	uint32_t link;
};

struct sym {
	uint32_t name;
	unsigned char info;
	uint16_t shndx;
	uint64_t value, size;
};

struct blob {
	const char *name;
	char outname[64];
	uint64_t value, size;
	uint16_t shndx;
	int found;
	int from_len;
};

static unsigned char *data;
static size_t dlen;
static struct sec *secs;
static uint16_t nsecs;

static int sym_iter_name(uint32_t nameoff, const struct sec *strtab, char *buf, size_t bufsz)
{
	if (strtab->type == 8 /* SHT_NOBITS */ || nameoff >= strtab->size)
		return -1;
	uint64_t off = strtab->off + nameoff;
	if (off >= dlen)
		return -1;
	size_t max = dlen - (size_t)off;
	if (max > strtab->size - nameoff)
		max = (size_t)(strtab->size - nameoff);
	size_t n = 0;
	while (n + 1 < bufsz && n < max && data[off + n]) {
		buf[n] = (char)data[off + n];
		n++;
	}
	if (n == bufsz - 1 || n == max)
		return -1;
	buf[n] = 0;
	return 0;
}

static int write_blob(const char *outdir, const struct blob *b)
{
	unsigned char *blob;
	FILE *f;
	char path[1024];

	if (b->shndx == 0 || b->shndx >= nsecs) {
		fprintf(stderr, "%s: bad section index %u\n", b->name, b->shndx);
		return 2;
	}
	const struct sec *s = &secs[b->shndx];
	if (s->type == 8 || s->type == 0) {
		fprintf(stderr, "%s: not in file data (section %u type %u)\n", b->name, b->shndx, s->type);
		return 1;
	}
	if (b->value < s->addr) {
		fprintf(stderr, "%s: address below section start\n", b->name);
		return 1;
	}
	uint64_t secoff = b->value - s->addr;
	if (secoff > s->size || b->size > s->size - secoff) {
		fprintf(stderr, "%s: array crosses end of section (%llu + %llu > %llu)\n",
			b->name, (unsigned long long)secoff, (unsigned long long)b->size,
			(unsigned long long)s->size);
		return 1;
	}
	uint64_t off = s->off + secoff;
	if (off > dlen || b->size > dlen - off) {
		fprintf(stderr, "%s: outside the module file\n", b->name);
		return 1;
	}
	if (b->size < 4096 || b->size > 4 * 1024 * 1024) {
		fprintf(stderr, "%s: implausible firmware size %llu\n", b->name, (unsigned long long)b->size);
		return 1;
	}
	blob = data + off;
	if (snprintf(path, sizeof path, "%s/%s", outdir, b->outname) >= (int)sizeof path) {
		fprintf(stderr, "output path too long\n");
		return 2;
	}
	f = fopen(path, "wb");
	if (!f) {
		fprintf(stderr, "%s: %s\n", path, strerror(errno));
		return 2;
	}
	if (fwrite(blob, 1, (size_t)b->size, f) != b->size || fflush(f) != 0) {
		fprintf(stderr, "%s: write failed\n", path);
		fclose(f);
		return 2;
	}
	if (fclose(f) != 0) {
		fprintf(stderr, "%s: close failed\n", path);
		return 2;
	}
	printf("%s: %llu bytes -> %s\n", b->name, (unsigned long long)b->size, path);
	return 0;
}

int main(int argc, char **argv)
{
	const char *ko, *outdir;
	FILE *f;
	uint64_t shoff;
	uint16_t shentsize, shnum, shstrndx;

	if (argc != 3) {
		fprintf(stderr, "usage: %s MODULE.ko OUT_DIR\n", argv[0]);
		return 2;
	}
	ko = argv[1];
	outdir = argv[2];
	f = fopen(ko, "rb");
	if (!f) {
		fprintf(stderr, "%s: %s\n", ko, strerror(errno));
		return 2;
	}
	if (fseek(f, 0, SEEK_END) || (dlen = (size_t)ftell(f)) < 64 || fseek(f, 0, SEEK_SET)) {
		fprintf(stderr, "%s: cannot read\n", ko);
		fclose(f);
		return 2;
	}
	data = malloc(dlen);
	if (!data) {
		fclose(f);
		return 2;
	}
	if (fread(data, 1, dlen, f) != dlen) {
		fprintf(stderr, "%s: short read\n", ko);
		fclose(f);
		free(data);
		return 2;
	}
	fclose(f);

	if (memcmp(data, "\x7f""ELF", 4) || data[4] != 2 || data[5] != 1) {
		fprintf(stderr, "%s: not a 64-bit little-endian ELF module\n", ko);
		goto bad;
	}
	shoff = rd64(data + 40);
	shentsize = rd16(data + 58);
	shnum = rd16(data + 60);
	shstrndx = rd16(data + 62);
	(void)shstrndx;
	if (shentsize < 64 || shnum == 0 || shoff > dlen || (uint64_t)shnum * shentsize > dlen - shoff) {
		fprintf(stderr, "%s: bad section table\n", ko);
		goto bad;
	}
	secs = calloc(shnum, sizeof *secs);
	if (!secs)
		goto bad;
	nsecs = shnum;
	for (uint16_t i = 0; i < shnum; i++) {
		const unsigned char *p = data + shoff + (uint64_t)i * shentsize;
		secs[i].type = rd32(p + 4);
		secs[i].flags = rd64(p + 8);
		secs[i].addr = rd64(p + 16);
		secs[i].off = rd64(p + 24);
		secs[i].size = rd64(p + 32);
		secs[i].link = rd32(p + 40);
		secs[i].entsize = rd64(p + 56);
	}

	struct blob nic = { .name = "array_mp_8822e_fw_nic", .outname = "rtw8822e_fw.bin" };
	struct blob niclen = { .name = "array_length_mp_8822e_fw_nic" };
	struct blob wow = { .name = "array_mp_8822e_fw_wowlan", .outname = "rtw8822e_wow_fw.bin" };
	struct blob wowlen = { .name = "array_length_mp_8822e_fw_wowlan" };

	for (uint16_t si = 0; si < shnum; si++) {
		const struct sec *st = &secs[si];
		if (st->type != 2 /* SHT_SYMTAB */ || st->entsize < 24 || st->off > dlen || st->size > dlen - st->off)
			continue;
		if (st->link >= nsecs)
			continue;
		const struct sec *str = &secs[st->link];
		if (str->off > dlen || str->size > dlen - str->off)
			continue;
		uint64_t nsym = st->size / st->entsize;
		if (nsym > 2000000)
			continue;
		for (uint64_t k = 0; k < nsym; k++) {
			const unsigned char *p = data + st->off + k * st->entsize;
			struct sym s;
			char name[256];
			s.name = rd32(p);
			s.info = p[4];
			s.shndx = rd16(p + 6);
			s.value = rd64(p + 8);
			s.size = rd64(p + 16);
			if (str->type == 8)
				continue;
			if (sym_iter_name(s.name, str, name, sizeof name))
				continue;
			struct blob *dst = NULL;
			if (!strcmp(name, nic.name))
				dst = &nic;
			else if (!strcmp(name, niclen.name))
				dst = &niclen;
			else if (!strcmp(name, wow.name))
				dst = &wow;
			else if (!strcmp(name, wowlen.name))
				dst = &wowlen;
			if (!dst)
				continue;
			if ((s.info & 0xf) != 1 /* STT_OBJECT */) {
				fprintf(stderr, "%s: not an object symbol\n", name);
				goto bad;
			}
			dst->value = s.value;
			dst->size = s.size;
			dst->shndx = s.shndx;
			dst->found = 1;
		}
	}
	if (!nic.found) {
		fprintf(stderr, "%s: array_mp_8822e_fw_nic not found (is this the unstripped 8822es module?)\n", ko);
		goto bad;
	}
	/* Prefer the length variable the driver itself uses; fall back to st_size. */
	if (niclen.found && niclen.shndx > 0 && niclen.shndx < nsecs) {
		const struct sec *ls = &secs[niclen.shndx];
		if (ls->type != 8 && niclen.value >= ls->addr) {
			uint64_t lo = ls->off + (niclen.value - ls->addr);
			if (lo + 4 <= dlen && niclen.value - ls->addr + 4 <= ls->size) {
				uint32_t n = rd32(data + lo);
				if (n >= 4096) {
					nic.size = n;
					nic.from_len = 1;
				}
			}
		}
	}
	if (write_blob(outdir, &nic)) {
		/* write_blob prints why */
		goto bad;
	}
	if (wow.found) {
		if (wowlen.found && wowlen.shndx > 0 && wowlen.shndx < nsecs) {
			const struct sec *ls = &secs[wowlen.shndx];
			if (ls->type != 8 && wowlen.value >= ls->addr) {
				uint64_t lo = ls->off + (wowlen.value - ls->addr);
				if (lo + 4 <= dlen && wowlen.value - ls->addr + 4 <= ls->size) {
					uint32_t n = rd32(data + lo);
					if (n >= 4096)
						wow.size = n;
				}
			}
		}
		if (write_blob(outdir, &wow)) {
			/* not fatal for the NIC firmware */
			fprintf(stderr, "warning: wake-on-WLAN firmware not extracted\n");
		}
	}
	free(secs);
	free(data);
	return 0;
bad:
	free(secs);
	free(data);
	return 1;
}
