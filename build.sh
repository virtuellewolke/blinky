#!/bin/bash
# Builds the BLINKY live ISO in a Debian trixie container (requires Docker, run as root)
set -e
cd "$(dirname "$0")"

docker run --rm --privileged -e DEBIAN_FRONTEND=noninteractive \
  -v "$PWD":/build -w /build debian:trixie bash -c '
  set -e
  apt-get update && apt-get install -y live-build
  lb config --distribution trixie \
    --archive-areas "main non-free-firmware" \
    --debian-installer none \
    --bootappend-live "boot=live components toram quiet"
  lb build
'
ls -lh *.iso
