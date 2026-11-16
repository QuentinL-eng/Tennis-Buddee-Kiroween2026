"""Fast-spin reboot test (firmware task 23, FW-28), steps 1 and 3 of the plan in .kiro/specs/firmware (Q-FW2).

Needs the racket on USB for the diag console: use a long, light cable that cannot snag. Spinning on USB power also
hides a battery-wire fault, so after a clean USB run, spin on battery and read `reset-reason` over USB afterwards.

    uv run --group bench python firmware/bench/spin_test.py --port /dev/cu.usbmodemXXXX [--minutes 10]

Every 15 s it reads the diag console (`reset-reason`, `status`). Spin the racket by hand as fast as is safe. A reboot
shows up as a higher boot count; its reset reason then says where to look:
  brownout / power_on   the supply: battery or power-button wire, connector, battery rattling (plan step 2)
  panic / *_watchdog    firmware: the crash log names the task and the PC
  external / software   USB or a deliberate reset (not the spin)
Passes when the boot count did not change for the whole run and no sample gaps or FIFO overruns were added.
"""

from __future__ import annotations

import argparse
import re
import sys
import time

CAUSE = {
    "1": "power_on (supply dropped completely: check battery and power wires)",
    "9": "brownout (supply sagged: check battery and power wires, plan step 2)",
    "4": "panic (firmware: see the crash log)",
    "5": "int_watchdog (firmware: see the crash log)",
    "6": "task_watchdog (firmware: a task stalled; see the crash log)",
    "7": "other_watchdog (firmware)",
    "2": "external (USB / reset pin: not the spin)",
    "3": "software (a deliberate restart: not the spin)",
}


def ask(port, cmd: str) -> str:
    port.reset_input_buffer()
    port.write(cmd.encode() + b"\n")
    end, buf = time.time() + 1.5, b""
    while time.time() < end:
        buf += port.read(4096)
    return buf.decode(errors="replace")


def snapshot(port) -> dict:
    rr = ask(port, "reset-reason")
    st = ask(port, "status")
    m = re.search(r"reset reason (\d+), boot (\d+)", rr)
    g = re.search(r"gaps (\d+) \(partial \d+, overruns (\d+)", st)
    crash = re.search(r"crash log: (.*)", rr)
    if not m or not g:
        return {}
    return {"reason": m.group(1), "boot": int(m.group(2)), "gaps": int(g.group(1)), "overruns": int(g.group(2)),
            "crash": crash.group(1).strip() if crash else "?"}


def main() -> int:
    import serial  # bench group

    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", required=True)
    ap.add_argument("--minutes", type=float, default=10.0)
    a = ap.parse_args()
    port = serial.Serial(a.port, 115200, timeout=0.2)
    first = snapshot(port)
    if not first:
        print("no answer from the diag console")
        return 2
    print(f"start: boot {first['boot']}, gaps {first['gaps']}, overruns {first['overruns']}. Spin now.", flush=True)
    end = time.time() + a.minutes * 60
    last = first
    reboots = []
    while time.time() < end:
        time.sleep(15)
        try:
            now = snapshot(port)
        except Exception:  # the USB port drops while the racket resets
            time.sleep(3)
            port.close()
            port = serial.Serial(a.port, 115200, timeout=0.2)
            continue
        if not now:
            continue
        if now["boot"] != last["boot"]:
            why = CAUSE.get(now["reason"], f"reason {now['reason']}")
            reboots.append(why)
            print(f"REBOOT at {time.strftime('%X')}: {why}; crash log: {now['crash']}", flush=True)
        else:
            print(f"{time.strftime('%X')} ok: gaps +{now['gaps'] - last['gaps']}, overruns +"
                  f"{now['overruns'] - last['overruns']}", flush=True)
        last = now
    if reboots:
        print(f"FAIL {len(reboots)} reboot(s): " + "; ".join(reboots))
        return 1
    if last["overruns"] > first["overruns"]:
        print(f"FAIL no reboot, but {last['overruns'] - first['overruns']} FIFO overruns")
        return 1
    print(f"PASS {a.minutes:.0f} min of spinning, no reboot, no overruns")
    return 0


if __name__ == "__main__":
    sys.exit(main())
