# BLINKY

Bootable Debian live ISO that makes the disk and NIC LEDs of a bare server blink, with a live status display on screen.

- **Disks:** random, realistic read bursts on every disk. Read-only: nothing is mounted or written, and LVM, mdadm and ZFS are not activated.
- **Network:** all physical NICs (copper, SFP, DAC) are brought up and configured via DHCP. Ports with link get small bursts of link-local layer-2 frames (`01:80:C2:00:00:0E`, ethertype `0x88B5`), which switches do not forward.
- **Display (tty1):** disks, NICs (link, speed, port type, MAC, IPv4, driver) and live activity. Login is available on tty2 (`user` / `live`).
- **Boot:** no boot menu, the system loads into RAM (`toram`), so the stick can be removed after boot.

## Build

Requires a Linux host with Docker. The build runs in a `debian:trixie` container.

```bash
sudo ./build.sh
```

Write the resulting `blinky.iso` to a USB stick (`dd`, or Rufus in DD mode).

## Notes

- Behind a hardware RAID controller without JBOD/HBA mode, Linux only sees the logical volume, so all disks of the array blink together.
- Boot in UEFI mode with Secure Boot disabled.
- Only use on networks where you are allowed to send test traffic.
