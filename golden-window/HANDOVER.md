# golden-window: handover

Status as of 13 December 2026. Updated as the work proceeds.

## Decisions made

- **Host OS: Arch Linux.** Ulysses already runs it on the 2019 MacBook Pro. Its rolling QEMU, OVMF and FreeRDP 3 packages are current.
- **Windows layer: LiberNT** (github.com/LiberNT/LiberNT, GPL-3.0, a ReactOS fork targeting NT 10), pinned to commit `b8d3a5fc1727c97b5717c199d40bf74537bfe273`. Ulysses settled the licensing question: LiberNT is open source, proceed.
- **Integration: RDP RemoteApp.** LiberNT already ships an RDP server built on FreeRDP. RemoteApp was missing, so golden-window adds it. Each Windows window becomes its own Linux window through `xfreerdp3 /app`.
- **Project home: this folder of Golden-bridge.** Creating a new `golden-window` repository was refused with "403 Resource not accessible by integration": the session's GitHub access cannot create repositories. Move the folder to its own repository whenever you like; nothing in it depends on Golden-bridge.
- **No LiberNT images are distributed.** LiberNT's TRADEMARK.md asks that modified builds not carry its name, so users build their own image from source plus `libernt/patches/`.

## What exists

| Piece | Path | State |
|---|---|---|
| Host tool | `bin/golden-window` | Written; passes shellcheck and `tests/host-protocol.sh` (18 checks against a fake guest) |
| RemoteApp in the RDP server | `libernt/patches/0001-*.patch` → `base/services/rdpserver/rail.c`, `rail.h`, changes to `rdpserver.c`, `agent.c`, `agent.h` | Compiles with the LiberNT build's own flags (`-Werror -Wall`) |
| Guest launcher | same patch → `base/services/rdpserver/golden-launch.c`, Run key in `rdpserver_reg.inf` | Compiles |
| FreeRDP RemoteApp server channel | same patch → `sdk/lib/3rdparty/freerdp/CMakeLists.txt` | Compiles |
| Boot test of the whole chain | — | See "Test results" |

The patch applies cleanly to a fresh checkout of the pinned commit and reproduces the tested files byte for byte, CRLF line ends of the `.inf` included.

## Test results

To be filled in from the boot test running in the build container (QEMU without KVM, so emulated and slow).

## What remains

- Boot test: sign-in, settings applied, `golden-launch` answering on COM2, an RDP RemoteApp connection, Notepad as its own window.
- Window icons (RemoteApp icon orders); they are not sent today.
- Sharing Linux files with LiberNT (FreeRDP drive redirection to the server's file transfer).
- Upstreaming to LiberNT. Their AGENTS.md requires, among other things, a Windows 11-checked test for every feature and no comments in code diffs. The patch follows the project's style, but it has not been prepared to those rules.
