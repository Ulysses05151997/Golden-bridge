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

# Until the guest says "ready" the host only listens: the firmware reads that port as a keyboard
exec {guest_in}<>"$LAUNCH.in" {guest_out}<>"$LAUNCH.out"
heard_ready 1; status=$?
check "a silent guest is not ready" "1" "$status"
check "the host sends nothing before ready" "" "$(IFS= read -r -t 0.2 -u "$guest_in" line; printf '%s' "$line")"
( printf 're' >&"$guest_out"; sleep 1.5; printf 'ady\r\n' >&"$guest_out" ) &
heard_ready 5; status=$?
wait $!
check "a ready line split across reads is heard" "0" "$status"
check "the host remembers that the guest is ready" "1" "$([ -f "$READY" ] && echo 1 || echo 0)"
exec {guest_in}<&- {guest_out}<&-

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
            slow) printf 'ok\t4' >&4; sleep 1.5; printf '242\n' >&4 ;;
            restarted) printf 'ready\nok\n' >&4 ;;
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
check "a line split across reads stays whole" "ok"$'\t'"4242" "$(launch_call slow 5 '^ok')"
check "a ready line is not an answer" "ok" "$(launch_call restarted 5 '^ok')"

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
check "settings.cmd ends with success" "exit /b 0"$'\r' "$(tail -n 1 "$SHARE/golden-window/settings.cmd")"
check "settings.cmd closes the first-run wizard" "2" "$(grep -c -e '/v OOBE /f' -e 'taskkill /f /im oobe.exe' "$SHARE/golden-window/settings.cmd")"
check "settings.cmd takes the wizard out of the Start menu" "1" "$(grep -c 'Start Menu\\Programs\\Finish Setup.lnk' "$SHARE/golden-window/settings.cmd")"

# Programs that outlive a command (QEMU, the client) must not keep its lock, or every later command waits
mkdir -p "$LOG_DIR"
with_lock without_lock sh -c 'sleep 30 & echo $! >"$1"' sh "$TMP/daemon.pid"
check "a program left running does not keep the lock" "0" "$(flock -n "$RUN_DIR/lock" true; echo $?)"
kill "$(cat "$TMP/daemon.pid")"
printf '#!/bin/sh\nexec sleep 30\n' >"$TMP/client"
chmod +x "$TMP/client"
rdp_client() { echo "$TMP/client"; }
with_lock ensure_windows
check "the client does not keep the lock" "0" "$(flock -n "$RUN_DIR/lock" true; echo $?)"
for _ in 1 2 3 4 5 6 7 8 9 10; do [ "$(cat "/proc/$(cat "$CLIENT_PID")/comm" 2>/dev/null)" = sleep ] && break; sleep 0.2; done
check "the saved pid is the client's own" "sleep" "$(cat "/proc/$(cat "$CLIENT_PID")/comm" 2>/dev/null)"
kill "$(cat "$CLIENT_PID")"

GW_RDP_EXTRA='/scale:140 -wallpaper'
args=$(rdp_args app)
check "the client attaches without starting anything" "1" "$(grep -cx '/app:program:||golden-window,name:golden-window' <<<"$args")"
check "the client gets the password from its environment" "1" "$(grep -cx '/p:Gw-Test123' <<<"$args")"
check "extra client options are passed one per line" "/scale:140|-wallpaper" "$(tail -2 <<<"$args" | paste -sd '|')"
check "the desktop is not a RemoteApp" "0" "$(rdp_args desktop | grep -c '^/app')"

# Mac programs. The root partition is found by name in a GPT made here: entries at LBA 2,
# an ESP first, the root second at LBA 133120
gpt=$TMP/disk.img
truncate -s 64K "$gpt"
put() { printf "$2" | dd of="$gpt" bs=1 seek="$1" conv=notrunc 2>/dev/null; }
utf16() { printf '%s' "$1" | sed 's/./&\\x00/g'; }
put 512 'EFI PART'
put 584 '\x02\x00\x00\x00\x00\x00\x00\x00'
put 592 '\x80\x00\x00\x00'
put 596 '\x80\x00\x00\x00'
put $((1024 + 32)) '\x00\x08\x00\x00\x00\x00\x00\x00'
put $((1024 + 56)) "$(utf16 'EFI System Partition')"
put $((1152 + 32)) '\x00\x08\x02\x00\x00\x00\x00\x00'
put $((1152 + 56)) "$(utf16 'Darwin ext4 Root')"
check "the root partition is found by its GPT name" "68157440" "$(gpt_offset "$gpt" 'Darwin ext4 Root')"
check "a missing partition is an error" "1" "$(gpt_offset "$gpt" 'Linux'; echo $?)"
check "a disk without a GPT is an error" "1" "$(gpt_offset "$TMP/daemon.pid" "Darwin ext4 Root"; echo $?)"

MAC_ROOT=$TMP/darwin
app="$MAC_ROOT/Applications/Text Editor.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$MAC_ROOT/sbin" "$MAC_ROOT/Applications/.Hidden.app"
cat >"$app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>TextEditor</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon.png</string>
	<key>CFBundleIdentifier</key>
	<string>org.puredarwin.TextEditor</string>
	<key>CFBundleName</key>
	<string>Text Editor</string>
</dict>
</plist>
EOF
: >"$app/Contents/MacOS/TextEditor"
: >"$app/Contents/Resources/AppIcon.png"
: >"$MAC_ROOT/sbin/launchd"
chmod +x "$MAC_ROOT/sbin/launchd"
check "an Info.plist value is read" "org.puredarwin.TextEditor" "$(plist_value "$app/Contents/Info.plist" CFBundleIdentifier)"
check "an app is found by its name" "$app/Contents/MacOS/TextEditor" "$(mac_resolve 'Text Editor')"
check "an app is found by its bundle" "$app/Contents/MacOS/TextEditor" "$(mac_resolve "$app")"
check "an unknown app is an error" "1" "$(mac_resolve Nothing; echo $?)"
check "hidden apps are not listed" "$app" "$(mac_apps)"
mac_menu 2>/dev/null
entry=$APPS_DIR/golden-window-mac-text-editor.desktop
check "the menu entry runs the app" "Exec=\"$GW_SELF\" mac run \"$app\"" "$(grep '^Exec=' "$entry")"
check "the menu entry shows the app's icon" "Icon=$app/Contents/Resources/AppIcon.png" "$(grep '^Icon=' "$entry")"
check "the menu entry matches the window's app_id" "StartupWMClass=org.puredarwin.TextEditor" "$(grep '^StartupWMClass=' "$entry")"
check "Mac programs get a menu folder of their own" "1" "$(grep -c '<Category>X-GoldenWindowMac</Category>' "$MAC_MENU_FILE")"
check "a run directory under /tmp is refused" "1" "$(MAC_RUN=/tmp/x WAYLAND_DISPLAY=w PDLINUX_BIN=/bin/true; (mac_check) 2>/dev/null; echo $?)"

exit $FAILED
