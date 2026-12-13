#!/usr/bin/env bash
# Tests the host side of golden-window against a fake guest on the same pipes QEMU uses:
# the launch protocol, the Start menu sync, the settings script and the client's arguments.
set -euo pipefail

TMP=$(mktemp -d)
trap 'kill "${GUEST:-0}" 2>/dev/null || true; rm -rf "$TMP"' EXIT
export XDG_CONFIG_HOME=$TMP/config XDG_DATA_HOME=$TMP/data XDG_RUNTIME_DIR=$TMP/run
mkdir -p "$XDG_RUNTIME_DIR"

# shellcheck source=../bin/golden-window
. "$(dirname "$0")/../bin/golden-window"
set +e

FAILED=0
check() {
    local name=$1 expected=$2 actual=$3
    if [ "$expected" = "$actual" ]; then echo "ok   $name"
    else echo "FAIL $name"; printf '  expected: %q\n  actual:   %q\n' "$expected" "$actual"; FAILED=1; fi
}

mkdir -p "$RUN_DIR"
mkfifo "$LAUNCH.in" "$LAUNCH.out"

# The fake guest: golden-launch's protocol. A request "run" is answered after a late pong,
# as when the guest answers pings that waited in the serial port before it started.
(
    exec 3<>"$LAUNCH.in" 4<>"$LAUNCH.out"
    printf 'pong\npong\n' >&4
    while IFS= read -r -u 3 line; do
        IFS=$'\t' read -r verb a b c <<<"$line"
        case "$verb" in
            ping) printf 'pong\n' >&4 ;;
            run) printf 'pong\n' >&4
                 if [ "$a" = missing.exe ]; then printf 'err\t2\n' >&4; else printf 'ok\t4242\t%s|%s|%s\n' "$a" "$b" "$c" >&4; fi ;;
            apps) printf 'app\tNotepad\tC:\\ProgramData\\Microsoft\\Windows\\Start Menu\\Programs\\Accessories\\Notepad.lnk\n' >&4
                  printf 'app\tCommand Prompt\tC:\\Users\\Administrator\\Start Menu\\Programs\\Command Prompt.lnk\n' >&4
                  printf 'app\tNotepad\tC:\\duplicate.lnk\n' >&4
                  printf 'end\n' >&4 ;;
            shutdown) printf 'ok\n' >&4 ;;
            silent) ;;
        esac
    done
) &
GUEST=$!

check "ping answers pong" "pong" "$(launch_call ping 5 '^pong$')"
check "run skips late pongs and returns the result" \
    "ok"$'\t'"4242"$'\t'"notepad.exe|C:\\a b.txt|" \
    "$(launch_call "run"$'\t'"notepad.exe"$'\t'"C:\\a b.txt"$'\t' 5 '^(ok|err)')"
check "a failed start returns its error" "err"$'\t'"2" "$(launch_call "run"$'\t'"missing.exe"$'\t'$'\t' 5 '^(ok|err)')"
start=$SECONDS
launch_call silent 2 '^ok' >/dev/null; status=$?
check "no answer times out" "1" "$status"
check "the timeout is the one asked for" "1" "$(( SECONDS - start <= 4 ))"
check "shutdown is acknowledged" "ok" "$(launch_call shutdown 5 '^ok')"

ensure_ready() { :; }
refresh_menu() { :; }
mkdir -p "$GW_HOME/share"
sync_locked 2>/dev/null
check "sync writes one entry per distinct name" "2" "$(find "$APPS_DIR" -name 'golden-window-start-*.desktop' | wc -l)"
check "sync keeps the Windows path exactly" \
    'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Accessories\Notepad.lnk' "$(cat "$DATA_DIR/apps/start-notepad")"
check "the menu entry opens it by name" "Exec=\"$GW_SELF\" open start-command-prompt" \
    "$(grep '^Exec=' "$APPS_DIR/golden-window-start-command-prompt.desktop")"
check "the menu entry is named as in Windows" "Name=Command Prompt" \
    "$(grep '^Name=' "$APPS_DIR/golden-window-start-command-prompt.desktop")"

GW_USER=Administrator GW_PASSWORD=Gw-Test123
write_settings
check "settings.cmd uses CRLF line ends" "$(wc -l <"$SHARE/golden-window/settings.cmd")" "$(grep -c $'\r$' "$SHARE/golden-window/settings.cmd")"
check "settings.cmd sets the password" "net user Administrator Gw-Test123 >nul"$'\r' \
    "$(grep '^net user' "$SHARE/golden-window/settings.cmd")"
check "settings.cmd turns Remote Desktop on" "1" "$(grep -c 'fDenyTSConnections /t REG_DWORD /d 0' "$SHARE/golden-window/settings.cmd")"
check "settings.cmd is private" "600" "$(stat -c %a "$SHARE/golden-window/settings.cmd")"
check "settings.cmd closes the first-run wizard" "2" "$(grep -c -e '/v OOBE /f' -e 'taskkill /f /im oobe.exe' "$SHARE/golden-window/settings.cmd")"

GW_RDP_EXTRA='/scale:140 -wallpaper'
args=$(rdp_args app)
check "the client attaches without starting anything" "1" "$(grep -cx '/app:program:||golden-window,name:golden-window' <<<"$args")"
check "the client gets the password from its environment" "1" "$(grep -cx '/p:Gw-Test123' <<<"$args")"
check "extra client options are passed one per line" "/scale:140|-wallpaper" "$(tail -2 <<<"$args" | paste -sd '|')"
check "the desktop is not a RemoteApp" "0" "$(rdp_args desktop | grep -c '^/app')"

exit $FAILED
