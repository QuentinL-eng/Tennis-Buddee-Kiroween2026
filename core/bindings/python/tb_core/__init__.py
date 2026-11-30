"""Python binding over core/ (requirement C-12). Every computation runs in the C library; this module only
converts arguments and results. Build the extension first with `make py-core`."""

from __future__ import annotations

from typing import NamedTuple, Sequence

from . import config
from ._native import ffi, lib

__all__ = ["CoreError", "Scales", "Sample", "Impact", "Window", "Events", "scales_from_codes", "sample_from_raw",
           "Frame", "Orient", "ImpactDetector", "History", "Pipeline", "ClockFit", "clock_fit", "core_version", "config"]

_ERRORS = {lib.RK_ERR_ARG: "ERR_ARG", lib.RK_ERR_RANGE_CODE: "ERR_RANGE_CODE",
           lib.RK_ERR_NOT_ROTATION: "ERR_NOT_ROTATION", lib.RK_ERR_DT: "ERR_DT",
           lib.RK_ERR_NOT_READY: "ERR_NOT_READY", lib.RK_ERR_TOO_OLD: "ERR_TOO_OLD", lib.RK_ERR_NO_DATA: "ERR_NO_DATA"}
DETECTORS = {lib.RK_DETECTOR_HIGHG_JUMP: "highg_jump", lib.RK_DETECTOR_MIC_CONFIRMED: "mic_confirmed"}


class CoreError(ValueError):
    def __init__(self, status: int):
        self.code = _ERRORS.get(status, f"status {status}")
        super().__init__(self.code)


def _check(status: int) -> int:
    if status < 0:
        raise CoreError(status)
    return status


class Scales(NamedTuple):
    accel_mps2_per_count: float
    gyro_rads_per_count: float
    highg_mps2_per_count: float


class Sample(NamedTuple):
    """SI: ax, ay, az (m/s2), gx, gy, gz (rad/s), hx, hy, hz (m/s2)."""
    ax: float
    ay: float
    az: float
    gx: float
    gy: float
    gz: float
    hx: float
    hy: float
    hz: float


class Impact(NamedTuple):
    sample_index: int
    detector: str
    jump_mps2: float


class Window(NamedTuple):
    first_index: int
    samples: list[Sample]
    missing: int
    saturation: int  # bits: 1 accel, 2 gyro, 4 high-g


def core_version() -> int:
    return lib.rk_core_version()


def crc32(data: bytes) -> int:
    """CRC-32 as the racket computes it (backlog records, config_crc)."""
    return lib.rk_crc32(data, len(data))


def _scales_c(s: Scales):
    c = ffi.new("rk_scales_t *")
    c.accel_mps2_per_count, c.gyro_rads_per_count, c.highg_mps2_per_count = s
    return c


def _sample_c(s: Sequence[float]):
    c = ffi.new("rk_sample_t *")
    c.ax, c.ay, c.az, c.gx, c.gy, c.gz, c.hx, c.hy, c.hz = s
    return c


def _sample_py(c) -> Sample:
    return Sample(c.ax, c.ay, c.az, c.gx, c.gy, c.gz, c.hx, c.hy, c.hz)


def scales_from_codes(fs_xl: int, fs_g: int, fs_hg: int) -> Scales:
    out = ffi.new("rk_scales_t *")
    _check(lib.rk_scales_from_codes(fs_xl, fs_g, fs_hg, out))
    return Scales(out.accel_mps2_per_count, out.gyro_rads_per_count, out.highg_mps2_per_count)


def sample_from_raw(raw: Sequence[int], scales: Scales) -> Sample:
    out = ffi.new("rk_sample_t *")
    lib.rk_sample_from_raw(ffi.new("int16_t[9]", list(raw)), _scales_c(scales), out)
    return _sample_py(out)


class Frame:
    """Sensor-to-racket rotation (row-major 3x3)."""

    def __init__(self, matrix: Sequence[float] = config.DEFAULT_SENSOR_TO_RACKET):
        self._c = ffi.new("rk_frame_t *")
        _check(lib.rk_frame_init(self._c, ffi.new("float[9]", list(matrix))))

    def apply(self, v: Sequence[float]) -> tuple[float, float, float]:
        out = ffi.new("float[3]")
        lib.rk_frame_apply(self._c, ffi.new("float[3]", list(v)), out)
        return out[0], out[1], out[2]

    def sample(self, s: Sequence[float]) -> Sample:
        out = ffi.new("rk_sample_t *")
        lib.rk_frame_sample(self._c, _sample_c(s), out)
        return _sample_py(out)


class Orient:
    def __init__(self) -> None:
        self._c = ffi.new("rk_orient_t *")
        lib.rk_orient_init(self._c)

    def update(self, accel: Sequence[float], gyro: Sequence[float], dt_s: float) -> bool:
        """Returns True when the filter (re)started from gravity."""
        st = _check(lib.rk_orient_update(self._c, ffi.new("float[3]", list(accel)), ffi.new("float[3]", list(gyro)),
                                         dt_s))
        return st == lib.RK_ORIENT_RESTARTED

    @property
    def q(self) -> tuple[float, float, float, float]:
        return self._c.q.w, self._c.q.x, self._c.q.y, self._c.q.z

    def up(self) -> tuple[float, float, float]:
        out = ffi.new("float[3]")
        lib.rk_orient_up(self._c, out)
        return out[0], out[1], out[2]


