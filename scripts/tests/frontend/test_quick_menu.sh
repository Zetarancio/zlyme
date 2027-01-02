#!/bin/sh
# Quick Menu: volume, brightness, power, saved and live values, and presses that
# arrive while it still reads.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

mkdir -p "$work/corr-card/Roms/Game Boy (GB)" "$work/power-flags"
printf 'a\n' > "$work/corr-card/Roms/Game Boy (GB)/alpha.gb"
printf '%s\n' "$work/corr-card" > "$work/corr-libs"
printf '%s\n' 1 > "$work/corr-gen"
printf '%s\t%s\n' "$work/corr-card" uuid-corr > "$work/corr-vol"
cat > "$work/power-nav.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick row=0 power=none
key down
key down
key down
key down
wait screen=quick row=7 power=none
key confirm
wait err=1 power=none
key confirm
wait err=0 power=none
key right
wait row=8
key confirm
wait power=ask-shutdown hint=Confirm
key back
wait power=none screen=quick row=8
key left
key right
key down
wait power=none
quit
EOF
ZLYME_UI_POWER_DIR="$work/power-flags" \
	run_script power-nav "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/power-nav.txt" key
[ ! -e "$work/power-flags/poweroff" ] || fail "navigation or Sleep armed shutdown"
[ ! -e "$work/power-flags/reboot" ] || fail "navigation or Sleep armed reboot"
[ ! -e /tmp/poweroff ] || fail "host test created /tmp/poweroff"
[ ! -e /tmp/reboot ] || fail "host test created /tmp/reboot"
cat > "$work/power-arm.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key down
key down
key down
key down
key right
wait row=8 power=none
key confirm
wait power=ask-shutdown
key confirm
EOF
ZLYME_UI_POWER_DIR="$work/power-flags" \
	run_script power-arm "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/power-arm.txt" key
[ -f "$work/power-flags/poweroff" ] || fail "confirmed shutdown did not arm the session flag"
[ ! -e "$work/power-flags/reboot" ] || fail "shutdown also armed reboot"
[ ! -L "$work/power-flags/poweroff" ] || fail "shutdown flag is a symlink"
rm -f "$work/power-flags/poweroff"
cat > "$work/power-reboot.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1
key menu
wait screen=quick
key down
key down
key down
key down
key right
key right
wait row=9
key confirm
wait power=ask-reboot
key left
wait power=none row=8
key right
wait row=9 power=none
key confirm
wait power=ask-reboot
key confirm
EOF
ZLYME_UI_POWER_DIR="$work/power-flags" \
	run_script power-reboot "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/power-reboot.txt" key
[ -f "$work/power-flags/reboot" ] || fail "confirmed reboot did not arm the session flag"
[ ! -e "$work/power-flags/poweroff" ] || fail "reboot also armed shutdown"

game_card a uuid-b beta.gb

# D. Quick Menu: a press during the opening read, per-row results, a failed get, and return.
cat > "$work/quick.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key right
wait qresult=volume 40 readback qsaved=saved 40
key down
key down
key down
key confirm
wait qresult=readback failed qsaved=readback failed
key up
key up
key up
wait qresult=volume 40 readback qsaved=saved 40
key back
wait screen=games row=0
quit
EOF
run_script quick "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick.txt" key
grep -F ' qd=1 ' "$work/quick.err" >/dev/null || fail "a press during the opening read was not queued ($(tail -n 20 "$work/quick.err"))"
grep -F 'qline=volume 40 readback' "$work/quick.err" >/dev/null || fail "the volume row did not keep its result"
grep -F 'qline=readback failed' "$work/quick.err" >/dev/null || fail "a failed service read did not reach the screen"
grep -F 'screen games' "$work/quick.err" >/dev/null || fail "quick menu did not return to the game list"

sed 's/^key /pad /' "$work/quick.txt" > "$work/quick-pad.txt"
run_script quick-pad "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-pad.txt" pad
grep -F ' qd=1 ' "$work/quick-pad.err" >/dev/null || fail "a pad press during the opening read was not queued"
grep -F 'qline=readback failed' "$work/quick-pad.err" >/dev/null || fail "a pad press did not keep the failed service read"

