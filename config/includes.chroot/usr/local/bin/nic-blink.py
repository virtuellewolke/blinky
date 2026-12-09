#!/usr/bin/python3
# Random, harmless layer-2 traffic on all NICs with link (for the activity LEDs)
# Destination 01:80:C2:00:00:0E is link-local and not forwarded by switches.
import os, random, socket, time

DST   = bytes.fromhex("0180c200000e")
ETYPE = b"\x88\xb5"                      # IEEE Local Experimental Ethertype
socks, nxt = {}, {}

def nics():
    for i in os.listdir("/sys/class/net"):
        p = f"/sys/class/net/{i}"
        if not os.path.exists(p + "/device"):
            continue                      # physical hardware only
        try:
            if open(p + "/carrier").read().strip() != "1":
                continue                  # ports with link only
            mac = bytes.fromhex(open(p + "/address").read().strip().replace(":", ""))
        except OSError:
            continue
        yield i, mac

while True:
    now = time.monotonic()
    for i, mac in nics():
        if now < nxt.get(i, 0):
            continue
        try:
            s = socks.get(i)
            if s is None:
                s = socket.socket(socket.AF_PACKET, socket.SOCK_RAW)
                s.bind((i, 0))
                socks[i] = s
            for _ in range(random.randint(1, 20)):           # burst: 1-20 frames
                s.send(DST + mac + ETYPE + b"BLINKY" + os.urandom(random.randint(40, 1400)))
        except OSError:
            socks.pop(i, None)
        nxt[i] = now + random.uniform(0.1, 1.5)              # pause 0.1-1.5 s
    time.sleep(0.02)
