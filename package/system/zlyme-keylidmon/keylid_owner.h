#ifndef ZLYME_KEYLID_OWNER_H
#define ZLYME_KEYLID_OWNER_H

#include <string.h>

/*
 * nextui.elf, minui.elf, and settings.elf apply volume, brightness,
 * and lid themselves. Those names retire when the product image no
 * longer selects NextUI. zlyme-ui is a frontend, not an emulator, and
 * it does not read the volume, hall, or power devices. keylidmon keeps
 * those devices while that process is visible. An emulator comm is
 * neither.
 *
 * comm is a /proc/pid/comm line. The match includes the delimiter so
 * a longer name is not the same process.
 */
static inline int zlyme_keylid_legacy_frontend(const char *comm, int legacy)
{
	if (!comm || !legacy)
		return 0;
	if (strncmp(comm, "nextui.elf", 10) == 0 &&
	    (comm[10] == '\n' || comm[10] == '\0'))
		return 1;
	if (strncmp(comm, "minui.elf", 9) == 0 &&
	    (comm[9] == '\n' || comm[9] == '\0'))
		return 1;
	if (strncmp(comm, "settings.elf", 12) == 0 &&
	    (comm[12] == '\n' || comm[12] == '\0'))
		return 1;
	return 0;
}

static inline int zlyme_keylid_shell_comm(const char *comm)
{
	if (!comm)
		return 0;
	return strncmp(comm, "zlyme-ui", 8) == 0 &&
	       (comm[8] == '\n' || comm[8] == '\0');
}

#endif