cat > "$work/quick-leave.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key right
key back
wait screen=games
key menu
wait screen=quick
wait qresult=volume 40 readback qsaved=saved 40
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
key back
quit
EOF
run_script quick-leave "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-leave.txt" key
grep -F ' qd=1 ' "$work/quick-leave.err" >/dev/null || fail "the volume press was not kept while Quick was closed"
[ -e "$work/next" ] && fail "leaving Quick or confirming a power tile wrote a launch"

cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
cat "\$0.out"
EOF
cat > "$work/zlyme-bluetooth" << EOF
#!/bin/sh
cat "\$0.out"
EOF
cat > "$work/zlyme-led" << EOF
#!/bin/sh
if [ -f "\$0.fail" ]; then
	exit 1
fi
cat "\$0.out"
EOF
chmod 0755 "$work/zlyme-wifi" "$work/zlyme-bluetooth" "$work/zlyme-led"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"

fidelity_dir=$visual_dir/fidelity_dir
mkdir -p "$fidelity_dir"
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = setSystemVolume ]; then
	sleep 1.2
	exit 0
fi
printf '%s\n' 40
exit 0
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 7
exit 0
EOF
chmod 0755 "$work/zlyme-audio" "$work/zlyme-brightness"
printf 'wifi=connected\n' > "$work/zlyme-wifi.out"
printf 'bluetooth=disconnected\n' > "$work/zlyme-bluetooth.out"
printf 'capacity=82\ncharging=0\n' > "$work/zlyme-led.out"
cat > "$work/quick-known.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick focus=content hint=Adjust qsaved0=saved 40 qsaved1=saved 7 qeff2=connected qeff3=disconnected qsaved4=readback failed qsaved5=saved off qsaved6=saved on
shot $fidelity_dir/quick-known.png
key down
key down
wait row=2 focus=content hint=Toggle qsaved=saved off qeff2=connected qshow=Off · connected
shot $fidelity_dir/quick-radio.png
shot $fidelity_dir/quick-mismatch.png
key down
wait row=4 qsaved=readback failed hint=Toggle
shot $fidelity_dir/quick-failed.png
key left
wait focus=rail screen=quick hint=Select
shot $fidelity_dir/quick-rail.png
key right
key up
key up
key up
wait row=0 focus=content hint=Adjust qsaved=saved 40
key right
shot $fidelity_dir/quick-pending.png
wait row=0 qresult=volume 40 readback qsaved=saved 40 hint=Adjust
shot $fidelity_dir/quick-recovered.png
check-absent $work/next
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_STATUS_INTERVAL_MS=80 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script quick-known "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-known.txt" key
grep -F 'Using SDL renderer: opengl' "$work/quick-known.err" >/dev/null || fail "the quick frames did not use the OpenGL renderer"
printf 'wifi=off\n' > "$work/zlyme-wifi.out"
cat > "$work/quick-blocked.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick qeff2=off qsaved6=saved on qsaved0=saved 40 qsaved1=saved 7
key down
key down
key down
key right
key right
wait row=6 focus=content qwifi=off qsaved=saved on
shot $fidelity_dir/quick-blocked.png
check-absent $work/next
quit
EOF
ZLYME_UI_CLOCK=14:37 ZLYME_UI_STATUS_INTERVAL_MS=80 ZLYME_UI_RENDER_DRIVER=opengl \
	run_script quick-blocked "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-blocked.txt" key
cat > "$work/quick-check.cpp" << 'CPP'
#include <SDL3/SDL.h>
#include <SDL3_image/SDL_image.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <vector>

static bool near_pixel(SDL_Surface* surface, int x, int y, int red, int green, int blue, int slack = 8) {
    Uint8 r = 0, g = 0, b = 0, a = 0;
    return SDL_ReadSurfacePixel(surface, x, y, &r, &g, &b, &a) &&
           std::abs(int(r) - red) <= slack && std::abs(int(g) - green) <= slack &&
           std::abs(int(b) - blue) <= slack;
}

static bool row_has_content(SDL_Surface* surface, int y) {
    int hits = 0;
    for (int x = 90; x < 620; x += 4)
        if (!near_pixel(surface, x, y, 12, 13, 16, 8))
            ++hits;
    return hits > 20;
}

