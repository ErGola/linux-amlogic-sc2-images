// SPDX-License-Identifier: GPL-2.0-only
/* jmsc200a-subvol - btrfs subvolume helpers for the initramfs installer/rollback.
 * Static, no dependencies: only the two ioctls needed (same as btrfs-progs).
 *
 *   jmsc200a-subvol PATH             create an empty subvolume; PATH must not exist,
 *                                    its parent must be a btrfs mount
 *   jmsc200a-subvol snapshot SRC DST  create a writable snapshot of subvolume SRC at DST
 *                                    (SRC must be a subvolume, DST must not exist)
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define BTRFS_IOCTL_MAGIC 0x94
#define BTRFS_PATH_NAME_MAX 4087

struct btrfs_ioctl_vol_args {
	long long fd;
	char name[BTRFS_PATH_NAME_MAX + 1];
};

#define BTRFS_IOC_SNAP_CREATE _IOW(BTRFS_IOCTL_MAGIC, 1, struct btrfs_ioctl_vol_args)
#define BTRFS_IOC_SUBVOL_CREATE _IOW(BTRFS_IOCTL_MAGIC, 14, struct btrfs_ioctl_vol_args)

/* split PATH into its parent directory (in buf) and final component (returned) */
static int split_path(const char *path, char *buf, size_t bufsz, char **name)
{
	char *slash;

	if (strlen(path) >= bufsz) {
		fprintf(stderr, "path too long\n");
		return -1;
	}
	strcpy(buf, path);
	slash = strrchr(buf, '/');
	if (!slash || !slash[1]) {
		fprintf(stderr, "need an absolute path with a final component\n");
		return -1;
	}
	*slash = '\0';
	*name = slash + 1;
	if (!buf[0])
		strcpy(buf, "/");
	if (strlen(*name) > BTRFS_PATH_NAME_MAX) {
		fprintf(stderr, "name too long\n");
		return -1;
	}
	return 0;
}

static int open_dir(const char *path)
{
	int fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC);

	if (fd < 0)
		fprintf(stderr, "%s: %s\n", path, strerror(errno));
	return fd;
}

static int cmd_create(const char *path)
{
	struct btrfs_ioctl_vol_args args;
	char parent[4096], *name;
	int fd, ret;

	if (split_path(path, parent, sizeof parent, &name))
		return 2;
	memset(&args, 0, sizeof args);
	strncpy(args.name, name, BTRFS_PATH_NAME_MAX);
	fd = open_dir(parent);
	if (fd < 0)
		return 1;
	ret = ioctl(fd, BTRFS_IOC_SUBVOL_CREATE, &args);
	if (ret)
		fprintf(stderr, "subvolume create: %s\n", strerror(errno));
	close(fd);
	return ret ? 1 : 0;
}

static int cmd_snapshot(const char *src, const char *dst)
{
	struct btrfs_ioctl_vol_args args;
	char parent[4096], *name;
	int fd, sfd, ret;

	if (split_path(dst, parent, sizeof parent, &name))
		return 2;
	sfd = open_dir(src);
	if (sfd < 0)
		return 1;
	fd = open_dir(parent);
	if (fd < 0) {
		close(sfd);
		return 1;
	}
	memset(&args, 0, sizeof args);
	args.fd = sfd;
	strncpy(args.name, name, BTRFS_PATH_NAME_MAX);
	ret = ioctl(fd, BTRFS_IOC_SNAP_CREATE, &args);
	if (ret)
		fprintf(stderr, "snapshot create: %s\n", strerror(errno));
	close(fd);
	close(sfd);
	return ret ? 1 : 0;
}

int main(int argc, char **argv)
{
	if (argc == 2)
		return cmd_create(argv[1]);
	if (argc == 4 && !strcmp(argv[1], "snapshot"))
		return cmd_snapshot(argv[2], argv[3]);
	fprintf(stderr, "usage: %s PATH | %s snapshot SRC DST\n", argv[0], argv[0]);
	return 2;
}
