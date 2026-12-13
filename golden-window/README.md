# golden-window

**Windows programs on Arch Linux, each in its own Linux window, run by LiberNT: an open-source NT system. No copy of Windows, no licence, no cost.**

```
golden-window run notepad
```

Notepad opens as an ordinary window on your Linux desktop. It is running inside LiberNT, in a QEMU/KVM machine you never see.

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

## What is in this folder

- `bin/golden-window`: the host tool (bash).
- `libernt/patches/`: the changes golden-window makes to LiberNT, applied in order by `build`:
  - `0001`: RemoteApp in the RDP server (`base/services/rdpserver/rail.c`): window list, create/update/delete orders, activation, minimize/maximize/close, moves, the system menu, and starting programs. The session agent (`agent.c`) lists the session's windows and acts on them. `golden-launch.c` is the in-guest launcher. The FreeRDP RemoteApp server channel is added to LiberNT's FreeRDP build.
  - `0002`: each window's own icon, sent to the client, so the Linux taskbar shows it.
  - `0003`: a LiberNT kernel fix. Plug and Play never installed the driver of a device made with `SwDeviceCreate`, so the RDP server's remote display never started.
  - `0004`: reconnecting. The service keeps the session's remote display between connections, and a client that connects again gets the desktop back from LiberNT's "disconnected display".
- `share/golden-window.svg`: the menu icon.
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
