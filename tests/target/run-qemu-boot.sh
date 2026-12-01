#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2025-2026 Tenstorrent USA, Inc.
#
# Boot the HILT bootrom image on the RCPU of the tt-atlantis QEMU machine, with
# the built NOR flash image attached, and check on the RCPU console that the
# HILT boot stage gets as far as handing off to the platform firmware.
#
# The bootrom image is loaded into the RCPU boot ROM with QEMU's generic loader
# device. It loads the HILT boot stage from the NOR image, which in turn loads
# the platform firmware.
#
# Environment:
#   BUILD       meson build dir with nor.img and hilt-rom.bin (default: build)
#   QEMU_BUILD  dir with qemu-system-riscv64
#               (default: ../out/qemu relative to the repo, the cihub layout)
#   BOOTROM     raw binary to load as the RCPU boot ROM
#               (default: $BUILD/hilt-rom.bin)
#   RCPU_CPU    QEMU CPU index of the RCPU. It follows the Ascalon cores, so
#               it is 7 with the default of 8 CPUs.       (default: 7)
#   TIMEOUT     seconds to wait for the handoff           (default: 60)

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
BOOTROM=${BOOTROM:-$BUILD/hilt-rom.bin}
RCPU_CPU=${RCPU_CPU:-7}
CONSOLE=$BUILD/rcpu-console.log
ASC_LOG=$BUILD/asc-console.log

for f in "$NOR" "$BOOTROM" "$QEMU_BUILD/qemu-system-riscv64"; do
    [ -e "$f" ] || { echo "missing: $f" >&2; exit 1; }
done

# RCPU boot ROM base address, where the RCPU starts executing.
RCPU_ROM_ADDR=0x40000

# The HILT bootrom prints "HILT: complete" as well, before it hands off to the
# boot stage. Only the one from the boot stage, which runs from SRAM, means
# that the platform firmware was loaded.
boot_stage_complete() {
    awk '/^HILT SRAM:/ { sram = 1 }
         sram && /^HILT: complete/ { found = 1 }
         END { exit !found }' "$CONSOLE" 2>/dev/null
}

rm -f "$CONSOLE"
"$QEMU_BUILD/qemu-system-riscv64" \
    -M tt-atlantis,rcpu=on \
    -device "loader,file=$BOOTROM,addr=$RCPU_ROM_ADDR,cpu-num=$RCPU_CPU,force-raw=on" \
    -global driver=tt.atlantis.prcm.rcpu,property=boot-mode,value=nor \
    -display none \
    -serial "file:$ASC_LOG" \
    -serial "file:$CONSOLE" \
    -L "$QEMU_BUILD" -L "$QEMU_BUILD/share/qemu" \
    -drive "if=mtd,format=raw,file=$NOR" \
    -monitor none &
QEMU_PID=$!
trap 'kill $QEMU_PID 2>/dev/null || true' EXIT

for _ in $(seq "$TIMEOUT"); do
    if boot_stage_complete; then
        echo "--- RCPU console ---"
        cat "$CONSOLE"
        echo "PASS: HILT booted via $BOOTROM"
        exit 0
    fi
    if ! kill -0 $QEMU_PID 2>/dev/null; then
        echo "FAIL: QEMU exited early" >&2
        break
    fi
    sleep 1
done

echo "--- RCPU console ---" >&2
cat "$CONSOLE" >&2 || true
echo "FAIL: the HILT boot stage did not print \"HILT: complete\" within ${TIMEOUT}s" >&2
exit 1
