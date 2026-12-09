#!/bin/bash
# Builds the BLINKY live ISO directly on a Debian host (run as root)
set -e
cd "$(dirname "$0")"

lb config --distribution trixie --debian-installer none \
  --bootappend-live "boot=live components toram quiet"
lb build
ls -lh *.iso
