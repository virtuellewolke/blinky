#!/bin/bash
# Disk LED show with status display on tty1, read-only
DELAY=0.3
E=$'\e'
at()   { printf '%s[%d;%dH' "$E" "$1" "$2"; }
info() { lsblk -dno "$1" "$2" 2>/dev/null | sed 's/^ *//;s/ *$//'; }
get_disks() { lsblk -dnpo NAME,TYPE,TRAN | awk '$2=="disk" && $3!="usb"{print $1}'; }

read -r ROWS COLS < <(stty size 2>/dev/null); [ -z "$COLS" ] && COLS=80
printf '%s[?25l' "$E"; trap 'printf "%s[?25h%s[0m" "$E" "$E"' EXIT
declare -A ERR

draw_header() {
  printf '%s[0m%s[2J' "$E" "$E"
  at 1 1; printf '%s[1;36m BLINKY  |  %s  |  %d disks found%s[0m' "$E" "$(hostname)" "${#D[@]}" "$E"
  at 3 1; printf '%s[1m %-3s %-10s %8s %-5s %-26s %s%s[0m' "$E" "#" "Device" "Size" "Bus" "Model" "Serial" "$E"
  local i
  for i in "${!D[@]}"; do
    at $((4+i)) 1
    printf ' %-3s %-10s %8s %-5s %-26.26s %.20s' "$((i+1))" "${D[i]##*/}" \
      "$(info SIZE "${D[i]}")" "$(info TRAN "${D[i]}")" \
      "$(info MODEL "${D[i]}")" "$(info SERIAL "${D[i]}")"
  done
  LIVE=$((5+${#D[@]}))
  at $LIVE 1; printf '%s[1;36m Activity%s[0m' "$E" "$E"
}

draw_live() {
  local act=$1 i col=2 row=$((LIVE+3)) name w
  at $((LIVE+1)) 1
  printf '%s[K Active: %s[1;32m%-14s%s[0m Round %d' "$E" "$E" "${D[act]}" "$E" "$ROUND"
  at $row 1; printf '%s[J' "$E"
  for i in "${!D[@]}"; do
    name=" ${D[i]##*/} "; w=$(( ${#name} + 1 ))
    (( col + w > COLS )) && { row=$((row+2)); col=2; }
    at $row $col
    if   (( i == act ));          then printf '%s[30;42m%s%s[0m' "$E" "$name" "$E"   # active: green
    elif [[ -n ${ERR[${D[i]}]} ]]; then printf '%s[37;41m%s%s[0m' "$E" "$name" "$E"   # error: red
    else                               printf '%s[37;44m%s%s[0m' "$E" "$name" "$E"   # waiting: blue
    fi
    col=$((col+w))
  done
}

ROUND=0; OLD=""
while true; do
  mapfile -t D < <(get_disks)
  if [ ${#D[@]} -eq 0 ]; then
    printf '%s[2J' "$E"; at 1 1; echo " BLINKY: no disks found - still looking ..."
    OLD=""; sleep 3; continue
  fi
  if [[ "${D[*]}" != "$OLD" ]] || (( ROUND % 20 == 0 )); then draw_header; OLD="${D[*]}"; fi
  n=${#D[@]}; ORDER=($(seq 0 $((n-1)))); (( n > 2 )) && ORDER+=($(seq $((n-2)) -1 1))
  for i in "${ORDER[@]}"; do
    draw_live "$i"
    timeout "$DELAY" dd if="${D[i]}" of=/dev/null bs=1M iflag=direct status=none
    rc=$?
    if (( rc != 0 && rc != 124 )); then ERR[${D[i]}]=1; else unset "ERR[${D[i]}]"; fi
  done
  ROUND=$((ROUND+1))
done
