// SPDX-License-Identifier: GPL-2.0
/* Exercise the patched DSA callbacks without SMI or network access. */
#include <assert.h>
#include <errno.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <linux/if_bridge.h>

typedef uint8_t u8;
typedef uint32_t u32;
#define BIT(n) (1U << (n))
#define is_power_of_2(n) ((n) && !((n) & ((n) - 1)))
#define dev_err(...) ((void)0)
#define dev_info(...) ((void)0)
#define RTL8365MB_MSTI_CTRL_REG(m, p) (0xa00 + ((m) << 1) + ((p) >> 3))
#define RTL8365MB_MSTI_CTRL_PORT_STATE_OFFSET(p) ((p) << 1)
#define RTL8365MB_MSTI_CTRL_PORT_STATE_MASK(p) (3U << ((p) << 1))
enum rtl8365mb_stp_state {
	RTL8365MB_STP_STATE_DISABLED, RTL8365MB_STP_STATE_BLOCKING,
	RTL8365MB_STP_STATE_LEARNING, RTL8365MB_STP_STATE_FORWARDING,
};
enum { NETDEV_LAG_TX_TYPE_ACTIVEBACKUP, NETDEV_LAG_TX_TYPE_HASH };
struct netdev_lag_upper_info { int tx_type; };
struct netlink_ext_ack;
struct dsa_lag { void *dev; unsigned int id; };
struct dsa_port {
	int index;
	bool lag_tx_enabled;
	u8 stp_state;
	struct dsa_lag *lag;
	struct dsa_switch *ds;
};
struct realtek_priv { u32 lag_member_pmask, lag_backup_pmask, *map; };
struct dsa_switch { struct realtek_priv *priv; struct dsa_port ports[7]; };
#define dsa_switch_for_each_user_port(dp, sw) \
	for (dp = (sw)->ports; dp < (sw)->ports + 7; dp++) if (dp->index != 4)
#define dsa_lag_foreach_port(dp, tree, group) \
	dsa_switch_for_each_user_port(dp, ds) if (dp->lag && dp->lag->dev == (group)->dev)
#define dsa_to_port(sw, p) (&(sw)->ports[p])
#define dsa_is_user_port(sw, p) ((p) != 4)
#define dsa_is_cpu_port(sw, p) ((p) == 4)
#define rtl8365mb_lag_active(priv) (__builtin_popcount((priv)->lag_member_pmask) >= 2)
#define rtl8365mb_port_lag_join(...) 101
#define rtl8365mb_port_lag_change(...) 102
#define rtl8365mb_port_lag_leave(...) 103

static u32 aged, reg;
static unsigned int failures, attempts, delays;
static void usleep_range(unsigned long min, unsigned long max)
{
	assert(min > 0 && min <= max);
	delays++;
}

static void rtl83xx_port_fast_age(struct dsa_switch *ds, int port)
{
	aged |= BIT(port);
}

static int regmap_update_bits(u32 *map, int addr, u32 mask, u32 val)
{
	assert(addr == 0xa00);
	attempts++;
	if (failures) {
		failures--;
		return -EIO;
	}
	*map = (*map & ~mask) | (val & mask);
	return 0;
}

#include "callbacks.inc"

static void check(unsigned int ge0, unsigned int ge1)
{
	assert(((reg >> 10) & 3) == ge0 && ((reg >> 12) & 3) == ge1);
	assert((reg & 0xc3ff) == 0xc3ff); /* CPU, nodes and unused field */
}

int main(void)
{
	struct realtek_priv priv = { .map = &reg };
	struct dsa_switch sw = { .priv = &priv };
	struct dsa_lag lag = { .id = 1, .dev = &sw };
	struct netdev_lag_upper_info info = { NETDEV_LAG_TX_TYPE_ACTIVEBACKUP };
	struct dsa_port *a = &sw.ports[5], *b = &sw.ports[6];

	for (int i = 0; i < 7; i++)
		sw.ports[i] = (struct dsa_port){ .index = i, .ds = &sw,
						.stp_state = BR_STATE_FORWARDING };
	reg = 0xffff;
	a->lag = &lag;
	failures = 3;
	assert(rtl8365mb_ab_join(&sw, 5, lag, &info, NULL) == -EIO);
	assert(attempts == 3 && delays == 2);
	assert(!priv.lag_backup_pmask);
	assert(!rtl8365mb_ab_join(&sw, 5, lag, &info, NULL));
	check(0, 3);
	b->lag = &lag;
	assert(!rtl8365mb_ab_join(&sw, 6, lag, &info, NULL));
	check(0, 0);
	a->lag_tx_enabled = true;
	assert(!rtl8365mb_ab_change(&sw, 5));
	check(3, 0);
	rtl8365mb_lag_port_stp_state_set(&sw, 6, BR_STATE_FORWARDING);
	check(3, 0);
	rtl8365mb_lag_port_stp_state_set(&sw, 5, BR_STATE_BLOCKING);
	check(1, 0);
	rtl8365mb_lag_port_stp_state_set(&sw, 5, BR_STATE_LEARNING);
	check(2, 0);
	rtl8365mb_lag_port_stp_state_set(&sw, 5, BR_STATE_FORWARDING);
	check(3, 0);

	/* Old member disabled first. */
	a->lag_tx_enabled = false;
	assert(!rtl8365mb_ab_change(&sw, 5));
	check(0, 0);
	assert(aged == BIT(5));
	b->lag_tx_enabled = true;
	/* A single notification must open the new gate despite an SMI error. */
	attempts = delays = 0;
	failures = 1;
	assert(!rtl8365mb_ab_change(&sw, 6));
	assert(attempts == 2 && delays == 1);
	check(0, 3);

	/* Reverse order, including a failed register write. */
	a->lag_tx_enabled = true;
	failures = 3;
	assert(rtl8365mb_ab_change(&sw, 5) == -EIO);
	check(0, 3);
	assert(!rtl8365mb_ab_change(&sw, 5));
	check(0, 0);
	b->lag_tx_enabled = false;
	assert(!rtl8365mb_ab_change(&sw, 6));
	check(3, 0);
	assert(aged == (BIT(5) | BIT(6)));

	b->lag = NULL;
	assert(!rtl8365mb_ab_leave(&sw, 6, lag));
	check(3, 3);
	a->lag = NULL;
	a->lag_tx_enabled = false;
	a->stp_state = BR_STATE_DISABLED;
	assert(!rtl8365mb_ab_leave(&sw, 5, lag));
	check(0, 3);
	assert(!priv.lag_backup_pmask);
	info.tx_type = NETDEV_LAG_TX_TYPE_HASH;
	assert(rtl8365mb_ab_join(&sw, 5, lag, &info, NULL) == 101);
	assert(rtl8365mb_ab_change(&sw, 5) == 102);
	assert(rtl8365mb_ab_leave(&sw, 5, lag) == 103);
	puts("OK active-backup ASIC state, failover, STP, errors, leave, hash dispatch");
}
