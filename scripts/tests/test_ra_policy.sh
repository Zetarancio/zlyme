#!/bin/sh
# Synthetic RetroArch policy. A failed generator must not leave a partial config.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
policy=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-ra-policy
run=$ROOT/package/system/zlyme-session/ra-run.sh
fail() { echo "ra-policy: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cat > "$work/settings" << 'EOF'
raEnable=1
raUsername=player
raPassword=secret-value
raToken=token-value
raHardcoreMode=1
raShowNotifications=0
raProgressNotificationDuration=1
notifyManualSave=1
notifyLoad=0
notifyScreenshot=1
notifyDuration=4
EOF
out=$(ZLYME_RA_POLICY_FILE=$work/settings sh "$policy")
printf '%s\n' "$out" | grep -qx 'cheevos_enable = "true"' || fail "achievements were not enabled"
printf '%s\n' "$out" | grep -qx 'cheevos_hardcore_mode_enable = "true"' || fail "hardcore was not enabled"
printf '%s\n' "$out" | grep -qx 'cheevos_verbose_enable = "false"' || fail "notifications stayed on"
printf '%s\n' "$out" | grep -qx 'notification_show_save_state = "true"' || fail "save notice was dropped"
printf '%s\n' "$out" | grep -qx 'notification_show_screenshot_duration = "2"' || fail "screenshot duration was not 2"
printf '%s\n' "$out" | grep -qx 'cheevos_challenge_indicators = "true"' || fail "missing challenge key defaulted off"
printf '%s\n' "$out" | grep -qx 'cheevos_visibility_progress_tracker = "true"' || fail "progress tracker stayed off"
printf '%s\n' "$out" | grep -q 'cheevos_password = "secret-value"' || fail "the account password was not passed to RetroArch"
printf '%s\n' "$out" | grep -q 'cheevos_token = "token-value"' || fail "the account token was not passed to RetroArch"

printf '%s\n' 'raEnable=1' 'raChallengeIndicators=0' 'raProgressNotificationDuration=0' > "$work/off"
out=$(ZLYME_RA_POLICY_FILE=$work/off sh "$policy")
printf '%s\n' "$out" | grep -qx 'cheevos_challenge_indicators = "false"' || fail "challenge indicators stayed on"
printf '%s\n' "$out" | grep -qx 'cheevos_visibility_progress_tracker = "false"' || fail "progress duration 0 stayed on"

cat > "$work/bad-policy" << 'EOF'
#!/bin/sh
printf '%s\n' 'cheevos_enable = "partial"'
exit 1
EOF
chmod +x "$work/bad-policy"
cat > "$work/retroarch" << 'EOF'
#!/bin/sh
printf '%s\n' ran > "$OUT/ran"
EOF
chmod +x "$work/retroarch"
mkdir -p "$work/out" "$work/xdg"
OUT=$work/out
export OUT
if PATH="$work:$PATH" XDG_CONFIG_HOME=$work/xdg ZLYME_RA_POLICY=$work/bad-policy \
	ZLYME_RA_POLICY_CFG=$work/session.cfg sh "$run" -L core /rom; then
	fail "a failed policy still launched"
fi
[ ! -e "$work/out/ran" ] || fail "retroarch ran after a failed policy"
if [ -e "$work/session.cfg" ] && grep -q partial "$work/session.cfg"; then
	fail "a failed policy left a partial configuration"
fi
echo "ra policy ok"
