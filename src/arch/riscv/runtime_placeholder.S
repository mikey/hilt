/*
 * SPDX-License-Identifier: Apache-2.0
 * SPDX-FileCopyrightText: 2025-2026 Tenstorrent USA, Inc.
 *
 * Placeholder for the RCPU runtime stage.
 *
 * Stands in for the runtime when it is not provided. It is position
 * independent, so it is safe to branch to wherever the image is loaded.
 *
 * Under QEMU with -semihosting it makes the emulator exit with status 0.
 * Anywhere else the semihosting ebreak is an ordinary breakpoint trap, so
 * mtvec is pointed at the idle loop first.
 */

#define SEMIHOSTING_SYS_EXIT             0x18
#define ADP_STOPPED_APPLICATION_EXIT     0x20026

    .section .text._start, "ax", %progbits
    .globl  _start
    .type   _start, @function
_start:
    lla     t0, idle
    csrw    mtvec, t0

    li      a0, SEMIHOSTING_SYS_EXIT
    li      a1, ADP_STOPPED_APPLICATION_EXIT

    /*
     * The semihosting call is this exact sequence of three uncompressed
     * instructions, which must all sit in the same page.
     */
    .option push
    .option norvc
    .balign 16
    slli    zero, zero, 0x1f
    ebreak
    srai    zero, zero, 7
    .option pop

    /* mtvec target: direct mode needs a 4 byte aligned address */
    .balign 4
idle:
    wfi
    j       idle
    .size   _start, . - _start
