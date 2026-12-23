# golden-window

**Windows programs on Arch Linux, each in its own Linux window, run by LiberNT: an open-source NT system. No copy of Windows, no licence, no cost.**

```
golden-window run notepad
```

Notepad opens as an ordinary window on your Linux desktop. It is running inside LiberNT, in a QEMU/KVM machine you never see.

Mac programs work the same way, with no machine at all:

```
golden-window mac run Calculator
```

PureDarwin's Calculator opens as an ordinary window. PureDarwin is Apple's open-source Darwin with its own Cocoa frameworks, and here it runs on the Linux kernel itself. See [Mac programs](#mac-programs).

## How it works

```
 Arch Linux (your desktop)                       QEMU/KVM machine, no display
 ┌──────────────────────────────┐                ┌──────────────────────────────────┐
 │ application menu             │                │ LiberNT (GPL, NT 10 compatible)  │
 │   └ golden-window run X ─────┼─ serial pipe ─▶│   golden-launch: starts X        │
 │                              │                │                                  │
 │ xfreerdp3 /app (RemoteApp) ◀─┼── RDP 3389 ───▶│   rdpserver + RemoteApp (rail.c) │
 │   one Linux window per       │  127.0.0.1     │   lists the session's windows,   │
 │   Windows window             │                │   sends each to the client       │
 └──────────────────────────────┘                └──────────────────────────────────┘
```

- **The machine.** LiberNT boots from a disk image built from source. The image is a fork of ReactOS that targets NT 10. QEMU runs it with KVM, and nothing of it is drawn on your screen. golden-window builds it with no boot menu and without the network debugger of LiberNT's debug builds, which would otherwise take the machine's only network card.
- **The windows.** LiberNT ships an RDP server built on FreeRDP. golden-window adds RemoteApp to that server (MS-RDPERP, the protocol behind "RemoteApp"). The server tells the client about every top-level window in the session. `xfreerdp3` then draws each one as a separate Linux window, with its own title and taskbar entry, that you move and close like any other.
- **Starting programs.** A small program, `golden-launch`, runs in LiberNT after sign-in. The host sends it "run notepad" over a serial port that QEMU connects to a pipe. It starts the program with the shell, so shortcuts and documents work as well as programs. The host sends nothing until `golden-launch` says "ready": before LiberNT owns that port, the UEFI firmware reads it as a keyboard, and a stray byte would stop the boot.
- **First boot.** LiberNT has no password and Remote Desktop off. The host shows LiberNT a small folder as a FAT disk. It holds a script that sets a random password, keeps automatic sign-in working, turns Remote Desktop on, and closes LiberNT's first-run wizard, since golden-window has already made the account. The password never leaves your machine, and the RDP port listens on 127.0.0.1 only.

## Install (Arch)

```
git clone https://github.com/Ulysses05151997/Golden-bridge.git
cd Golden-bridge/golden-window
bin/golden-window setup     # qemu-desktop, edk2-ovmf, freerdp and the build tools (pacman)
bin/golden-window build     # fetches LiberNT, applies libernt/patches, builds the image (an hour or more)
bin/golden-window init      # this machine's disk and password
bin/golden-window menu      # Notepad, WordPad, Paint, Calculator, ... in the application menu
bin/golden-window run notepad
```

Optional: `ln -s "$PWD/bin/golden-window" ~/.local/bin/`.

## Commands

| Command | What it does |
|---|---|
| `run PROGRAM [ARGS]` | Starts a Windows program (an `.exe`, a path in LiberNT, a shortcut or a document). Starts the machine first if needed. |
| `menu` | Adds the programs every LiberNT has to the application menu, under **Windows programs**. |
| `sync` | Adds every program in LiberNT's Start menu to the application menu, including ones you installed. |
| `desktop` | Shows the whole LiberNT desktop in one window. Use it to install software. |
| `start` / `stop` / `status` | The machine. `stop` shuts LiberNT down and powers it off, in seconds. Save your work first: see Limits. |
| `log` | Follows LiberNT's debug output. |
| `reset` | Discards everything installed in LiberNT and goes back to the freshly built image. |

Settings live in `~/.config/golden-window/config`: memory, processors, port, network card, firmware, and extra FreeRDP options.

## Mac programs

```
golden-window mac setup              # pdlinux and PureDarwin 2026.12.1 (a 660 MB download, 3.6 GB on disk)
golden-window mac menu               # Calculator, Text Editor, Terminal, ... under Mac programs
golden-window mac run "Text Editor"
```

- **What runs them.** [PureDarwin](https://github.com/PureDarwin/PureDarwin) is Apple's open-source Darwin with its own AppKit, Foundation and Wayland desktop. [pdlinux](https://github.com/PureDarwin/pdlinux) loads Mach-O programs on the Linux kernel. It turns Darwin system calls into Linux ones, and its own broker, machd, carries Mach messages. PureDarwin's launchd runs as the first process of the Mac side, and each Mac window is a window of your Wayland desktop. Nothing from Apple's macOS is used.
- **What `mac setup` does.** It builds the pdlinux loader from source at a pinned commit (`gcc`, seconds). It downloads PureDarwin's release image from GitHub and checks it against its SHA-256. It then copies the system out of the image's ext4 partition with `debugfs`, so it needs neither root nor a mount. In testing, the whole step took 22 seconds.
- **Commands.** `mac run APP [ARGS]` takes an app's name, a `.app` bundle or a Mach-O file. Names are looked up in PureDarwin's Applications and Utilities and in `~/Applications`. `mac list` names the apps, `mac menu` / `mac unmenu` add or remove them in the application menu, and `mac start` / `mac stop` / `mac status` control the Mac side.
- **Where things live.** The system is in `~/.local/share/golden-window/mac/root`. What the programs write (preferences, `/var`, `/Users`) goes to `~/.local/share/golden-window/mac/state` and is kept. Your Linux files appear to Mac programs under `/Volumes/Linux`.
- **Limits.** It needs a Wayland session, which is Plasma's default; PureDarwin's release has no X11 libraries. Menus are drawn inside each window, not in a menu bar. PureDarwin says most graphical macOS applications do not run yet, though the stock macOS Firefox does. golden-window has tested only PureDarwin's own apps.

## What is in this folder

- `bin/golden-window`: the host tool (bash).
- `libernt/patches/`: the changes golden-window makes to LiberNT, applied in order by `build`:
  - `0001`: RemoteApp in the RDP server (`base/services/rdpserver/rail.c`): window list, create/update/delete orders, activation, minimize/maximize/close, moves, the system menu, and starting programs. The session agent (`agent.c`) lists the session's windows and acts on them. `golden-launch.c` is the in-guest launcher. The FreeRDP RemoteApp server channel is added to LiberNT's FreeRDP build.
  - `0002`: each window's own icon, sent to the client, so the Linux taskbar shows it.
  - `0003`: a LiberNT kernel fix. Plug and Play never installed the driver of a device made with `SwDeviceCreate`, so the RDP server's remote display never started.
  - `0004`: reconnecting. The service keeps the session's remote display between connections, and a client that connects again gets the desktop back from LiberNT's "disconnected display".
- `share/golden-window.svg`: the menu icon.
- `tests/host-protocol.sh`: 43 checks of the host tool against a fake guest, a hand-made GPT disk and a fake PureDarwin tree.
- `MACBOOK.md`: installing Arch next to macOS on a T2 MacBook (the 2019 16-inch MacBook Pro), ready for golden-window.

## Limits today

- LiberNT is not Windows. A program runs here only if it runs on LiberNT. Its compatibility is ReactOS's plus LiberNT's NT 10 work.
- Each window is cut out of LiberNT's desktop image. A window covered by another LiberNT window shows what covers it. Windows open side by side look right.
- One RDP connection at a time. `desktop` closes the app windows' connection; the programs keep running.
- RemoteApp windows are sent as plain RDP bitmaps, not through the RDP graphics pipeline: FreeRDP's X11 client draws RemoteApp windows only from bitmaps.
- Linux files are not shared with LiberNT yet.
- `stop` does not wait for programs with unsaved work. Tested with Notepad holding unsaved text: LiberNT powered off in 9 seconds. Save in each program before `stop`.

## Licences and the LiberNT name

golden-window's own code is GPL-3.0-or-later, like the LiberNT code it changes. LiberNT's [TRADEMARK.md](https://github.com/LiberNT/LiberNT/blob/master/TRADEMARK.md) asks that modified builds not be passed on under the LiberNT name. golden-window therefore ships no LiberNT image: everyone builds their own from LiberNT's source and these patches.
