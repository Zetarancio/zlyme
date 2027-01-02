# Sourced from launch.sh. Comment that line out to silence one pak.
# About → System logs. Logs on, this shell's stdout and stderr become
# the PAK file, including a libretro launch whose EMU_EXE is already
# set. ra-run adds -v and does not pass --log-file: RetroArch 1.22.2
# opens that path with "wb" and would erase this header.
#
# Three files per tag: TAG.log is this launch, TAG.log.1 and TAG.log.2
# are the two before it. Rotation is once, here, before anything writes.
# When system logs are off, this file creates nothing and does not rotate.
# A stock launch.sh does not open a second diagnostic file.
# ZLYME_LOG_ROOT and ZLYME_LOG_FORCE=1 are test seams.

PAK_LOG_GENERATIONS=3
# Completed files only. The new launch has not opened the log yet.
PAK_LOG_MAX=1048576

trim_completed() {
	_tf=$1
	[ -f "$_tf" ] || return 0
	[ ! -L "$_tf" ] || return 0
	_tsz=$(wc -c < "$_tf" 2>/dev/null) || return 0
	_tsz=$(printf '%s\n' "$_tsz" | tr -d ' ')
	[ "$_tsz" -gt "$PAK_LOG_MAX" ] || return 0
	_tmp=$(mktemp "${_tf}.trim.XXXXXX") || return 0
	if tail -c "$PAK_LOG_MAX" "$_tf" > "$_tmp"; then
		mv -f "$_tmp" "$_tf"
	else
		rm -f "$_tmp"
	fi
}

zlyme_pak_rotate() {
	_rot_base=$1
	_rot_last=$((PAK_LOG_GENERATIONS - 1))
	rm -f "${_rot_base}.${_rot_last}"
	_rot_i=$_rot_last
	while [ "$_rot_i" -gt 1 ]; do
		_rot_prev=$((_rot_i - 1))
		if [ -f "${_rot_base}.${_rot_prev}" ]; then
			mv "${_rot_base}.${_rot_prev}" "${_rot_base}.${_rot_i}"
		fi
		_rot_i=$_rot_prev
	done
	if [ -f "$_rot_base" ]; then
		mv "$_rot_base" "${_rot_base}.1"
	fi
}

logs_wanted() {
	[ "${ZLYME_LOG_FORCE:-}" = 1 ] && return 0
	command -v zlyme-ctl >/dev/null 2>&1 && zlyme-ctl want logs
}

# Preparation is required before any log open. A failed log must not
# skip it, including when this file is sourced under set -e.
# shellcheck disable=SC1091
if [ -r /usr/share/zlyme/launch-prep.sh ]; then
	. /usr/share/zlyme/launch-prep.sh
elif [ -r "${ZLYME_LAUNCH_PREP_SH:-}" ]; then
	. "$ZLYME_LAUNCH_PREP_SH"
elif [ -n "${ROM:-}" ]; then
	echo "zlyme: launch preparation is missing" >&2
	exit 1
fi

if logs_wanted; then
	tag=${EMU_TAG:-}
	if [ -z "$tag" ]; then
		tag=$(basename "$(dirname "$0")" .pak)
	fi
	_logroot=${ZLYME_LOG_ROOT:-/storage/.logs}
	mkdir -p "$_logroot/paks" || true
	export LOGS_PATH="$_logroot/paks"
	export ZLYME_PAK_LOG="$LOGS_PATH/${tag}.log"
	trim_completed "$ZLYME_PAK_LOG"
	zlyme_pak_rotate "$ZLYME_PAK_LOG"
	unset _logroot
	# A failed redirection is fatal in BusyBox ash. Probe before any
	# write, including the header. The probe writes no data and does
	# not prove a later write. If the open fails, the launch keeps the
	# caller's stdout and stderr.
	if cat /dev/null >>"$ZLYME_PAK_LOG" 2>/dev/null; then
		_up=0
		read -r _up _rest < /proc/uptime 2>/dev/null || _up=0
		printf '%s\n' "=== ${tag} $(date -u +%Y-%m-%dT%H:%M:%SZ) ${_up} $ROM ===" >> "$ZLYME_PAK_LOG"
		exec >>"$ZLYME_PAK_LOG" 2>&1
	fi
fi
