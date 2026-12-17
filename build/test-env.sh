#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Check that jmsc200a-env native (C) and tools/env-reference/mknative_env.py
# build byte-identical env images from the same box env, for every tries value.
#   test-env.sh ENV_DUMP.img BLKDEVPARTS.txt
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
ENV=$1; PARTS=$2
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
gcc -O2 -Wall -Wextra -Werror -std=gnu11 -o "$T/env" "$REPO/tools/jmsc200a-env/jmsc200a-env.c"
fail=0
for tries in 0 1 2 3; do
	"$T/env" native "$ENV" "$T/c.img" "$PARTS" --tries $tries >/dev/null
	python3 "$REPO/tools/env-reference/mknative_env.py" "$ENV" "$T/py.img" --ml-parts "$PARTS" --tries $tries >/dev/null
	"$T/env" check "$T/c.img" | grep -q 'verdict: SAFE' || { echo "tries=$tries: C image not SAFE"; fail=1; }
	if cmp -s "$T/c.img" "$T/py.img"; then echo "tries=$tries: identical"; else echo "tries=$tries: DIFFER"; fail=1; fi
done
[ $fail = 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
