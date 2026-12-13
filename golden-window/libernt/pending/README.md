# Pending patches

Patches here are written and compile with the LiberNT build's own flags, but have not yet passed a boot test.
`golden-window build` does not apply them: it applies `libernt/patches/*.patch` only.
A patch moves to `libernt/patches/` once it has passed the boot test.

- `0002-remoteapp-window-icons.patch`: sends each window's icon (32x32, 32-bit with alpha) to the RemoteApp client, so LiberNT windows show their own icons on the Linux taskbar. Applies on top of 0001.
