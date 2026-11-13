"""The racket's USB console (`help`, `status`, `reset-reason`, ...). Works anywhere the serial port is visible,
including the agent sandbox; Bluetooth is not needed."""

from __future__ import annotations

import glob
import threading
import time

PORT_GLOB = "/dev/cu.usbmodem*"
BAUD = 115200
REPLY_S = 1.2  # the console answers within ~100 ms; status prints several lines


class ConsoleError(Exception):
    """Reason the console could not be read, worded for the agent (which part is missing, and what to do)."""


def find_port(pattern: str = PORT_GLOB) -> str:
    ports = sorted(glob.glob(pattern))
    if not ports:
        raise ConsoleError(f"no racket on USB: nothing matches {pattern}. Plug the racket in.")
    return ports[0]


class Console:
    """One command at a time (a lock), opened per call so a user's own serial monitor can take the port between
    calls."""

    def __init__(self, port: str | None = None, serial_factory=None):
        self._port = port
        self._lock = threading.Lock()
        self._serial_factory = serial_factory

    def _open(self, port: str):
        if self._serial_factory is not None:
            return self._serial_factory(port)
        import serial  # pyserial

        try:
            return serial.Serial(port, BAUD, timeout=0.2)
        except serial.SerialException as e:
            raise ConsoleError(f"serial port {port} unavailable ({e}). Close any serial monitor using it.") from e

    def command(self, cmd: str) -> str:
        port = self._port or find_port()
        with self._lock:
            s = self._open(port)
            try:
                time.sleep(0.3)
                s.read(65536)  # drop boot or log output that arrived before the command
                s.write((cmd + "\r\n").encode())
                end, out = time.monotonic() + REPLY_S, b""
                while time.monotonic() < end:
                    out += s.read(4096)
            finally:
                s.close()
        text = out.decode(errors="replace").strip()
        if not text:
            raise ConsoleError(f"the racket on {port} did not answer `{cmd}` (is the console firmware flashed?)")
        return text