struct Band {
    int start = 0;
    int end = 0;
};

static std::vector<Band> content_bands(SDL_Surface* surface) {
    std::vector<Band> bands;
    bool inside = false;
    for (int y = 0; y < surface->h; ++y) {
        const bool on = row_has_content(surface, y);
        if (on && !inside) {
            bands.push_back({y, y});
            inside = true;
        } else if (on && inside) {
            bands.back().end = y;
        } else if (!on && inside) {
            inside = false;
        }
    }
    return bands;
}

static bool canvas_row(SDL_Surface* surface, int y, int x0, int x1) {
    int black = 0;
    int n = 0;
    for (int x = x0; x < x1; ++x) {
        ++n;
        if (near_pixel(surface, x, y, 12, 13, 16, 8))
            ++black;
    }
    return n > 0 && black * 100 / n > 75;
}

int main(int argc, char** argv) {
    if (argc != 8)
        return 2;
    SDL_Surface* known = IMG_Load(argv[1]);
    SDL_Surface* radio = IMG_Load(argv[2]);
    SDL_Surface* blocked = IMG_Load(argv[3]);
    SDL_Surface* pending = IMG_Load(argv[4]);
    SDL_Surface* failed = IMG_Load(argv[5]);
    SDL_Surface* rail = IMG_Load(argv[6]);
    SDL_Surface* recovered = IMG_Load(argv[7]);
    bool ok = known && radio && blocked && pending && failed && rail && recovered;
    const int expect_y[] = {8, 68, 128, 236, 344};
    const int expect_h[] = {52, 52, 100, 100, 100};
    if (ok) {
        ok = known->w == 640 && known->h == 480;
        auto bands = content_bands(known);
        bands.erase(std::remove_if(bands.begin(), bands.end(), [](const Band& band) { return band.start >= 448; }), bands.end());
        ok = ok && bands.size() == 5;
        if (bands.size() == 5) {
            for (int i = 0; i < 5; ++i) {
                if (std::abs(bands[i].start - expect_y[i]) > 2 || std::abs((bands[i].end - bands[i].start + 1) - expect_h[i]) > 3)
                    ok = false;
                if (i > 0 && std::abs(bands[i].start - bands[i - 1].end - 1 - 8) > 2)
                    ok = false;
            }
            int corrupt = 0;
            for (int y = bands[2].start + 16; y < bands[2].end - 16; ++y)
                if (canvas_row(known, y, 110, 250))
                    ++corrupt;
            if (corrupt)
                ok = false;
            const int mid = bands[0].start + 26;
            int track_left = -1;
            int track_right = -1;
            for (int x = 200; x < 560; ++x) {
                const bool meter = near_pixel(known, x, mid, 255, 121, 0, 24) || near_pixel(known, x, mid, 52, 55, 64, 18);
                if (meter && track_left < 0)
                    track_left = x;
                if (meter)
                    track_right = x;
            }
            const int track = track_right - track_left;
            if (track < 290 || track > 325)
                ok = false;
            std::fprintf(stderr, "rows");
            for (const Band& band : bands)
                std::fprintf(stderr, " %d-%d", band.start, band.end);
            std::fprintf(stderr, " track %d-%d corrupt %d\n", track_left, track_right, corrupt);
        }
        const bool radio_on = bands.size() == 5 && near_pixel(radio, 200, bands[2].start + 40, 255, 121, 0);
        const bool radio_focus = bands.size() == 5 && near_pixel(radio, 73, bands[2].start + 40, 242, 238, 229);
        const bool blocked_tile = bands.size() == 5 && near_pixel(blocked, 520, bands[3].start + 40, 53, 38, 26, 20);
        // 40% of the 310 px track is about 124 px. x=300 sits inside that fill
        // when the meter starts near x=237, and stays gray once the fill is hidden.
        const bool pending_clear = bands.size() == 5 && !near_pixel(pending, 300, bands[0].start + 26, 255, 121, 0, 24);
        const bool failed_plain = bands.size() == 5 && !near_pixel(failed, 160, bands[3].start + 40, 255, 121, 0, 24);
        const bool rail_plain = bands.size() == 5 && !near_pixel(rail, 73, bands[0].start + 20, 255, 121, 0, 24);
        const bool recovered_fill = bands.size() == 5 && near_pixel(recovered, 300, bands[0].start + 26, 255, 121, 0, 24);
        ok = ok && radio_on && radio_focus && blocked_tile && pending_clear && failed_plain && rail_plain && recovered_fill;
        if (!ok)
            std::fprintf(stderr, "quick radio=%d focus=%d blocked=%d pending=%d failed=%d rail=%d recovered=%d\n",
                         radio_on, radio_focus, blocked_tile, pending_clear, failed_plain, rail_plain, recovered_fill);
    }
    SDL_DestroySurface(known);
    SDL_DestroySurface(radio);
    SDL_DestroySurface(blocked);
    SDL_DestroySurface(pending);
    SDL_DestroySurface(failed);
    SDL_DestroySurface(rail);
    SDL_DestroySurface(recovered);
    return ok ? 0 : 1;
}
CPP
c++ -std=c++17 -Wall -Wextra -Werror $(pkg-config --cflags sdl3 "$ZLYME_UI_HOST_IMAGE_PC") \
	-o "$work/quick-check" "$work/quick-check.cpp" $(pkg-config --libs sdl3 "$ZLYME_UI_HOST_IMAGE_PC")
