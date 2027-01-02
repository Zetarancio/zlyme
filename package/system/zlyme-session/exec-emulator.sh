# Exec the emulator and, when the native session asked, name that image.
# RetroArch already does this in ra-run. A standalone launcher that execs
# without this helper leaves the Recents receipt unconfirmed.
zlyme_exec_emulator() {
	if [ "$#" -lt 1 ] || [ -z "${1:-}" ]; then
		return 127
	fi
	if [ -n "${ZLYME_EXEC_ACK_FD:-}" ] && command -v zlyme-exec-ack >/dev/null 2>&1; then
		exec zlyme-exec-ack "$@"
	fi
	exec "$@"
}
