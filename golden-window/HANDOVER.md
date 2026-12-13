# golden-window: handover

Status as of 13 December 2026.

**It works end to end.** On a fresh LiberNT disk, `golden-window run notepad` opens Notepad as its own Linux window. It has its own title, its own taskbar entry and Notepad's own icon, and it takes mouse and keyboard input. `golden-window sync` put LiberNT's 31 Start-menu programs in the Linux menu, and one of those entries opened Calculator as its own window. The client can disconnect and connect again and get the same windows back. `golden-window stop` powers LiberNT off in seconds.

## Decisions made

- **Host OS: Arch Linux.** Ulysses already runs it on the 2019 MacBook Pro. Its rolling QEMU, OVMF and FreeRDP 3 packages are current.
- **Windows layer: LiberNT** (github.com/LiberNT/LiberNT, GPL-3.0, a ReactOS fork targeting NT 10), pinned to commit `b8d3a5fc1727c97b5717c199d40bf74537bfe273`. Ulysses settled the licensing question: LiberNT is open source, proceed.
- **Integration: RDP RemoteApp.** LiberNT already ships an RDP server built on FreeRDP. RemoteApp was missing, so golden-window adds it. Each Windows window becomes its own Linux window through `xfreerdp3 /app`.
- **Project home: this folder of Golden-bridge.** Creating a new `golden-window` repository was refused with "403 Resource not accessible by integration": the session's GitHub access cannot create repositories. Move the folder to its own repository whenever you like; nothing in it depends on Golden-bridge.
- **No LiberNT images are distributed.** LiberNT's TRADEMARK.md asks that modified builds not carry its name, so users build their own image from source plus `libernt/patches/`.

## What exists

| Piece | Path | State |
|---|---|---|
| Host tool | `bin/golden-window` | Tested against the real guest. Passes `tests/host-protocol.sh` (30 checks against a fake guest). `shellcheck -S warning` reports nothing. |
| RemoteApp in the RDP server, guest launcher | `libernt/patches/0001-rdpserver-remoteapp-and-host-launcher.patch` | Boot-tested |
| Window icons | `libernt/patches/0002-remoteapp-window-icons.patch` | Boot-tested: each Notepad and Calculator X window carries a 32x32 `_NET_WM_ICON` |
| Kernel fix: drivers of software devices | `libernt/patches/0003-pnp-install-drivers-of-software-devices.patch` | Boot-tested |
| Reconnecting | `libernt/patches/0004-rdpserver-reconnect-keeps-the-display.patch` | Boot-tested |

`golden-window build` applies the four patches in order to a clean checkout of the pinned commit. Applied that way, they reproduce all 11 changed LiberNT files byte for byte. That was checked after the last change.

## Test results

All tests ran in this build container. It has no KVM, so QEMU emulates the processor (TCG). On the MacBook with KVM, every step that waits on LiberNT will be many times faster.

**Fresh disk, two connections, timed stop:**

| Step | Time |
|---|---|
| Fresh disk, first boot to "ready" (sign-in, settings script, launcher answering) | 71 s |
| Reboot to "ready" | 55 s |
| `golden-window run notepad` returns | 0.3 s |
| First Notepad window on the Linux desktop | about 40 s after `run` (first RDP connection) |
| Client killed, `run notepad` again: second connection | about 7 s from launch to the RemoteApp channel; both Notepads listed and drawn |
| `golden-window stop` | 4.2 s to ACPI S5 power-off; QEMU exits on its own |

**Menu and input:**

| Step | Result |
|---|---|
| Boot of the same disk to "ready" | 39 s |
| `golden-window sync` | 0.5 s. It wrote 31 menu entries from LiberNT's Start menu: Calculator, Notepad, Paint, WordPad, Command Prompt, Task Manager, Registry Editor, Solitaire, and others. |
| The Calculator entry (`golden-window open start-calculator`) | Calculator on the Linux desktop 10 s later, with its icon |
| Mouse: clicking 7 + 8 = in Calculator | 15 |
| Keyboard: typing `Hello World! (A*B) #1` into Notepad | Exactly that text |
| `stop` with that unsaved Notepad text open | Powered off in 9.2 s. Nothing waited for the unsaved work. |

