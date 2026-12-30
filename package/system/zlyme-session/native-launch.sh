# shellcheck shell=sh
# Companion check for a native ZLYME1 launch. NextUI does not write
# the companion file and is not passed through these functions.
# A failed check does not start a pak, create a save, or choose another
# library. The shared lock covers the copy of the publication only.
# blkid runs after that lock is released. A card removed after this
# returns is not stopped by the lock.

native_clear_request() {
	_req=${1:-${ZLYME_LAUNCH_FILE:-/tmp/next}}
	rm -f "$_req" "$_req.meta"
}

native_path_plain() {
	_path=$1
	case "$_path" in
		/*) ;;
		*) return 1 ;;
	esac
	_rest=${_path#/}
	_acc=
	while [ -n "$_rest" ]; do
		_part=${_rest%%/*}
		case "$_part" in
			''|.|..) return 1 ;;
		esac
		_acc=$_acc/$_part
		[ ! -L "$_acc" ] || return 1
		case "$_rest" in
			*/*) _rest=${_rest#*/} ;;
			*) _rest= ;;
		esac
	done
	[ -e "$_path" ]
}

native_generation_matches() {
	_file=$1
	_want=$2
	_line=
	[ -f "$_file" ] && [ ! -L "$_file" ] || return 1
	IFS= read -r _line < "$_file" || return 1
	[ "$_line" = "$_want" ] || return 1
	_rest=$(tail -n +2 "$_file" 2>/dev/null || true)
	[ -z "$_rest" ]
}

