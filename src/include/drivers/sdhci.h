/*
 * SPDX-License-Identifier: Apache-2.0
 * SPDX-FileCopyrightText: 2026 Tenstorrent USA, Inc.
 */

#ifndef __DRIVERS_SDHCI_H__
#define __DRIVERS_SDHCI_H__

#include <types.h>

struct sdhci {
    uintptr_t base;
    uint32_t base_clk_hz; /* clock the SD clock is divided from */
    uint32_t clk_hz;      /* SD clock, 0 when stopped */
};

/* Response the card sends to a command. */
enum sdhci_resp {
    SDHCI_RESP_NONE,
    SDHCI_RESP_R1,
    SDHCI_RESP_R1B, /* R1 with busy on DAT0 */
    SDHCI_RESP_R2,  /* 136 bits, CID or CSD */
    SDHCI_RESP_R3,  /* OCR, no CRC */
    SDHCI_RESP_R6,
    SDHCI_RESP_R7,
};

struct sdhci_cmd {
    uint8_t index;
    enum sdhci_resp resp_type;
    uint32_t arg;
    /*
     * A 48-bit response is in resp[0]. A 136-bit one is in resp[0] to resp[3]
     * with bits 127:96 in resp[0], and the CRC, bits 7:0, read as zero.
     */
    uint32_t resp[4];
    /* Blocks to read from the card. No data phase when blocks is 0. */
    void *data;
    uint16_t block_size; /* bytes, a multiple of 4 */
    uint16_t blocks;
};

/*
 * Reset the controller, power the bus at 3.3V and leave the SD clock stopped.
 * base_clk_hz is the clock the controller divides the SD clock from: the
 * value in the capabilities register is not used, it is wrong on some
 * controllers.
 */
int sdhci_init(struct sdhci *host, uintptr_t base, uint32_t base_clk_hz);

/* Run the SD clock as fast as the divider allows without exceeding max_hz. */
int sdhci_set_clock(struct sdhci *host, uint32_t max_hz);

/* Data lines to use, 1 or 4. */
int sdhci_set_bus_width(const struct sdhci *host, unsigned int width);

/*
 * Send a command and read its response and data. -ETIMEDOUT if the card did
 * not answer, -EIO for any other error the controller reports.
 */
int sdhci_send_cmd(const struct sdhci *host, struct sdhci_cmd *cmd);

/* Stop the SD clock, power the bus off and reset the controller. */
int sdhci_shutdown(struct sdhci *host);

#endif /* __DRIVERS_SDHCI_H__ */