class ImpactDetector:
    def __init__(self) -> None:
        self._c = ffi.new("rk_impact_det_t *")
        self._ev = ffi.new("rk_impact_t *")
        lib.rk_impact_init(self._c)

    def _impact(self) -> Impact:
        return Impact(self._ev.sample_index, DETECTORS[self._ev.detector], self._ev.jump_mps2)

    def feed(self, index: int, sample: Sequence[float]) -> Impact | None:
        return self._impact() if lib.rk_impact_feed(self._c, index, _sample_c(sample), self._ev) else None

    def mic(self, index: int) -> Impact | None:
        return self._impact() if lib.rk_impact_mic(self._c, index, self._ev) else None


class History:
    WINDOW_SAMPLES = config.WINDOW_SAMPLES

    def __init__(self) -> None:
        self._c = ffi.new("rk_history_t *")
        self._w = ffi.new("rk_window_t *")
        lib.rk_history_init(self._c)

    def push(self, index: int, sample: Sequence[float]) -> None:
        lib.rk_history_push(self._c, index, _sample_c(sample))

    def extract(self, impact_index: int, scales: Scales) -> Window:
        _check(lib.rk_window_extract(self._c, impact_index, _scales_c(scales), self._w))
        w = self._w
        return Window(w.first_index, [_sample_py(w.s[k]) for k in range(self.WINDOW_SAMPLES)], w.missing,
                      w.saturation)

    def pack_last(self, scales: Scales) -> tuple[list[list[int]], int]:
        """Pack the most recently extracted window. Returns (448 x 9 counts, number clamped)."""
        out = ffi.new(f"int16_t[{self.WINDOW_SAMPLES}][9]")
        clamped = lib.rk_window_pack(self._w, _scales_c(scales), out)
        return [list(out[k]) for k in range(self.WINDOW_SAMPLES)], clamped


def _window_py(w) -> Window:
    return Window(w.first_index, [_sample_py(w.s[k]) for k in range(config.WINDOW_SAMPLES)], w.missing, w.saturation)


class Tap(NamedTuple):
    count: int            # 1 single, 2 double, 3 triple
    last_tap_index: int   # sample index where the gesture's last tap ended
    side: int = 0         # 0 unknown, 1 face (wide side), 2 edge (short side)


class Events(NamedTuple):
    impact: Impact | None
    window_ready: bool
    window_dropped: bool
    orient_restarted: bool
    tap: Tap | None = None


class Pipeline:
    """rk_pipeline: sensor sample -> history -> racket frame -> orientation -> impact -> window."""

    def __init__(self, scales: Scales, matrix: Sequence[float] = config.DEFAULT_SENSOR_TO_RACKET):
        self._c = ffi.new("rk_pipeline_t *")
        self._ev = ffi.new("rk_pipeline_events_t *")
        _check(lib.rk_pipeline_init(self._c, _scales_c(scales), ffi.new("float[9]", list(matrix))))

    def _events(self) -> Events:
        e = self._ev
        imp = Impact(e.impact_event.sample_index, DETECTORS[e.impact_event.detector], e.impact_event.jump_mps2) \
            if e.impact else None
        tap = Tap(e.tap_event.count, e.tap_event.last_tap_index, e.tap_event.side) if e.tap else None
        return Events(imp, bool(e.window_ready), bool(e.window_dropped), bool(e.orient_restarted), tap)

    def feed(self, index: int, sample: Sequence[float]) -> Events:
        _check(lib.rk_pipeline_feed(self._c, index, _sample_c(sample), self._ev))
        return self._events()

    def mic(self, index: int) -> Events:
        lib.rk_pipeline_mic(self._c, index, self._ev)
        return self._events()

    @property
    def q(self) -> tuple[float, float, float, float]:
        q = self._c.orient.q
        return q.w, q.x, q.y, q.z

    def window(self) -> Window:
        """The window of the last impact (valid after an event with window_ready)."""
        return _window_py(self._c.window)


CLOCK_STATUS = {lib.RK_CLOCK_OK: "ok", lib.RK_CLOCK_WEAK: "weak", lib.RK_CLOCK_FAILED: "failed"}


class ClockFit:
    """rk_clock_fit_t: racket uptime -> phone monotonic time (capture spec CAP-17). Built by `clock_fit`."""

    def __init__(self, c):
        self._c = c

    ref_uptime_ms = property(lambda self: int(self._c.ref_uptime_ms))
    ref_host_ns = property(lambda self: int(self._c.ref_host_ns))
    rate = property(lambda self: float(self._c.rate))
    drift_ppm = property(lambda self: float(self._c.drift_ppm))
    points_used = property(lambda self: int(self._c.points_used))
    residual_rms_s = property(lambda self: float(self._c.residual_rms_s))
    status = property(lambda self: CLOCK_STATUS[self._c.status])

    def host_ns(self, uptime_ms: int) -> int:
        """The phone time (ns) the fit gives racket uptime `uptime_ms` (the C function, not a copy of it)."""
        return int(lib.rk_clock_host_ns(self._c, uptime_ms))


def clock_fit(points: Sequence[tuple[int, int]], scratch_cap: int = 1024) -> ClockFit:
    """points: (racket uptime ms, phone monotonic ns) in arrival order. Raises CoreError (ERR_NOT_READY: too short,
    ERR_NO_DATA: too scattered, ERR_ARG) and returns no offset in those cases."""
    pts = ffi.new("rk_clock_point_t[]", len(points))
    for i, (u, h) in enumerate(points):
        pts[i].uptime_ms = u
        pts[i].host_ns = h
    scratch = ffi.new("rk_clock_point_t[]", scratch_cap)
    out = ffi.new("rk_clock_fit_t *")
    _check(lib.rk_clock_fit(pts, len(points), scratch, scratch_cap, out))
    return ClockFit(out)