native_read_meta() {
	_meta=$1
	[ -f "$_meta" ] && [ ! -L "$_meta" ] || return 1
	nt_token=
	nt_exe=
	nt_rom=
	nt_volume=
	nt_generation=
	nt_library=
	nt_relative=
	nt_emulator=
	nt_governor=
	nt_kind=
	_seen_token=0
	_seen_kind=0
	_seen_exe=0
	_seen_rom=0
	_seen_volume=0
	_seen_generation=0
	_seen_library=0
	_seen_relative=0
	_seen_emulator=0
	_seen_governor=0
	while IFS= read -r _line || [ -n "$_line" ]; do
		[ -n "$_line" ] || return 1
		_key=${_line%%=*}
		_val=${_line#*=}
		[ "$_key" != "$_line" ] || return 1
		case "$_key" in
			token)
				[ "$_seen_token" -eq 0 ] || return 1
				_seen_token=1
				nt_token=$_val
				;;
			exe)
				[ "$_seen_exe" -eq 0 ] || return 1
				_seen_exe=1
				nt_exe=$_val
				;;
			rom)
				[ "$_seen_rom" -eq 0 ] || return 1
				_seen_rom=1
				nt_rom=$_val
				;;
			volume)
				[ "$_seen_volume" -eq 0 ] || return 1
				_seen_volume=1
				nt_volume=$_val
				;;
			generation)
				[ "$_seen_generation" -eq 0 ] || return 1
				_seen_generation=1
				nt_generation=$_val
				;;
			library)
				[ "$_seen_library" -eq 0 ] || return 1
				_seen_library=1
				nt_library=$_val
				;;
			relative)
				[ "$_seen_relative" -eq 0 ] || return 1
				_seen_relative=1
				nt_relative=$_val
				;;
			emulator)
				[ "$_seen_emulator" -eq 0 ] || return 1
				_seen_emulator=1
				nt_emulator=$_val
				;;
			governor)
				[ "$_seen_governor" -eq 0 ] || return 1
				_seen_governor=1
				nt_governor=$_val
				;;
			kind)
				[ "$_seen_kind" -eq 0 ] || return 1
				_seen_kind=1
				nt_kind=$_val
				;;
			*) return 1 ;;
		esac
	done < "$_meta"
	if [ "$nt_kind" = tool ]; then
		[ "$_seen_token$_seen_exe$_seen_kind" = 111 ] || return 1
		[ "$_seen_rom$_seen_volume$_seen_generation$_seen_library$_seen_relative$_seen_emulator" = 000000 ] || return 1
	else
		[ "$_seen_token$_seen_exe$_seen_rom$_seen_volume$_seen_generation$_seen_library$_seen_relative$_seen_emulator" = 11111111 ] || return 1
	fi
	case "$nt_token" in
		*[!0-9a-f]*) return 1 ;;
	esac
	[ "${#nt_token}" -eq 32 ] || return 1
	if [ "$nt_kind" = tool ]; then
		return 0
	fi
	case "$nt_volume" in
		''|-|ambiguous|*' '*) return 1 ;;
	esac
	_tab=$(printf '\t')
	case "$nt_volume" in
		*"$_tab"*) return 1 ;;
	esac
	case "$nt_generation" in
		''|*[!0-9]*) return 1 ;;
	esac
	case "$nt_emulator" in
		-) return 0 ;;
		''|.*|*/*|*..*|*[!A-Za-z0-9._+-]*) return 1 ;;
	esac
	return 0
}

native_volume_unique() {
	_file=$1
	_root=$2
	_id=$3
	_line=
	_count=0
	_matched=0
	[ -f "$_file" ] && [ ! -L "$_file" ] || return 1
	_tab=$(printf '\t')
	while IFS= read -r _line || [ -n "$_line" ]; do
		[ -n "$_line" ] || return 1
		case "$_line" in
			*"$_tab"*) ;;
			*) return 1 ;;
		esac
		_row_root=${_line%%"$_tab"*}
		_row_id=${_line#*"$_tab"}
		case "$_row_id" in
			*"$_tab"*) return 1 ;;
		esac
		[ -n "$_row_root" ] && [ -n "$_row_id" ] || return 1
		if [ "$_row_root" = "$_root" ]; then
			[ "$_matched" -eq 0 ] || return 1
			[ "$_row_id" = "$_id" ] || return 1
			_matched=1
		fi
		if [ "$_row_id" = "$_id" ] && [ "$_row_id" != "-" ]; then
			_count=$((_count + 1))
		fi
	done < "$_file"
	[ "$_matched" -eq 1 ] && [ "$_count" -eq 1 ]
}

native_mount_uuid() {
	_root=$1
	_id=$2
	_lib=${ZLYME_MOUNTS_LIB:-/usr/share/zlyme/mounts.sh}
	_table=${ZLYME_STORAGE_MOUNTS:-/proc/mounts}
	_src=
	_raw=
	_parsed=
	[ -r "$_lib" ] || return 1
	# shellcheck disable=SC1090
	. "$_lib"
	mounts_has "$_table" "$_root" || return 1
	_src=$(mounts_source "$_table" "$_root") || return 1
	[ -n "$_src" ] || return 1
	command -v blkid >/dev/null 2>&1 || return 1
	_raw=$(blkid "$_src" 2>/dev/null || true)
	_parsed=$(printf '%s' "$_raw" | sed -n 's/.*[[:space:]]UUID="\([^"]*\)".*/\1/p')
	[ "$_parsed" = "$_id" ]
}

native_emulator_listed() {
	_tag=$1
	_id=$2
	_defs=${ZLYME_SYSTEMS_DIR:-/usr/share/zlyme/systems}
	[ "$_id" = "-" ] && return 0
	if [ -r "$_defs/emu-defaults.txt" ] && awk -v t="$_tag" -v i="$_id" '$1 == t && $2 == i { found = 1 } END { exit found ? 0 : 1 }' "$_defs/emu-defaults.txt"; then
		return 0
	fi
	[ -r "$_defs/emu-alts.txt" ] || return 1
	awk -v t="$_tag" -v i="$_id" '
		$1 == t {
			for (n = 2; n <= NF; n++) if ($n == i) found = 1
		}
		END { exit found ? 0 : 1 }
	' "$_defs/emu-alts.txt"
}

native_user_cores() {
	if [ -n "${ZLYME_RA_USER_CORES:-}" ]; then
		printf '%s\n' "$ZLYME_RA_USER_CORES"
		return
	fi
	printf '%s\n' "${XDG_CONFIG_HOME:-/storage/.config}/retroarch/cores"
}

native_system_cores() {
	if [ -n "${ZLYME_RA_SYSTEM_CORES:-}" ]; then
		printf '%s\n' "$ZLYME_RA_SYSTEM_CORES"
		return
	fi
	if [ -n "${ZLYME_CORES_PATH:-}" ]; then
		printf '%s\n' "$ZLYME_CORES_PATH"
		return
	fi
	if [ -n "${CORES_PATH:-}" ]; then
		printf '%s\n' "$CORES_PATH"
		return
	fi
	printf '%s\n' /usr/lib/libretro
}

