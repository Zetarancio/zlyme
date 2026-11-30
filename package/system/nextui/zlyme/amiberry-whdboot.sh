#!/bin/sh
# WHDBooter files live where standalone Amiberry resolves them.
# This file does not download anything unless amiberry_whdboot_fetch runs.
# It does not remove an existing WHDBoot directory.

# v8.5.0 whdboot_skick_rtb_files(), plus the bundled kick31034.A1000.RTB
# that amiberry_whdboot_status_get also requires.
amiberry_whdboot_rtb_names() {
	cat <<'EOF'
kick33180.A500.RTB
kick34005.A500.RTB
kick37175.A500.RTB
kick36143.A3000.RTB
kick39106.A1200.RTB
kick40063.A600.RTB
kick40068.A1200.RTB
kick40068.A4000.RTB
kick31034.A1000.RTB
EOF
}

# Prints the whdboot_path Amiberry would use for this environment,
# including an amiberry.conf override. Does not create directories.
amiberry_whdboot_path() {
	_dump=$(amiberry --dump-paths) || return 1
	_path=$(printf '%s\n' "$_dump" | sed -n 's/^whdboot_path=//p' | head -n 1)
	[ -n "$_path" ] || return 1
	printf '%s\n' "$_path"
}

# 0 when WHDLoad and every required RTB are present. A marker file is not used.
amiberry_whdboot_ready() {
	_root=$1
	[ -n "$_root" ] && [ -f "$_root/WHDLoad" ] || return 1
	_name=
	while IFS= read -r _name; do
		[ -n "$_name" ] || continue
		[ -f "$_root/save-data/Kickstarts/$_name" ] || return 1
	done <<EOF
$(amiberry_whdboot_rtb_names)
EOF
	return 0
}

# Runs the upstream downloader. 0 means that command exited 0 and the
# required files are present. Any other exit is a failure: 2 when a
# required file is already there, 1 when none is. Existing files stay.
amiberry_whdboot_fetch() {
	_root=$(amiberry_whdboot_path) || return 1
	amiberry --download-whdboot
	_status=$?
	if [ "$_status" -ne 0 ]; then
		if [ -f "$_root/WHDLoad" ]; then
			return 2
		fi
		return 1
	fi
	if amiberry_whdboot_ready "$_root"; then
		return 0
	fi
	return 2
}
