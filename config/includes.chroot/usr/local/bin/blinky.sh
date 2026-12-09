#!/bin/bash
# Disk LED show: random, realistic reads on all disks (read-only)
# Display on tty1: disk list on top, live activity from kernel stats below
E=$'\e'
RUN=/run/blinky; mkdir -p $RUN; rm -f $RUN/err.*
at()   { printf '%s[%d;%dH' "$E" "$1" "$2"; }
info() { lsblk -dno "$1" "$2" 2>/dev/null | sed 's/^ *//;s/ *$//'; }
get_disks() { lsblk -dnpo NAME,TYPE,TRAN | awk '$2=="disk" && $3!="usb"{print $1}'; }

read -r ROWS COLS < <(stty size 2>/dev/null); [ -z "$COLS" ] && COLS=80
printf '%s[?25l' "$E"
trap 'kill $(jobs -p) 2>/dev/null; printf "%s[?25h%s[0m" "$E" "$E"' EXIT
declare -A PID LAST
declare -a A

# One worker per disk: bursts of random reads with random pauses in between
worker() {
  local d=$1 n=${1##*/} blocks k skip
  blocks=$(( $(cat /sys/block/$n/size) / 8 ))          # number of 4k blocks
  (( blocks > 1024 )) || return
  while [ -b "$d" ]; do
    for ((k=RANDOM%20+1; k>0; k--)); do                   # burst: 1-20 reads
      skip=$(( (RANDOM<<30 | RANDOM<<15 | RANDOM) % (blocks-512) ))
      if dd if="$d" of=/dev/null bs=4k count=$((RANDOM%128+1)) skip=$skip \
            iflag=direct status=none 2>/dev/null; then
        [ -e $RUN/err.$n ] && rm -f $RUN/err.$n
      else
        touch $RUN/err.$n
      fi
      sleep 0.0$((RANDOM%5))                              # 0-40 ms between reads
    done
    sleep $((RANDOM%2)).$((RANDOM%10))$((RANDOM%10))      # pause 0-2 s
  done
}

draw_header() {
  printf '%s[0m%s[2J' "$E" "$E"
  at 1 1; printf '%s[1;36m BLINKY  |  %s  |  %d disk(s) found%s[0m' "$E" "$(hostname)" "${#D[@]}" "$E"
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
  local i n s act=0 total=0 col=2 row=$((LIVE+3)) name w
  for i in "${!D[@]}"; do                                 # real reads since last tick?
    n=${D[i]##*/}
    read -r _ _ s _ < /sys/block/$n/stat 2>/dev/null || s=0
    if (( s > ${LAST[$n]:-$s} )); then
      A[i]=1; total=$(( total + s - LAST[$n] )); act=$((act+1))
    else
      A[i]=0
    fi
    LAST[$n]=$s
  done
  at $((LIVE+1)) 1
  printf '%s[K Active: %s[1;32m%d/%d%s[0m   Read: %d MB/s' \
    "$E" "$E" "$act" "${#D[@]}" "$E" $(( total * 512 * 10 / 1048576 ))
  for i in "${!D[@]}"; do
    name=" ${D[i]##*/} "; w=$(( ${#name} + 1 ))
    (( col + w > COLS )) && { row=$((row+2)); col=2; }
    at $row $col
    if   (( A[i] == 1 ));                then printf '%s[30;42m%s%s[0m' "$E" "$name" "$E"  # reading: green
    elif [ -e $RUN/err.${D[i]##*/} ];     then printf '%s[37;41m%s%s[0m' "$E" "$name" "$E"  # error: red
    else                                      printf '%s[37;44m%s%s[0m' "$E" "$name" "$E"  # idle: blue
    fi
    col=$((col+w))
  done
}

OLD=""; T=0; D=()
while true; do
  if (( T % 20 == 0 )); then                              # rescan disks every 2 s
    mapfile -t D < <(get_disks)
    for d in "${D[@]}"; do
      if [[ -z ${PID[$d]} ]] || ! kill -0 "${PID[$d]}" 2>/dev/null; then
        worker "$d" & PID[$d]=$!
      fi
    done
    if (( ${#D[@]} > 0 )) && { [[ "${D[*]}" != "$OLD" ]] || (( T % 600 == 0 || T == 60 )); }; then
      draw_header; OLD="${D[*]}"
    fi
  fi
  if (( ${#D[@]} == 0 )); then
    (( T % 20 == 0 )) && { printf '%s[2J' "$E"; at 1 1; echo " BLINKY: no disks found - still looking ..."; }
    OLD=""
  else
    draw_live
  fi
  sleep 0.1; T=$((T+1))
done
