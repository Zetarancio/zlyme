#include "keylid_owner.h"
#include "lid_policy.h"

#include <stdio.h>
#include <string.h>

static int failed;

static void expect(int cond, const char *msg)
{
	if (cond)
		return;
	fprintf(stderr, "keylid-owner: %s\n", msg);
	failed = 1;
}

int main(void)
{
	struct zlyme_lid_policy lid;

	expect(zlyme_keylid_legacy_frontend("nextui.elf\n", 1),
	       "legacy nextui.elf was not the key owner");
	expect(zlyme_keylid_legacy_frontend("minui.elf\n", 1),
	       "legacy minui.elf was not the key owner");
	expect(zlyme_keylid_legacy_frontend("settings.elf\n", 1),
	       "legacy settings.elf was not the key owner");
	expect(!zlyme_keylid_legacy_frontend("nextui.elf\n", 0),
	       "native mode treated nextui.elf as the key owner");
	expect(!zlyme_keylid_legacy_frontend("zlyme-ui\n", 1),
	       "zlyme-ui was treated as a NextUI key owner");
	expect(zlyme_keylid_shell_comm("zlyme-ui\n"),
	       "zlyme-ui was not the shell");
	expect(!zlyme_keylid_shell_comm("zlyme-ui-extra\n"),
	       "a longer name matched zlyme-ui");
	expect(!zlyme_keylid_shell_comm("retroarch\n"),
	       "retroarch was treated as the shell");
	expect(!zlyme_keylid_legacy_frontend("retroarch\n", 1),
	       "retroarch was treated as NextUI");

	memset(&lid, 0, sizeof lid);
	expect(zlyme_lid_apply(&lid, ZLYME_LID_EV_SHELL, 0) == 0,
	       "showing the shell requested mem by itself");
	expect(lid.menu_seen && !lid.menu_owns && lid.shell_devices && !lid.in_pak,
	       "the shell was marked as a pak or as the key owner");
	expect(zlyme_lid_apply(&lid, ZLYME_LID_EV_POWER, 0) == 1,
	       "power did not request mem while the shell is visible");
	zlyme_lid_suspend_done(&lid, 1);
	lid.lid_closed = 1;
	expect(zlyme_lid_apply(&lid, ZLYME_LID_EV_CLOSE, 0) == 1,
	       "a closed lid did not request mem while the shell is visible");

	memset(&lid, 0, sizeof lid);
	zlyme_lid_apply(&lid, ZLYME_LID_EV_SHELL, 0);
	zlyme_lid_apply(&lid, ZLYME_LID_EV_PAK, 0);
	expect(lid.in_pak && lid.pak_latched && !lid.shell_devices && !lid.menu_owns,
	       "leaving the shell did not latch a pak");
	expect(zlyme_lid_apply(&lid, ZLYME_LID_EV_POWER, 0) == 1,
	       "power did not request mem in a pak");

	memset(&lid, 0, sizeof lid);
	zlyme_lid_apply(&lid, ZLYME_LID_EV_MENU, 0);
	lid.lid_closed = 1;
	expect(zlyme_lid_apply(&lid, ZLYME_LID_EV_CLOSE, 0) == 0,
	       "NextUI ownership did not suppress the lid");
	expect(zlyme_lid_apply(&lid, ZLYME_LID_EV_POWER, 0) == 0,
	       "NextUI ownership did not suppress power");

	return failed ? 1 : 0;
}
