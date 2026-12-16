/* Replace this process with the emulator and tell the waiter.
 *
 * ZLYME_EXEC_ACK_FD is a write end inherited from zlyme-pak-spawn.
 * 'S' is written, then the descriptor is close-on-exec. A successful
 * execve closes it with no further byte. Exec failure writes 'E'.
 * A shell that exits without reaching this program writes 'W' itself.
 * 'S' alone is the emulator image replacing this process, not a wrapper
 * and not a rendered frame.
 */
#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv)
{
	const char *spec = getenv("ZLYME_EXEC_ACK_FD");
	char *end = NULL;
	long value;
	int fd = -1;

	if (argc < 2 || argv[1] == NULL || argv[1][0] == '\0')
		return 127;
	if (spec != NULL && spec[0] != '\0') {
		value = strtol(spec, &end, 10);
		if (end != spec && end != NULL && *end == '\0' && value >= 0 && value < 1024)
			fd = (int)value;
	}
	if (fd >= 0) {
		int flags = fcntl(fd, F_GETFD);
		char mark = 'S';

		if (flags >= 0)
			fcntl(fd, F_SETFD, flags | FD_CLOEXEC);
		if (write(fd, &mark, 1) != 1) {
			/* The waiter will not see S, so this launch stays unconfirmed. */
		}
	}
	execvp(argv[1], &argv[1]);
	if (fd >= 0) {
		char mark = 'E';

		if (write(fd, &mark, 1) < 0)
			_exit(127);
	}
	return 127;
}