native_core_file() {
	_id=$1
	_dir=$2
	_alt=
	[ -n "$_dir" ] || return 1
	[ -f "$_dir/${_id}_libretro.so" ] && [ ! -L "$_dir/${_id}_libretro.so" ] && return 0
	case "$_id" in
		mupen64plus_next) _alt=mupen64plus-next ;;
		mupen64plus-next) _alt=mupen64plus_next ;;
		*) return 1 ;;
	esac
	[ -f "$_dir/${_alt}_libretro.so" ] && [ ! -L "$_dir/${_alt}_libretro.so" ]
}

# A comment that mentions ra-run is not a libretro launcher.
pak_invokes_ra_run() {
	awk '
		/^[[:space:]]*#/ { next }
		{
			for (i = 1; i <= NF; i++) if ($i == "ra-run") found = 1
		}
		END { exit found ? 0 : 1 }
	' "$1"
}

# "-" is not an override. native needs the Pico runtime pair.
# A libretro core is accepted from the writable directory before the
# system directory, including the default retroarch/cores path.
# A pak whose commands do not run ra-run is a standalone launcher.
native_backend_ok() {
	_tag=$1
	_id=$2
	_pak=
	_rt=
	[ "$_id" = "-" ] && return 0
	native_emulator_listed "$_tag" "$_id" || return 1
	if [ "$_id" = native ]; then
		_rt=${ZLYME_PICO_RUNTIME:-/usr/share/zlyme/pico-runtime.sh}
		[ -r "$_rt" ] || return 1
		# shellcheck disable=SC1090
		. "$_rt"
		zlyme_pico_any
		return
	fi
	if native_core_file "$_id" "$(native_user_cores)"; then
		return 0
	fi
	if native_core_file "$_id" "$(native_system_cores)"; then
		return 0
	fi
	_pak=${ZLYME_EMU_PAK_ROOT:-/usr/share/nextui/paks/Emus}/$_tag.pak/launch.sh
	[ -f "$_pak" ] && [ ! -L "$_pak" ] || return 1
	if pak_invokes_ra_run "$_pak"; then
		return 1
	fi
	return 0
}

native_copy_publication() {
	_gen=$1
	_libs=$2
	_vols=$3
	_lock=$(dirname "$_gen")/generation.lock
	_held=
	command -v flock >/dev/null 2>&1 || return 1
	exec 6>>"$_lock" || return 1
	if ! flock -n -s 6; then
		flock -u 6 2>/dev/null || true
		return 1
	fi
	if ! IFS= read -r nt_live_gen < "$_gen"; then
		flock -u 6 2>/dev/null || true
		return 1
	fi
	nt_lib_copy=$(cat "$_libs" 2>/dev/null || true)
	nt_vol_copy=$(cat "$_vols" 2>/dev/null || true)
	flock -u 6 2>/dev/null || true
	return 0
}

