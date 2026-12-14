#!/bin/bash
# Builds the BLINKY live ISO in a Debian trixie container (requires Docker, run as root)
set -e
cd "$(dirname "$0")"
command -v docker >/dev/null || { echo "Docker not found: apt install -y docker.io"; exit 1; }

docker run --rm --privileged -e DEBIAN_FRONTEND=noninteractive \
  -v "$PWD":/build -w /build debian:trixie bash -c '
  set -e
  apt-get update && apt-get install -y live-build
  lb clean
  lb config --distribution trixie \
    --archive-areas "main non-free-firmware" \
    --debian-installer none \
    --bootappend-live "boot=live components toram quiet loglevel=3 systemd.show_status=false rd.udev.log_level=3 consoleblank=0 ixgbe.allow_unsupported_sfp=1"
  cp -r /usr/share/live/build/bootloaders config/
  find config/bootloaders -type f -name "*.cfg" -exec sed -i "s/^timeout .*/timeout 1/I" {} +
  CFG=config/bootloaders/grub-pc/config.cfg
  sed -i "/set timeout/d;/set default/d" $CFG
  printf "set default=0\nset timeout=0\n" >> $CFG
  lb build
'
mv -f live-image-amd64.hybrid.iso blinky.iso
ls -lh blinky.iso
