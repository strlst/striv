#!/usr/bin/env python3
"""striv: capture UART output from the board (stdlib only, no pyserial).

  scripts/uart_capture.py [-d /dev/ttyUSB1] [-b 115200] [-t 10] [--idle 2]
                          [-o out.txt] [--golden sim/golden/c/helloworld.txt]

Starts reading right away, so run it *before* programming or resetting the board.
Stops after --timeout seconds in total, or --idle seconds without data once
data has arrived (and, with --arm-file, once that file exists). With --clear-file, what arrived
before that file appeared is dropped, and <file>.ack is created to tell the
loader that it may start the program. '\r' is dropped so the result matches the simulation's
output.txt, which is split on '\n' only.
With --golden: exit 0 if the golden content appears in the capture, otherwise 1
(trailing whitespace stripped, '\r' ignored). A substring match because the
capture starts before programming, so a design that is still running may print
first. --exact compares the whole text.
"""
import argparse
import os
import select
import sys
import termios
import time

BAUDS = {9600: termios.B9600, 19200: termios.B19200, 38400: termios.B38400,
         57600: termios.B57600, 115200: termios.B115200}


def open_tty(dev, baud):
    fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    attr = termios.tcgetattr(fd)
    # raw 8N1, no flow control
    attr[0] = 0                                             # iflag
    attr[1] = 0                                             # oflag
    attr[2] = termios.CS8 | termios.CREAD | termios.CLOCAL  # cflag
    attr[3] = 0                                             # lflag
    attr[4] = attr[5] = BAUDS[baud]
    attr[6][termios.VMIN] = 0
    attr[6][termios.VTIME] = 0
    termios.tcsetattr(fd, termios.TCSANOW, attr)
    termios.tcflush(fd, termios.TCIOFLUSH)
    return fd


def capture(fd, timeout, idle, echo, arm_file=None, clear_file=None):
    data = bytearray()
    start = last = time.monotonic()
    armed = arm_file is None
    cleared = clear_file is None
    while True:
        now = time.monotonic()
        if not cleared and os.path.exists(clear_file):
            cleared = True
            data.clear()              # drop what an earlier program printed
            open(clear_file + ".ack", "w").close()   # the loader waits for this before it goes on
        if not armed and os.path.exists(arm_file):
            armed, last = True, now   # idle timeout counts from arming
        if now - start >= timeout or (armed and data and now - last >= idle):
            break
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            chunk = os.read(fd, 4096)
            if chunk:
                data += chunk
                last = time.monotonic()
                if echo:
                    sys.stdout.write(chunk.decode("latin-1"))
                    sys.stdout.flush()
    return bytes(data)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-d", "--device", default="/dev/ttyUSB1")
    ap.add_argument("-b", "--baud", type=int, default=115200, choices=sorted(BAUDS))
    ap.add_argument("-t", "--timeout", type=float, default=10.0)
    ap.add_argument("--idle", type=float, default=2.0)
    ap.add_argument("-o", "--output")
    ap.add_argument("--golden")
    ap.add_argument("--exact", action="store_true")
    ap.add_argument("-q", "--quiet", action="store_true")
    ap.add_argument("--ready-file", help="touch this file once the port is open")
    ap.add_argument("--arm-file", help="don't apply the idle timeout before this file exists "
                    "(e.g. created once programming is done)")
    ap.add_argument("--clear-file", help="drop everything received before this file exists "
                    "(e.g. created once the CPU is held in reset for loading)")
    a = ap.parse_args()

    fd = open_tty(a.device, a.baud)
    if a.ready_file:
        open(a.ready_file, "w").close()
    try:
        raw = capture(fd, a.timeout, a.idle, not a.quiet, a.arm_file, a.clear_file)
    finally:
        os.close(fd)
    text = raw.decode("latin-1").replace("\r", "")
    if a.output:
        with open(a.output, "w", encoding="latin-1") as f:
            f.write(text)
    print(f"\n[uart_capture] {len(raw)} bytes from {a.device}", file=sys.stderr)
    if a.golden:
        with open(a.golden, encoding="latin-1") as f:
            gold = f.read().replace("\r", "").rstrip()
        got = text.rstrip()
        ok = (got == gold) if a.exact else (gold in got)
        print(f"[uart_capture] golden {a.golden}: {'MATCH' if ok else 'MISMATCH'}", file=sys.stderr)
        return 0 if ok else 1
    return 0 if raw else 2


if __name__ == "__main__":
    sys.exit(main())
