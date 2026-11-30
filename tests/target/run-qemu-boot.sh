#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2025-2026 Tenstorrent USA, Inc.
#
# Boot the built NOR flash image under the ZSBL on the tt-atlantis QEMU machine
# and check that HILT hands off to the platform firmware.
#
# QEMU runs with semihosting enabled. The placeholder platform firmware uses it
# to make QEMU exit with status 0 once HILT has handed off to it, and that exit
# is what the test checks. A platform firmware that never exits QEMU fails the
# test on the timeout.
#
# Environment:
#   BUILD       meson build dir with nor.img      (default: build)
#   QEMU_STAGE  dir with qemu-system-riscv64, otp/ and zsbl-silicon.bin
#               (default: ../out/qemu relative to the repo, the cihub layout)
#   BOOTROM     path to a binary to boot instead of the staged zsbl
#   TIMEOUT     seconds to wait for QEMU to exit        (default: 60)

set -euo pipefail

# Resolve a user-supplied BOOTROM path before changing directory.
if [ -n "${BOOTROM:-}" ]; then
    [ -e "$BOOTROM" ] || { echo "missing: $BOOTROM" >&2; exit 1; }
    BOOTROM=$(readlink -f "$BOOTROM")
fi

cd "$(dirname "$0")/../.."

BUILD=${BUILD:-build}
QEMU_BUILD=${QEMU_BUILD:-$PWD/../out/qemu}
TIMEOUT=${TIMEOUT:-60}

NOR=$BUILD/nor.img
CONSOLE=$BUILD/rcpu-console.log
ASC_LOG=$BUILD/asc-console.log

for f in "$NOR" "$QEMU_BUILD/qemu-system-riscv64"; do
    [ -e "$f" ] || { echo "missing: $f" >&2; exit 1; }
done

# The machine's zsbl= property names the ROM image; without it QEMU looks up
# tt-zsbl.bin on the -L search path, so make sure one is there to find.
MACHINE=tt-atlantis,rcpu=true,boot-mode=nor
if [ -n "${BOOTROM:-}" ]; then
    MACHINE=$MACHINE,zsbl=$BOOTROM
    BOOTED_VIA=$BOOTROM
    echo "using BOOTROM $BOOTROM"
elif [ ! -e "$QEMU_BUILD/tt-zsbl.bin" ] && [ ! -e "$QEMU_BUILD/share/qemu/tt-zsbl.bin" ]; then
    echo "missing: $QEMU_BUILD/tt-zsbl.bin (or share/qemu/tt-zsbl.bin); set BOOTROM=" >&2
    exit 1
fi

BOOTED_VIA=${BOOTED_VIA:-ZSBL}

rm -f "$CONSOLE"
rc=0
timeout "$TIMEOUT" "$QEMU_BUILD/qemu-system-riscv64" \
    -M "$MACHINE" \
    -display none \
    -serial "file:$ASC_LOG" \
    -serial "file:$CONSOLE" \
    -L "$QEMU_BUILD" -L "$QEMU_BUILD/share/qemu" \
    -drive "if=mtd,format=raw,file=$NOR" \
    -semihosting \
    -monitor none || rc=$?

echo "--- RCPU console ---"
cat "$CONSOLE" || true

case $rc in
0)
    echo "PASS: HILT booted via $BOOTED_VIA, QEMU exited cleanly"
    ;;
124)
    echo "FAIL: QEMU did not exit within ${TIMEOUT}s" >&2
    exit 1
    ;;
*)
    echo "FAIL: QEMU exited with status $rc" >&2
    exit 1
    ;;
esac
