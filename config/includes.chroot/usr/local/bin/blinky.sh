#!/bin/bash
# BLINKY: random, realistic reads on all disks (read-only)
# Display on tty1: disks, network interfaces, live activity of disks and NICs
E=$'\e'
RUN=/run/blinky; mkdir -p $RUN; rm -f $RUN/err.*
at()   { printf '%s[%d;%dH' "$E" "$1" "$2"; }
hd()   { at "$1" 1; printf '%s[1;36m %s%s[0m' "$E" "$2" "$E"; }
info() { lsblk -dno "$1" "$2" 2>/dev/null | sed 's/^ *//;s/ *$//'; }
get_disks() { lsblk -dnpo NAME,TYPE,TRAN | awk '$2=="disk" && $3!="usb"{print $1}'; }
get_nics()  { local n; for n in /sys/class/net/*; do [ -e "$n/device" ] && echo "${n##*/}"; done; }

read -r ROWS COLS < <(stty size 2>/dev/null); [ -z "$COLS" ] && COLS=80
printf '%s[?25l' "$E"
trap 'kill $(jobs -p) 2>/dev/null; printf "%s[?25h%s[0m" "$E" "$E"' EXIT
declare -A PID LAST LTX LRX
declare -a A NA NC

# One worker per disk: bursts of random reads with random pauses in between
worker() {
  local d=$1 n=${1##*/} blocks k skip
  blocks=$(( $(cat /sys/block/$n/size) / 8 ))
  (( blocks > 1024 )) || return
  while [ -b "$d" ]; do
    for ((k=RANDOM%20+1; k>0; k--)); do
      skip=$(( (RANDOM<<30 | RANDOM<<15 | RANDOM) % (blocks-512) ))
      if dd if="$d" of=/dev/null bs=4k count=$((RANDOM%128+1)) skip=$skip \
            iflag=direct status=none 2>/dev/null; then
        [ -e $RUN/err.$n ] && rm -f $RUN/err.$n
      else
        touch $RUN/err.$n
      fi
      sleep 0.0$((RANDOM%5))
    done
    sleep $((RANDOM%2)).$((RANDOM%10))$((RANDOM%10))
  done
}

draw_header() {
  local i
  printf '%s[0m%s[2J' "$E" "$E"
  at 1 1; printf '%s[1;36m BLINKY  |  %s  |  %d disk(s)  |  %d NIC(s)%s[0m' \
    "$E" "$(hostname)" "${#D[@]}" "${#N[@]}" "$E"

  hd 3 "Disks"
  at 4 1; printf '%s[1m %-3s %-10s %8s %-5s %-26s %s%s[0m' "$E" "#" "Device" "Size" "Bus" "Model" "Serial" "$E"
  (( ${#D[@]} == 0 )) && { at 5 1; printf ' none found'; }
  for i in "${!D[@]}"; do
    at $((5+i)) 1
    printf ' %-3s %-10s %8s %-5s %-26.26s %.20s' "$((i+1))" "${D[i]##*/}" \
      "$(info SIZE "${D[i]}")" "$(info TRAN "${D[i]}")" \
      "$(info MODEL "${D[i]}")" "$(info SERIAL "${D[i]}")"
  done

  NET=$((6 + (${#D[@]} > 0 ? ${#D[@]} : 1)))
  hd $NET "Network"
  at $((NET+1)) 1; printf '%s[1m %-12s %-4s %5s %-6s %-17s %-18s %s%s[0m' "$E" "Interface" "Link" "Speed" "Port" "MAC" "IPv4" "Driver" "$E"
  (( ${#N[@]} == 0 )) && { at $((NET+2)) 1; printf ' none found'; }

  LIVE=$((NET + 3 + (${#N[@]} > 0 ? ${#N[@]} : 1)))
  hd $LIVE "Activity"
}

draw_nics() {
  local j i c s sp port mac ip drv lc lt
  for j in "${!N[@]}"; do
    i=${N[j]}
    c=$(cat /sys/class/net/$i/carrier 2>/dev/null || echo 0)
    s=$(cat /sys/class/net/$i/speed 2>/dev/null || echo -1)
    if [[ $c == 1 ]]; then lc="1;32"; lt="UP"; else lc="1;31"; lt="DOWN"; fi
    sp="-"
    if [[ $c == 1 && $s -gt 0 ]]; then
      if (( s >= 1000 && s % 1000 == 0 )); then sp="$((s/1000))G"; else sp="${s}M"; fi
    fi
    case "$(ethtool "$i" 2>/dev/null | awk -F': ' '/Port:/{print $2; exit}')" in
      "Twisted Pair")         port="Copper" ;;
      FIBRE)                  port="Fiber" ;;
      "Direct Attach Copper") port="DAC" ;;
      ""|None)                port="-" ;;
      *)                      port="Other" ;;
    esac
    mac=$(cat /sys/class/net/$i/address 2>/dev/null)
    ip=$(ip -4 -o addr show dev "$i" 2>/dev/null | awk '{print $4; exit}')
    drv=$(readlink /sys/class/net/$i/device/driver 2>/dev/null); drv=${drv##*/}
    at $((NET+2+j)) 1
    printf ' %-12.12s %s[%sm%-4s%s[0m %5s %-6s %-17s %-18s %.10s%s[K' \
      "$i" "$E" "$lc" "$lt" "$E" "$sp" "$port" "$mac" "${ip:--}" "$drv" "$E"
  done
}

box() {  # box <Text> <Farbcode>
  local name=" $1 " w
  w=$(( ${#name} + 1 ))
  (( BC + w > COLS )) && { BR=$((BR+2)); BC=7; }
  at $BR $BC; printf '%s[%sm%s%s[0m' "$E" "$2" "$name" "$E"
  BC=$((BC+w))
}

draw_live() {
  local i n s act=0 total=0 tx rx c nact=0 ttx=0 trx=0

  # Disks: real reads since last tick?
  for i in "${!D[@]}"; do
    n=${D[i]##*/}
    read -r _ _ s _ < /sys/block/$n/stat 2>/dev/null || s=0
    if (( s > ${LAST[$n]:-$s} )); then
      A[i]=1; total=$(( total + s - LAST[$n] )); act=$((act+1))
    else
      A[i]=0
    fi
    LAST[$n]=$s
  done

  # NICs: packets sent/received since last tick?
  for i in "${!N[@]}"; do
    n=${N[i]}
    read -r tx < /sys/class/net/$n/statistics/tx_packets 2>/dev/null || tx=0
    read -r rx < /sys/class/net/$n/statistics/rx_packets 2>/dev/null || rx=0
    read -r c  < /sys/class/net/$n/carrier 2>/dev/null || c=0
    if (( tx > ${LTX[$n]:-$tx} || rx > ${LRX[$n]:-$rx} )); then
      NA[i]=1; nact=$((nact+1))
      ttx=$(( ttx + tx - ${LTX[$n]:-$tx} )); trx=$(( trx + rx - ${LRX[$n]:-$rx} ))
    else
      NA[i]=0
    fi
    NC[i]=$c; LTX[$n]=$tx; LRX[$n]=$rx
  done

  at $((LIVE+1)) 1
  if (( ${#D[@]} )); then
    printf '%s[K Disks:   %s[1;32m%d/%d active%s[0m   Read: %d MB/s' \
      "$E" "$E" "$act" "${#D[@]}" "$E" $(( total * 512 * 10 / 1048576 ))
  else
    printf '%s[K Disks:   none found - still looking ...' "$E"
  fi
  at $((LIVE+2)) 1
  printf '%s[K NICs:    %s[1;32m%d/%d active%s[0m   TX: %d pkt/s   RX: %d pkt/s' \
    "$E" "$E" "$nact" "${#N[@]}" "$E" $(( ttx * 10 )) $(( trx * 10 ))

  BR=$((LIVE+4)); BC=7
  at $BR 2; printf '%s[1mHDD%s[0m' "$E" "$E"
  for i in "${!D[@]}"; do
    if   (( A[i] == 1 ));             then box "${D[i]##*/}" "30;42"
    elif [ -e $RUN/err.${D[i]##*/} ]; then box "${D[i]##*/}" "37;41"
    else                                   box "${D[i]##*/}" "37;44"
    fi
  done

  BR=$((BR+2)); BC=7
  at $BR 2; printf '%s[1mNET%s[0m' "$E" "$E"
  for i in "${!N[@]}"; do
    if   (( NA[i] == 1 ));   then box "${N[i]}" "30;42"
    elif [[ ${NC[i]} != 1 ]]; then box "${N[i]}" "37;41"
    else                          box "${N[i]}" "37;44"
    fi
  done

  at $((BR+2)) 2
  printf '%s[30;42m green %s[0m active   %s[37;44m blue %s[0m idle   %s[37;41m red %s[0m error / no link%s[K' \
    "$E" "$E" "$E" "$E" "$E" "$E" "$E"
}

OLD=""; T=0; D=(); N=()
while true; do
  if (( T % 20 == 0 )); then                      # every 2 s: rescan hardware
    mapfile -t D < <(get_disks)
    mapfile -t N < <(get_nics)
    for d in "${D[@]}"; do
      if [[ -z ${PID[$d]} ]] || ! kill -0 "${PID[$d]}" 2>/dev/null; then
        worker "$d" & PID[$d]=$!
      fi
    done
    SIG="${D[*]}|${N[*]}"
    if [[ "$SIG" != "$OLD" ]] || (( T % 600 == 0 || T == 60 )); then
      draw_header; OLD=$SIG
    fi
    draw_nics
  fi
  draw_live
  sleep 0.1; T=$((T+1))
done