native_identity_ok() {
	_exe=$1
	_rom=$2
	_volume=$3
	_generation=$4
	_library=$5
	_relative=$6
	_emulator=$7
	_tag=
	_gen_file=${ZLYME_BIOS_GENERATION:-/run/zlyme/bios-generation}
	_libs=${ZLYME_LIBRARIES_FILE:-/run/zlyme/libraries}
	_vols=${ZLYME_LIBRARY_VOLUMES:-/run/zlyme/library-volumes}
	_live=
	[ "$_exe" = "$nt_check_exe" ] || return 1
	[ "$_rom" = "$_library/$_relative" ] || return 1
	native_path_plain "$_rom" || return 1
	native_path_plain "$_library" || return 1
	[ -d "$_library" ] || return 1
	case "$_rom" in
		"$_library"|"$_library"/*) ;;
		*) return 1 ;;
	esac
	native_copy_publication "$_gen_file" "$_libs" "$_vols" || return 1
	native_generation_matches "$_gen_file" "$_generation" || return 1
	[ "$nt_live_gen" = "$_generation" ] || return 1
	_vtmp=$(mktemp "${TMPDIR:-/tmp}/zlyme-vol.XXXXXX") || return 1
	if ! printf '%s\n' "$nt_vol_copy" > "$_vtmp"; then
		rm -f "$_vtmp"
		return 1
	fi
	if ! native_volume_unique "$_vtmp" "$_library" "$_volume"; then
		rm -f "$_vtmp"
		return 1
	fi
	rm -f "$_vtmp"
	printf '%s\n' "$nt_lib_copy" | grep -Fqx -- "$_library" || return 1
	native_mount_uuid "$_library" "$_volume" || return 1
	_live=
	IFS= read -r _live < "$_gen_file" || return 1
	[ "$_live" = "$_generation" ] || return 1
	_tag=$(basename "$(dirname "$_exe")")
	_tag=${_tag%.pak}
	native_backend_ok "$_tag" "$_emulator" || return 1
	if [ "$_emulator" != "-" ]; then
		ZLYME_LAUNCH_EMU=$_emulator
		export ZLYME_LAUNCH_EMU
	else
		unset ZLYME_LAUNCH_EMU
	fi
	case "$nt_governor" in
		"" ) unset ZLYME_GOVERNOR ;;
		auto|play|heavy|smart|idle)
			ZLYME_GOVERNOR=$nt_governor
			export ZLYME_GOVERNOR
			;;
		*) return 1 ;;
	esac
	return 0
}

# $1 token, $2 meta path, $3 executable, $4 rom.
native_launch_ok() {
	_token=$1
	_meta=$2
	nt_check_exe=$3
	_want_rom=$4
	native_read_meta "$_meta" || return 1
	[ "$nt_token" = "$_token" ] || return 1
	[ "$nt_exe" = "$nt_check_exe" ] || return 1
	if [ "$nt_kind" = tool ]; then
		[ -z "$_want_rom" ] || return 1
		native_tool_ok "$nt_exe"
		return
	fi
	[ "$nt_rom" = "$_want_rom" ] || return 1
	native_identity_ok "$nt_exe" "$nt_rom" "$nt_volume" "$nt_generation" "$nt_library" "$nt_relative" "$nt_emulator"
}

# Settings work that cannot run beside the shell: a restore refuses to, and a
# reset would be overwritten. The shell names it and exits. 0 when one ran. A
# restart is asked for through /tmp/reboot, like any other.
frontend_task() {
	_task_file=${ZLYME_FRONTEND_TASK:-/run/zlyme/frontend-task}
	_task_log=${SESSION_LOG:-/dev/null}
	_task_reboot=${ZLYME_REBOOT_FLAG:-/tmp/reboot}
	_task_bin=${ZLYME_TASK_BIN:-/usr/sbin}
	[ -f "$_task_file" ] && [ ! -L "$_task_file" ] || return 1
	_task=$(cat "$_task_file")
	rm -f "$_task_file"
	case "$_task" in
		restore)
			if "$_task_bin/zlyme-config-backup" commit-restore >> "$_task_log" 2>&1; then
				: > "$_task_reboot"
			else
				write_ui_error restore-failed || true
			fi
			;;
		reset)
			if "$_task_bin/zlyme-reset" settings >> "$_task_log" 2>&1; then
				write_ui_error reset-done || true
			else
				write_ui_error reset-failed || true
			fi
			;;
		factory)
			if "$_task_bin/zlyme-reset" factory >> "$_task_log" 2>&1; then
				: > "$_task_reboot"
			else
				write_ui_error reset-failed || true
			fi
			;;
		*) return 1 ;;
	esac
	return 0
}

native_tool_ok() {
	_exe=$1
	_root=${ZLYME_TOOLS_ROOT:-/storage/Tools/my355}
	native_path_plain "$_exe" || return 1
	# A PAK a person put on the card is a tool too. Settings.pak belongs to
	# the previous frontend and Overlays is a page of the shell.
	_pak=${_exe%/launch.sh}
	case "${_pak#"$_root"/}" in
		.*|*/*|Settings.pak|Overlays.pak) return 1 ;;
		*.pak) ;;
		*) return 1 ;;
	esac
	[ "$_pak/launch.sh" = "$_exe" ] && [ -d "$_pak" ] && [ ! -L "$_pak" ] || return 1
	[ -f "$_exe" ] && [ ! -L "$_exe" ]
}
