#!/bin/bash
# Chaser light across all physical disks, boot stick (USB) excluded, read-only
while true; do
  mapfile -t D < <(lsblk -dnpo NAME,TYPE,TRAN | awk '$2=="disk" && $3!="usb"{print $1}')
  n=${#D[@]}; [ "$n" -eq 0 ] && { sleep 5; continue; }
  for ((i=0; i<n; i++)); do
    timeout 0.3 dd if="${D[i]}" of=/dev/null bs=1M iflag=direct status=none
  done
  for ((i=n-2; i>0; i--)); do   # Knight Rider: back
    timeout 0.3 dd if="${D[i]}" of=/dev/null bs=1M iflag=direct status=none
  done
done
