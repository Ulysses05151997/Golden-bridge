# Arch Linux on the 2019 16-inch MacBook Pro, next to macOS

This MacBook has Apple's T2 chip. Stock Arch Linux does not drive its keyboard, trackpad, audio or Wi-Fi. The t2linux project's Arch ISO and its installer, `t2archinstall`, do. macOS stays; Arch goes on a new partition, and you choose between them at power-on.

Sources, read on 13 December 2026:
- the t2linux wiki (`guides/preinstall.md`, `distributions/arch/installation.md`, `guides/wifi-bluetooth.md`, `guides/hybrid-graphics.md`; commit acfe3b4)
- the archiso-t2 ISO (release tag 2026.09.16)
- the `t2archinstall` source (commit 7abbd49)
- the iwctl man page

## 0. Back up macOS

Make a Time Machine backup. Nothing below deletes macOS, but step 1 repartitions its disk.

## 1. In macOS: make room for Linux

In Disk Utility:

1. Choose the volume to partition, then press **Partition** (top right).
2. Press **+** under the pie chart, and choose **Add Partition**, NOT "Volume".
3. Name: `ARCH`. Format: **ExFAT**. Size: **150 GB**. The size cannot be changed later. golden-window needs about 10 GB for LiberNT's source and build, plus the Windows programs you install; the rest is Arch, the desktop and room to work.
4. Apply, and leave the partition empty. The installer reuses only an empty ExFAT partition at the end of the disk. It refuses to touch any macOS (APFS or HFS+) partition, and stops if it finds data on the ExFAT one.

## 2. In macOS: the USB stick

You need a USB stick of at least 1 GB that plugs into USB-C, or an adapter.

1. Download the ISO from <https://github.com/t2linux/archiso-t2/releases/latest>.
2. Write it with USBImager or balenaEtcher, or in Terminal:

   ```
   diskutil list                                  # find the USB stick: external, physical, /dev/diskN
   sudo diskutil unmountDisk /dev/diskN
   sudo dd if=~/Downloads/<the .iso> of=/dev/rdiskN bs=1m
   ```

   `N` must be the USB stick. `dd` overwrites whatever disk it is given.

## 3. In macOS Recovery: allow Linux to boot

1. Shut down. Power on holding **Command-R** until the screen changes.
2. Choose your user and enter your password.
3. Menu bar: **Utilities → Startup Security Utility**. Enter your password again.
4. Set **Secure Boot** to **No Security**.
5. Set **Allow Boot Media** to **Allow booting from external or removable media**.

## 4. Boot the USB stick and install

1. With the stick plugged in, restart holding **Option (⌥)**. Pick the orange **EFI Boot**; if there are two, try the rightmost first.
2. Wi-Fi: the ISO copies the Wi-Fi firmware from macOS at first login. Connect with:

   ```
   iwctl device list                               # the Wi-Fi device's name, e.g. wlan0
   iwctl --passphrase='YOUR WI-FI PASSWORD' station wlan0 connect 'YOUR NETWORK'
   ```

   A USB-C Ethernet adapter connects by itself.
3. Run `t2archinstall`. Choose:
   - **Prepare Partitions**, which reuses the `ARCH` placeholder. Filesystem **ext4**, bootloader **GRUB**.
   - Your username and password, then desktop **KDE**.
   - In **Extras**:
     - **Use iwd for Wi-Fi backend.** The wiki says Arch's current wpa_supplicant breaks Wi-Fi on these Macs.
     - **Enable Hybrid Graphics (iGPU).** The wiki tested it on the MacBookPro16,1, and it is the wiki's first fix for the AMD card's heat and freezes. It moves the screen to the Intel graphics.
4. When it finishes, remove the stick and restart holding **Option**. Pick **EFI Boot** for Arch, or **Macintosh HD** for macOS.

## 5. In Arch: hand the machine to Claude

Open a terminal (Konsole) and run:

```
curl -fsSL https://claude.ai/install.sh | bash
```

Open a new terminal and run `claude`. Sign in there with `/login`.

Then, in another new terminal, run:

```
claude remote-control   # leave this running
```

If the installer refuses (Anthropic's docs do not list Arch), use `npm install -g @anthropic-ai/claude-code@latest` instead (Node.js 18 or later; not with sudo).

From then on Claude can work on this machine from your phone or claude.ai/code: clone golden-window, run `setup`, `build`, `init` and `menu`, and open Notepad. For Mac programs: `mac setup`, `mac menu`, and open Calculator.
