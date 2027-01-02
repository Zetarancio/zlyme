#ifndef ZLYME_KEYLID_OWNER_H
#define ZLYME_KEYLID_OWNER_H

#include <string.h>

/*
 * comm is a /proc/pid/comm line. The match includes the delimiter so
 * a longer name is not the same process.
 */
static inline int zlyme_keylid_shell_comm(const char *comm)
{
	if (!comm)
		return 0;
	return strncmp(comm, "zlyme-ui", 8) == 0 &&
	       (comm[8] == '\n' || comm[8] == '\0');
}

#endif