"$work/quick-check" "$fidelity_dir/quick-known.png" "$fidelity_dir/quick-radio.png" \
	"$fidelity_dir/quick-blocked.png" "$fidelity_dir/quick-pending.png" \
	"$fidelity_dir/quick-failed.png" "$fidelity_dir/quick-rail.png" \
	"$fidelity_dir/quick-recovered.png" || fail "quick menu pixel checks failed; inspect $fidelity_dir"
echo "zlyme-ui quick frames: $fidelity_dir"

# A failed adjustment must not survive a later successful open.
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
if [ "$1" = get ]; then
	if [ -f "$0.getfail" ]; then
		exit 1
	fi
	cat "$0.out"
	exit 0
fi
if [ "$1" = adjust ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	exit 0
fi
if [ "$1" = unblank ] || [ "$1" = blank ]; then
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-brightness"
printf '%s\n' 5 > "$work/zlyme-brightness.out"
cat > "$work/quick-refresh.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick qsaved1=saved 5
key down
wait row=1 qshow=50%
shell touch "$work/zlyme-brightness.fail"
key right
wait row=1 qshow=Failed
key back
wait screen=library
shell rm -f "$work/zlyme-brightness.fail" && printf '%s\n' 7 > "$work/zlyme-brightness.out"
key menu
wait screen=quick
key down
wait row=1 qsaved=saved 7 qresult=current qshow=70%
key up
shell rm -f "$work/zlyme-audio"
key right
wait row=0 qsaved=unavailable qshow=Unavailable
key back
quit
EOF
run_script quick-refresh "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-refresh.txt" key
cat > "$work/quick-readback.txt" << EOF
wait screen=library ready=1
key menu
key down
wait row=1 qshow=70%
shell touch "$work/zlyme-brightness.getfail"
key right
wait row=1 qsaved=readback failed qshow=Failed qresult=readback failed
key back
quit
EOF
run_script quick-readback "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-readback.txt" key

printf '%s\n' on > "$work/zlyme-ctl.wifi"
printf '%s\n' off > "$work/zlyme-ctl.bluetooth"
printf '%s\n' off > "$work/zlyme-ctl.ssh"
printf '%s\n' off > "$work/zlyme-ctl.samba"
printf '%s\n' off > "$work/zlyme-ctl.syncthing"

cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = getSystemVolume ]; then
	cat "$0.out"
	exit 0
fi
exit 0
EOF
chmod 0755 "$work/zlyme-audio"
printf '%s\n' 0 > "$work/zlyme-audio.out"
cat > "$work/quick-ends.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick row=0 qshow=0%
key back
shell printf '%s\n' 100 > "$work/zlyme-audio.out"
key menu
wait screen=quick row=0 qshow=100%
quit
EOF
run_script quick-ends "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-ends.txt" key

echo "$suite ok"