**Checked in X** (Xvfb, `xprop`, `xwininfo`, screenshots):
- Each program is a separate X window with its own title and WM_CLASS `"RAIL", "golden-window"`.
- The screenshots show the programs drawn as normal Linux windows.
- Over 30 s of sampling, no extra or flickering windows appeared.

## What was wrong, and what fixed it

Each item was found in a boot test, then fixed and retested.

1. **The launcher waited on the wrong serial port.** The kernel debugger owns the first UART, so the host's port is COM1 and there is no COM2. `golden-launch` now opens every port and answers on the one the host uses.
2. **LiberNT's first-run wizard** would have opened on the Linux desktop. The settings script closes it and removes it from startup.
3. **No network.** The debug build gave the only network card to the kernel network debugger. The build now sets `BOOTLOADER_DEBUG_PORT=FILE`, which keeps the serial log, and `BOOTLOADER_TIMEOUT=0`, which skips the boot menu.
4. **The boot stopped at the boot menu.** UEFI reads the serial port as a keyboard, and the host's early pings counted as keypresses. The host now sends nothing until the launcher says "ready".
5. **QEMU and the RDP client held the command lock**, so every later `run` waited for the machine to stop. Both now start without it.
6. **The RDP server's remote display never started** (ERRINFO_CLOSE_STACK_ON_DRIVER_NOT_READY). This was a LiberNT kernel bug: Plug and Play never installed the driver of a device made with `SwDeviceCreate`. Patch 0003 fixes it.
7. **The client refused every window.** The server sent window-support level 3, FreeRDP's default. FreeRDP's client accepts only one value there (0, 1 or 2), so it rejected every window order. The server now sends 2, as Windows does.
8. **Windows were black.** FreeRDP's X11 client draws RemoteApp windows only from plain bitmap updates, not from the RDP graphics pipeline. In RemoteApp mode the server now sends bitmaps.
9. **A second connection failed.** win32k cannot take a display away, so when a client leaves, LiberNT moves the desktop to a "disconnected display". Patch 0004 fixes this in two parts:
   - The service now makes the session's remote display itself and keeps it between connections.
   - On reconnect, the agent finds the desktop parked on the disconnected display and switches it back to the remote one.
10. **`stop` did not power LiberNT off.** Two causes:
    - Once a client has connected, the session no longer has the console, and `ExitWindowsEx` from it does nothing. The launcher now calls `InitiateSystemShutdownExW`, as `shutdown /s` does.
    - At system shutdown the RDP service ended its sessions itself, and LiberNT's shutdown then hung for good (killed after 2 minutes). The service now leaves the sessions to end with the machine.
11. **"Finish Setup" showed up in the synced menu.** It is the Start-menu shortcut to LiberNT's first-run wizard, which golden-window already closes. The settings script now deletes the shortcut. The first `sync` listed 32 programs; after the fix it lists 31, without it.

## What remains

- **Unsaved work on `stop`.** `stop` does not wait for programs with unsaved work (tested with Notepad, above). The README tells users to save first. A real fix needs LiberNT's shutdown to ask each program to save and show the prompt in its Linux window. Today `stop` disconnects the client before the shutdown.
- **Calculator drops a fast Shift.** A Shift pressed and released within the same instant (e.g. `xdotool key shift+8`) reaches Calculator as a plain `8`. A slow Shift works, and Notepad gets every Shift right. Calculator reads keys through a keyboard hook with `GetKeyboardState` (`base/applications/calc/winmain.c`). This is a LiberNT issue, not a golden-window one, and it may not show at human typing speed with KVM.
- **A short-lived window every ~13 s.** The server logs a window that is gone before its icon is asked for (class empty, process 0). It never reaches the Linux desktop. What creates it has not been identified.
- **Sharing Linux files with LiberNT** (FreeRDP drive redirection to the server's file transfer).
- **Upstreaming to LiberNT.** Their AGENTS.md requires, among other things, a Windows 11-checked test for every feature, kernel tests for kernel changes, and no comments in code diffs. The patches follow the project's style, but they have not been prepared to those rules.
