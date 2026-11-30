"""GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml
schema sha256 7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2
Regenerate with `make protocol`."""

from __future__ import annotations

import struct as _struct
from dataclasses import dataclass as _dataclass, field as _field
from enum import IntEnum as _IntEnum
from typing import ClassVar as _ClassVar

MAJOR = 2
MINOR = 1
SCHEMA_SHA256 = "7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2"
MTU_PAYLOAD = 182

class ProtoError(ValueError):
    """Raised on any encode/decode failure. `code` matches the C tb_err_t name without TB_."""

    def __init__(self, code: str, detail: str = ""):
        super().__init__(f"{code}: {detail}" if detail else code)
        self.code = code


ERROR_CODES = {'OK': 0, 'ERR_CAP': -1, 'ERR_SHORT': -2, 'ERR_LONG': -3, 'ERR_ID': -4, 'ERR_ENUM': -5, 'ERR_TAG': -6, 'ERR_BOOL': -7, 'ERR_COUNT': -8, 'ERR_RANGE': -9, 'ERR_VERSION': -10}


def _f32(x: float) -> float:
    return _struct.unpack("<f", _struct.pack("<f", x))[0]


def _si(raw: int, scale: float) -> float:
    return _f32(_f32(float(raw)) * _f32(scale))


def _q(value: float, scale: float, lo: int, hi: int) -> int:
    q = _f32(_f32(value) / _f32(scale))
    if q != q:
        raise ProtoError("ERR_RANGE", "NaN")
    q = _f32(q + 0.5) if q >= 0.0 else _f32(q - 0.5)
    if q <= lo - 1.0 or q >= hi + 1.0:
        raise ProtoError("ERR_RANGE", f"{value} at scale {scale}")
    return int(q)


class _W:
    def __init__(self) -> None:
        self.parts: list[bytes] = []

    def put(self, fmt: str, v) -> None:
        try:
            self.parts.append(_struct.pack("<" + fmt, v))
        except _struct.error as e:
            raise ProtoError("ERR_RANGE", str(e)) from None

    def done(self) -> bytes:
        return b"".join(self.parts)


class _R:
    def __init__(self, buf: bytes) -> None:
        self.buf = bytes(buf)
        self.n = 0

    def get(self, fmt: str):
        size = _struct.calcsize("<" + fmt)
        if len(self.buf) - self.n < size:
            raise ProtoError("ERR_SHORT")
        (v,) = _struct.unpack_from("<" + fmt, self.buf, self.n)
        self.n += size
        return v

    def boolean(self) -> bool:
        v = self.get("B")
        if v > 1:
            raise ProtoError("ERR_BOOL")
        return v == 1

    def end(self) -> None:
        if self.n != len(self.buf):
            raise ProtoError("ERR_LONG")


def _enum(cls, v):
    try:
        return cls(v)
    except ValueError:
        raise ProtoError("ERR_ENUM", f"{cls.__name__}={v!r}") from None


class StrokeType(_IntEnum):
    FOREHAND = 0
    BACKHAND = 1
    SERVE = 2
    VOLLEY = 3
    UNKNOWN = 255


class SpinType(_IntEnum):
    TOPSPIN = 0
    FLAT = 1
    SLICE = 2
    UNKNOWN = 255


class Detector(_IntEnum):
    HIGHG_JUMP = 0
    MIC_CONFIRMED = 1


class Mode(_IntEnum):
    PRODUCTION = 0
    RAW_DEBUG = 1


class TapGesture(_IntEnum):
    SINGLE = 1
    DOUBLE = 2
    TRIPLE = 3


class TapSide(_IntEnum):
    UNKNOWN = 0
    FACE = 1
    EDGE = 2


class Handedness(_IntEnum):
    RIGHT = 0
    LEFT = 1


class Provenance(_IntEnum):
    MEASURED = 0
    FITTED = 1
    ASSUMED = 2


class ResetReason(_IntEnum):
    UNKNOWN = 0
    POWER_ON = 1
    EXTERNAL = 2
    SOFTWARE = 3
    PANIC = 4
    INT_WATCHDOG = 5
    TASK_WATCHDOG = 6
    OTHER_WATCHDOG = 7
    DEEP_SLEEP = 8
    BROWNOUT = 9


class CommandResult(_IntEnum):
    OK = 0
    BAD_VERSION = 1
    OUT_OF_RANGE = 2
    BUSY = 3
    UNKNOWN_SHOT = 4
    INVALID_STATE = 5
    STORAGE_ERROR = 6


@_dataclass
class Sample9:
    ax: float = 0.0  # m/s2
    ay: float = 0.0  # m/s2
    az: float = 0.0  # m/s2
    gx: float = 0.0  # rad/s
    gy: float = 0.0  # rad/s
    gz: float = 0.0  # rad/s
    hx: float = 0.0  # m/s2
    hy: float = 0.0  # m/s2
    hz: float = 0.0  # m/s2


def _enc_Sample9(w: _W, v: Sample9, sc: dict) -> None:
    w.put('h', _q(v.ax, sc['accel_scale'], -32768, 32767))
    w.put('h', _q(v.ay, sc['accel_scale'], -32768, 32767))
    w.put('h', _q(v.az, sc['accel_scale'], -32768, 32767))
    w.put('h', _q(v.gx, sc['gyro_scale'], -32768, 32767))
    w.put('h', _q(v.gy, sc['gyro_scale'], -32768, 32767))
    w.put('h', _q(v.gz, sc['gyro_scale'], -32768, 32767))
    w.put('h', _q(v.hx, sc['highg_scale'], -32768, 32767))
    w.put('h', _q(v.hy, sc['highg_scale'], -32768, 32767))
    w.put('h', _q(v.hz, sc['highg_scale'], -32768, 32767))


def _dec_Sample9(r: _R, sc: dict) -> Sample9:
    d = {}
    d['ax'] = _si(r.get('h'), sc['accel_scale'])
    d['ay'] = _si(r.get('h'), sc['accel_scale'])
    d['az'] = _si(r.get('h'), sc['accel_scale'])
    d['gx'] = _si(r.get('h'), sc['gyro_scale'])
    d['gy'] = _si(r.get('h'), sc['gyro_scale'])
    d['gz'] = _si(r.get('h'), sc['gyro_scale'])
    d['hx'] = _si(r.get('h'), sc['highg_scale'])
    d['hy'] = _si(r.get('h'), sc['highg_scale'])
    d['hz'] = _si(r.get('h'), sc['highg_scale'])
    return Sample9(**d)


@_dataclass
class ShotSummaryTimeBootRelative:
    TAG: _ClassVar[int] = 0
    CASE: _ClassVar[str] = "boot_relative"
    uptime_ms: int = 0  # ms


@_dataclass
class ShotSummaryTimeWallClock:
    TAG: _ClassVar[int] = 1
    CASE: _ClassVar[str] = "wall_clock"
    unix_ms: int = 0  # ms


@_dataclass
class ShotSummaryAnalysisNotAvailable:
    TAG: _ClassVar[int] = 0
    CASE: _ClassVar[str] = "not_available"


@_dataclass
class ShotSummaryAnalysisAvailable:
    TAG: _ClassVar[int] = 1
    CASE: _ClassVar[str] = "available"
    stroke: StrokeType = StrokeType(0)
    spin_type: SpinType = SpinType(0)
    swing_speed: float = 0.0  # m/s
    ball_speed: float = 0.0  # m/s, estimate
    ball_spin: float = 0.0  # rad/s, estimate
    face_angle: float = 0.0  # rad
    swing_path: float = 0.0  # rad
    impact_along: float = 0.0  # m, estimate
    impact_across: float = 0.0  # m, estimate


@_dataclass
class ShotSummarySweetNotAvailable:
    TAG: _ClassVar[int] = 0
    CASE: _ClassVar[str] = "not_available"


@_dataclass
class ShotSummarySweetAvailable:
    TAG: _ClassVar[int] = 1
    CASE: _ClassVar[str] = "available"
    is_sweet: bool = False
    toward_frame: int = 0  # percent
    loudness: float = 0.0  # dBFS


@_dataclass
class ShotSummary:
    """Sent first for every hit; the window follows as WindowChunks. Resent until AckShot. (characteristic 'shots')."""
    ID: _ClassVar[int] = 0x01
    MAX_SIZE: _ClassVar[int] = 57
    shot_id: int = 0
    time: ShotSummaryTimeBootRelative | ShotSummaryTimeWallClock = _field(default_factory=ShotSummaryTimeBootRelative)
    detector: Detector = Detector(0)
    analysis: ShotSummaryAnalysisNotAvailable | ShotSummaryAnalysisAvailable = _field(default_factory=ShotSummaryAnalysisNotAvailable)
    accel_saturated: bool = False
    gyro_saturated: bool = False
    highg_saturated: bool = False
    mic_clipped: bool = False
    sweet: ShotSummarySweetNotAvailable | ShotSummarySweetAvailable = _field(default_factory=ShotSummarySweetNotAvailable)
    sample_rate: int = 0  # Hz
    window_samples: int = 0
    impact_index: int = 0
    window_chunks: int = 0
    window_gap: bool = False
    config_crc: int = 0
    compute_us: int = 0  # us

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('I', self.shot_id)
        if isinstance(self.time, ShotSummaryTimeBootRelative):
            w.put('B', 0)
            w.put('I', self.time.uptime_ms)
        elif isinstance(self.time, ShotSummaryTimeWallClock):
            w.put('B', 1)
            w.put('Q', self.time.unix_ms)
        else:
            raise ProtoError('ERR_TAG', type(self.time).__name__)
        w.put('B', int(_enum(Detector, self.detector)))
        if isinstance(self.analysis, ShotSummaryAnalysisNotAvailable):
            w.put('B', 0)
        elif isinstance(self.analysis, ShotSummaryAnalysisAvailable):
            w.put('B', 1)
            w.put('B', int(_enum(StrokeType, self.analysis.stroke)))
            w.put('B', int(_enum(SpinType, self.analysis.spin_type)))
            w.put('h', _q(self.analysis.swing_speed, 0.01, -32768, 32767))
            w.put('h', _q(self.analysis.ball_speed, 0.01, -32768, 32767))
            w.put('h', _q(self.analysis.ball_spin, 0.1, -32768, 32767))
            w.put('h', _q(self.analysis.face_angle, 0.0001, -32768, 32767))
            w.put('h', _q(self.analysis.swing_path, 0.0001, -32768, 32767))
            w.put('h', _q(self.analysis.impact_along, 0.0001, -32768, 32767))
            w.put('h', _q(self.analysis.impact_across, 0.0001, -32768, 32767))
        else:
            raise ProtoError('ERR_TAG', type(self.analysis).__name__)
        w.put('B', 1 if self.accel_saturated else 0)
        w.put('B', 1 if self.gyro_saturated else 0)
        w.put('B', 1 if self.highg_saturated else 0)
        w.put('B', 1 if self.mic_clipped else 0)
        if isinstance(self.sweet, ShotSummarySweetNotAvailable):
            w.put('B', 0)
        elif isinstance(self.sweet, ShotSummarySweetAvailable):
            w.put('B', 1)
            w.put('B', 1 if self.sweet.is_sweet else 0)
            w.put('B', self.sweet.toward_frame)
            w.put('h', _q(self.sweet.loudness, 0.01, -32768, 32767))
        else:
            raise ProtoError('ERR_TAG', type(self.sweet).__name__)
        w.put('H', self.sample_rate)
        w.put('H', self.window_samples)
        w.put('H', self.impact_index)
        w.put('B', self.window_chunks)
        w.put('B', 1 if self.window_gap else 0)
        w.put('I', self.config_crc)
        w.put('I', self.compute_us)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "ShotSummary":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['shot_id'] = r.get('I')
        tag = r.get('B')
        if tag == 0:
            d_boot_relative = {}
            d_boot_relative['uptime_ms'] = r.get('I')
            d['time'] = ShotSummaryTimeBootRelative(**d_boot_relative)
        elif tag == 1:
            d_wall_clock = {}
            d_wall_clock['unix_ms'] = r.get('Q')
            d['time'] = ShotSummaryTimeWallClock(**d_wall_clock)
        else:
            raise ProtoError('ERR_TAG', str(tag))
        d['detector'] = _enum(Detector, r.get('B'))
        tag = r.get('B')
        if tag == 0:
            d_not_available = {}
            d['analysis'] = ShotSummaryAnalysisNotAvailable(**d_not_available)
        elif tag == 1:
            d_available = {}
            d_available['stroke'] = _enum(StrokeType, r.get('B'))
            d_available['spin_type'] = _enum(SpinType, r.get('B'))
            d_available['swing_speed'] = _si(r.get('h'), 0.01)
            d_available['ball_speed'] = _si(r.get('h'), 0.01)
            d_available['ball_spin'] = _si(r.get('h'), 0.1)
            d_available['face_angle'] = _si(r.get('h'), 0.0001)
            d_available['swing_path'] = _si(r.get('h'), 0.0001)
            d_available['impact_along'] = _si(r.get('h'), 0.0001)
            d_available['impact_across'] = _si(r.get('h'), 0.0001)
            d['analysis'] = ShotSummaryAnalysisAvailable(**d_available)
        else:
            raise ProtoError('ERR_TAG', str(tag))
        d['accel_saturated'] = r.boolean()
        d['gyro_saturated'] = r.boolean()
        d['highg_saturated'] = r.boolean()
        d['mic_clipped'] = r.boolean()
        tag = r.get('B')
        if tag == 0:
            d_not_available = {}
            d['sweet'] = ShotSummarySweetNotAvailable(**d_not_available)
        elif tag == 1:
            d_available = {}
            d_available['is_sweet'] = r.boolean()
            d_available['toward_frame'] = r.get('B')
            d_available['loudness'] = _si(r.get('h'), 0.01)
            d['sweet'] = ShotSummarySweetAvailable(**d_available)
        else:
            raise ProtoError('ERR_TAG', str(tag))
        d['sample_rate'] = r.get('H')
        d['window_samples'] = r.get('H')
        d['impact_index'] = r.get('H')
        d['window_chunks'] = r.get('B')
        d['window_gap'] = r.boolean()
        d['config_crc'] = r.get('I')
        d['compute_us'] = r.get('I')
        r.end()
        return cls(**d)


@_dataclass
class WindowChunk:
    """Part of a shot's 448-sample window. Every chunk states its own scales. (characteristic 'shots')."""
    ID: _ClassVar[int] = 0x02
    MAX_SIZE: _ClassVar[int] = 165
    shot_id: int = 0
    index: int = 0
    first_sample: int = 0
    accel_scale: float = 0.0  # m/s2/count
    gyro_scale: float = 0.0  # rad/s/count
    highg_scale: float = 0.0  # m/s2/count
    samples: list[Sample9] = _field(default_factory=list)

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('I', self.shot_id)
        w.put('B', self.index)
        w.put('H', self.first_sample)
        w.put('f', _f32(self.accel_scale))
        w.put('f', _f32(self.gyro_scale))
        w.put('f', _f32(self.highg_scale))
        if len(self.samples) > 8:
            raise ProtoError('ERR_COUNT', 'samples')
        w.put('B', len(self.samples))
        for x in self.samples:
            _enc_Sample9(w, x, {'accel_scale': self.accel_scale, 'gyro_scale': self.gyro_scale, 'highg_scale': self.highg_scale})
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "WindowChunk":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['shot_id'] = r.get('I')
        d['index'] = r.get('B')
        d['first_sample'] = r.get('H')
        d['accel_scale'] = r.get('f')
        d['gyro_scale'] = r.get('f')
        d['highg_scale'] = r.get('f')
        n = r.get('B')
        if n > 8:
            raise ProtoError('ERR_COUNT', 'samples')
        d['samples'] = [_dec_Sample9(r, {'accel_scale': d['accel_scale'], 'gyro_scale': d['gyro_scale'], 'highg_scale': d['highg_scale']}) for _ in range(n)]
        r.end()
        return cls(**d)


@_dataclass
class RawBlock:
    """Debug mode only (raw_debug). Up to 8 consecutive samples starting at the running sample index first_sample, in raw counts with their scales. Blocks are not in time order: after each shot the racket sends the samples nearest the impact first, alternating before and after, then outward until the next shot (middle out). Best effort, never acknowledged or resent. gaps_total counts the samples the racket wanted to send but did not, since boot. (characteristic 'shots')."""
    ID: _ClassVar[int] = 0x03
    MAX_SIZE: _ClassVar[int] = 170
    seq: int = 0
    first_sample: int = 0
    gaps_total: int = 0
    accel_scale: float = 0.0  # m/s2/count
    gyro_scale: float = 0.0  # rad/s/count
    highg_scale: float = 0.0  # m/s2/count
    samples: list[Sample9] = _field(default_factory=list)

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('I', self.seq)
        w.put('I', self.first_sample)
        w.put('I', self.gaps_total)
        w.put('f', _f32(self.accel_scale))
        w.put('f', _f32(self.gyro_scale))
        w.put('f', _f32(self.highg_scale))
        if len(self.samples) > 8:
            raise ProtoError('ERR_COUNT', 'samples')
        w.put('B', len(self.samples))
        for x in self.samples:
            _enc_Sample9(w, x, {'accel_scale': self.accel_scale, 'gyro_scale': self.gyro_scale, 'highg_scale': self.highg_scale})
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "RawBlock":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('I')
        d['first_sample'] = r.get('I')
        d['gaps_total'] = r.get('I')
        d['accel_scale'] = r.get('f')
        d['gyro_scale'] = r.get('f')
        d['highg_scale'] = r.get('f')
        n = r.get('B')
        if n > 8:
            raise ProtoError('ERR_COUNT', 'samples')
        d['samples'] = [_dec_Sample9(r, {'accel_scale': d['accel_scale'], 'gyro_scale': d['gyro_scale'], 'highg_scale': d['highg_scale']}) for _ in range(n)]
        r.end()
        return cls(**d)


@_dataclass
class TapEvent:
    """TapEvent (characteristic 'shots')."""
    ID: _ClassVar[int] = 0x04
    MAX_SIZE: _ClassVar[int] = 11
    tap_id: int = 0
    gesture: TapGesture = TapGesture(1)
    side: TapSide = TapSide(0)
    uptime_ms: int = 0  # ms

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('I', self.tap_id)
        w.put('B', int(_enum(TapGesture, self.gesture)))
        w.put('B', int(_enum(TapSide, self.side)))
        w.put('I', self.uptime_ms)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "TapEvent":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['tap_id'] = r.get('I')
        d['gesture'] = _enum(TapGesture, r.get('B'))
        d['side'] = _enum(TapSide, r.get('B'))
        d['uptime_ms'] = r.get('I')
        r.end()
        return cls(**d)


@_dataclass
class Pose:
    """Racket orientation (racket frame relative to a gravity-aligned world frame). (characteristic 'pose')."""
    ID: _ClassVar[int] = 0x10
    MAX_SIZE: _ClassVar[int] = 15
    seq: int = 0
    uptime_ms: int = 0  # ms
    q: list[float] = _field(default_factory=list)  # ratio

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('H', self.seq)
        w.put('I', self.uptime_ms)
        if len(self.q) != 4:
            raise ProtoError('ERR_COUNT', 'q')
        for x in self.q:
            w.put('h', _q(x, 3.051850947599719e-05, -32768, 32767))
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "Pose":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('H')
        d['uptime_ms'] = r.get('I')
        n = 4
        d['q'] = [_si(r.get('h'), 3.051850947599719e-05) for _ in range(n)]
        r.end()
        return cls(**d)


@_dataclass
class StatusBatteryNotFitted:
    TAG: _ClassVar[int] = 0
    CASE: _ClassVar[str] = "not_fitted"


@_dataclass
class StatusBatteryFitted:
    TAG: _ClassVar[int] = 1
    CASE: _ClassVar[str] = "fitted"
    voltage: float = 0.0  # V


@_dataclass
class Status:
    """Status (characteristic 'status')."""
    ID: _ClassVar[int] = 0x20
    MAX_SIZE: _ClassVar[int] = 66
    fw_major: int = 0
    fw_minor: int = 0
    fw_patch: int = 0
    protocol_major: int = 0
    protocol_minor: int = 0
    core_version: int = 0
    mode: Mode = Mode(0)
    reset_reason: ResetReason = ResetReason(0)
    uptime_ms: int = 0  # ms
    time_set: bool = False
    battery: StatusBatteryNotFitted | StatusBatteryFitted = _field(default_factory=StatusBatteryNotFitted)
    imu_ok: bool = False
    imu_reinit_count: int = 0
    mic_ok: bool = False
    accel_full_scale: float = 0.0  # m/s2
    gyro_full_scale: float = 0.0  # rad/s
    highg_full_scale: float = 0.0  # m/s2
    sample_gap_count: int = 0
    fifo_overrun_count: int = 0
    worst_fifo_latency_us: int = 0  # us
    backlog_ram: int = 0
    backlog_flash: int = 0
    backlog_dropped: int = 0
    backlog_crc_errors: int = 0
    last_compute_us: int = 0  # us
    ble_queue_depth: int = 0
    ble_queue_max: int = 0
    config_crc: int = 0
    crash_log_available: bool = False

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.fw_major)
        w.put('B', self.fw_minor)
        w.put('B', self.fw_patch)
        w.put('B', self.protocol_major)
        w.put('B', self.protocol_minor)
        w.put('I', self.core_version)
        w.put('B', int(_enum(Mode, self.mode)))
        w.put('B', int(_enum(ResetReason, self.reset_reason)))
        w.put('I', self.uptime_ms)
        w.put('B', 1 if self.time_set else 0)
        if isinstance(self.battery, StatusBatteryNotFitted):
            w.put('B', 0)
        elif isinstance(self.battery, StatusBatteryFitted):
            w.put('B', 1)
            w.put('H', _q(self.battery.voltage, 0.001, 0, 65535))
        else:
            raise ProtoError('ERR_TAG', type(self.battery).__name__)
        w.put('B', 1 if self.imu_ok else 0)
        w.put('H', self.imu_reinit_count)
        w.put('B', 1 if self.mic_ok else 0)
        w.put('f', _f32(self.accel_full_scale))
        w.put('f', _f32(self.gyro_full_scale))
        w.put('f', _f32(self.highg_full_scale))
        w.put('I', self.sample_gap_count)
        w.put('I', self.fifo_overrun_count)
        w.put('H', self.worst_fifo_latency_us)
        w.put('B', self.backlog_ram)
        w.put('H', self.backlog_flash)
        w.put('I', self.backlog_dropped)
        w.put('H', self.backlog_crc_errors)
        w.put('I', self.last_compute_us)
        w.put('B', self.ble_queue_depth)
        w.put('B', self.ble_queue_max)
        w.put('I', self.config_crc)
        w.put('B', 1 if self.crash_log_available else 0)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "Status":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['fw_major'] = r.get('B')
        d['fw_minor'] = r.get('B')
        d['fw_patch'] = r.get('B')
        d['protocol_major'] = r.get('B')
        d['protocol_minor'] = r.get('B')
        d['core_version'] = r.get('I')
        d['mode'] = _enum(Mode, r.get('B'))
        d['reset_reason'] = _enum(ResetReason, r.get('B'))
        d['uptime_ms'] = r.get('I')
        d['time_set'] = r.boolean()
        tag = r.get('B')
        if tag == 0:
            d_not_fitted = {}
            d['battery'] = StatusBatteryNotFitted(**d_not_fitted)
        elif tag == 1:
            d_fitted = {}
            d_fitted['voltage'] = _si(r.get('H'), 0.001)
            d['battery'] = StatusBatteryFitted(**d_fitted)
        else:
            raise ProtoError('ERR_TAG', str(tag))
        d['imu_ok'] = r.boolean()
        d['imu_reinit_count'] = r.get('H')
        d['mic_ok'] = r.boolean()
        d['accel_full_scale'] = r.get('f')
        d['gyro_full_scale'] = r.get('f')
        d['highg_full_scale'] = r.get('f')
        d['sample_gap_count'] = r.get('I')
        d['fifo_overrun_count'] = r.get('I')
        d['worst_fifo_latency_us'] = r.get('H')
        d['backlog_ram'] = r.get('B')
        d['backlog_flash'] = r.get('H')
        d['backlog_dropped'] = r.get('I')
        d['backlog_crc_errors'] = r.get('H')
        d['last_compute_us'] = r.get('I')
        d['ble_queue_depth'] = r.get('B')
        d['ble_queue_max'] = r.get('B')
        d['config_crc'] = r.get('I')
        d['crash_log_available'] = r.boolean()
        r.end()
        return cls(**d)


@_dataclass
class CommandResponse:
    """CommandResponse (characteristic 'status')."""
    ID: _ClassVar[int] = 0x21
    MAX_SIZE: _ClassVar[int] = 4
    seq: int = 0
    command_id: int = 0
    result: CommandResult = CommandResult(0)

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        w.put('B', self.command_id)
        w.put('B', int(_enum(CommandResult, self.result)))
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "CommandResponse":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        d['command_id'] = r.get('B')
        d['result'] = _enum(CommandResult, r.get('B'))
        r.end()
        return cls(**d)


@_dataclass
class CrashLogEntryEmpty:
    TAG: _ClassVar[int] = 0
    CASE: _ClassVar[str] = "empty"


@_dataclass
class CrashLogEntryRecord:
    TAG: _ClassVar[int] = 1
    CASE: _ClassVar[str] = "record"
    reason: ResetReason = ResetReason(0)
    task_name: list[int] = _field(default_factory=list)
    pc: int = 0
    uptime_ms: int = 0  # ms
    boot_count: int = 0


@_dataclass
class CrashLog:
    """CrashLog (characteristic 'status')."""
    ID: _ClassVar[int] = 0x22
    MAX_SIZE: _ClassVar[int] = 31
    entry: CrashLogEntryEmpty | CrashLogEntryRecord = _field(default_factory=CrashLogEntryEmpty)

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        if isinstance(self.entry, CrashLogEntryEmpty):
            w.put('B', 0)
        elif isinstance(self.entry, CrashLogEntryRecord):
            w.put('B', 1)
            w.put('B', int(_enum(ResetReason, self.entry.reason)))
            if len(self.entry.task_name) != 16:
                raise ProtoError('ERR_COUNT', 'task_name')
            for x in self.entry.task_name:
                w.put('B', x)
            w.put('I', self.entry.pc)
            w.put('I', self.entry.uptime_ms)
            w.put('I', self.entry.boot_count)
        else:
            raise ProtoError('ERR_TAG', type(self.entry).__name__)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "CrashLog":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        tag = r.get('B')
        if tag == 0:
            d_empty = {}
            d['entry'] = CrashLogEntryEmpty(**d_empty)
        elif tag == 1:
            d_record = {}
            d_record['reason'] = _enum(ResetReason, r.get('B'))
            n = 16
            d_record['task_name'] = [r.get('B') for _ in range(n)]
            d_record['pc'] = r.get('I')
            d_record['uptime_ms'] = r.get('I')
            d_record['boot_count'] = r.get('I')
            d['entry'] = CrashLogEntryRecord(**d_record)
        else:
            raise ProtoError('ERR_TAG', str(tag))
        r.end()
        return cls(**d)


@_dataclass
class SetTime:
    """SetTime (characteristic 'control')."""
    ID: _ClassVar[int] = 0x40
    MAX_SIZE: _ClassVar[int] = 10
    seq: int = 0
    unix_ms: int = 0  # ms

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        w.put('Q', self.unix_ms)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "SetTime":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        d['unix_ms'] = r.get('Q')
        r.end()
        return cls(**d)


@_dataclass
class SetShotConfig:
    """Calibration + racket profile + handedness. Persisted in NVS by the racket. (characteristic 'control')."""
    ID: _ClassVar[int] = 0x41
    MAX_SIZE: _ClassVar[int] = 42
    seq: int = 0
    config_version: int = 0
    sensor_to_racket: list[float] = _field(default_factory=list)  # ratio
    handedness: Handedness = Handedness(0)
    racket_length: float = 0.0  # m
    sweet_spot_distance: float = 0.0  # m
    swing_radius: float = 0.0  # m
    swing_radius_provenance: Provenance = Provenance(0)
    gyro_bias: list[float] = _field(default_factory=list)  # rad/s
    accel_bias: list[float] = _field(default_factory=list)  # m/s2

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        w.put('H', self.config_version)
        if len(self.sensor_to_racket) != 9:
            raise ProtoError('ERR_COUNT', 'sensor_to_racket')
        for x in self.sensor_to_racket:
            w.put('h', _q(x, 3.051850947599719e-05, -32768, 32767))
        w.put('B', int(_enum(Handedness, self.handedness)))
        w.put('H', _q(self.racket_length, 0.0001, 0, 65535))
        w.put('H', _q(self.sweet_spot_distance, 0.0001, 0, 65535))
        w.put('H', _q(self.swing_radius, 0.0001, 0, 65535))
        w.put('B', int(_enum(Provenance, self.swing_radius_provenance)))
        if len(self.gyro_bias) != 3:
            raise ProtoError('ERR_COUNT', 'gyro_bias')
        for x in self.gyro_bias:
            w.put('h', _q(x, 0.0001, -32768, 32767))
        if len(self.accel_bias) != 3:
            raise ProtoError('ERR_COUNT', 'accel_bias')
        for x in self.accel_bias:
            w.put('h', _q(x, 0.001, -32768, 32767))
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "SetShotConfig":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        d['config_version'] = r.get('H')
        n = 9
        d['sensor_to_racket'] = [_si(r.get('h'), 3.051850947599719e-05) for _ in range(n)]
        d['handedness'] = _enum(Handedness, r.get('B'))
        d['racket_length'] = _si(r.get('H'), 0.0001)
        d['sweet_spot_distance'] = _si(r.get('H'), 0.0001)
        d['swing_radius'] = _si(r.get('H'), 0.0001)
        d['swing_radius_provenance'] = _enum(Provenance, r.get('B'))
        n = 3
        d['gyro_bias'] = [_si(r.get('h'), 0.0001) for _ in range(n)]
        n = 3
        d['accel_bias'] = [_si(r.get('h'), 0.001) for _ in range(n)]
        r.end()
        return cls(**d)


@_dataclass
class SetMode:
    """SetMode (characteristic 'control')."""
    ID: _ClassVar[int] = 0x42
    MAX_SIZE: _ClassVar[int] = 3
    seq: int = 0
    mode: Mode = Mode(0)

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        w.put('B', int(_enum(Mode, self.mode)))
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "SetMode":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        d['mode'] = _enum(Mode, r.get('B'))
        r.end()
        return cls(**d)


@_dataclass
class AckShot:
    """AckShot (characteristic 'control')."""
    ID: _ClassVar[int] = 0x43
    MAX_SIZE: _ClassVar[int] = 6
    seq: int = 0
    shot_id: int = 0

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        w.put('I', self.shot_id)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "AckShot":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        d['shot_id'] = r.get('I')
        r.end()
        return cls(**d)


@_dataclass
class RequestChunks:
    """RequestChunks (characteristic 'control')."""
    ID: _ClassVar[int] = 0x44
    MAX_SIZE: _ClassVar[int] = 63
    seq: int = 0
    shot_id: int = 0
    chunks: list[int] = _field(default_factory=list)

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        w.put('I', self.shot_id)
        if len(self.chunks) > 56:
            raise ProtoError('ERR_COUNT', 'chunks')
        w.put('B', len(self.chunks))
        for x in self.chunks:
            w.put('B', x)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "RequestChunks":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        d['shot_id'] = r.get('I')
        n = r.get('B')
        if n > 56:
            raise ProtoError('ERR_COUNT', 'chunks')
        d['chunks'] = [r.get('B') for _ in range(n)]
        r.end()
        return cls(**d)


@_dataclass
class ReadCrashLog:
    """ReadCrashLog (characteristic 'control')."""
    ID: _ClassVar[int] = 0x45
    MAX_SIZE: _ClassVar[int] = 2
    seq: int = 0

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "ReadCrashLog":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        r.end()
        return cls(**d)


@_dataclass
class Reboot:
    """Reboot (characteristic 'control')."""
    ID: _ClassVar[int] = 0x46
    MAX_SIZE: _ClassVar[int] = 2
    seq: int = 0

    def encode(self) -> bytes:
        w = _W()
        w.put('B', self.ID)
        w.put('B', self.seq)
        return w.done()

    @classmethod
    def decode(cls, buf: bytes) -> "Reboot":
        r = _R(buf)
        if r.get('B') != cls.ID:
            raise ProtoError('ERR_ID')
        d = {}
        d['seq'] = r.get('B')
        r.end()
        return cls(**d)


def check_compatible(peer: Status) -> None:
    """P-8: raise ProtoError(ERR_VERSION) unless the peer reports our protocol major."""
    if peer.protocol_major != MAJOR:
        raise ProtoError('ERR_VERSION', f"peer {peer.protocol_major}.{peer.protocol_minor}, we speak {MAJOR}.{MINOR}")


# GATT layout (racket = peripheral): name -> (uuid, properties)
GATT_SERVICE_UUID = 'a7503876-9822-4da8-b39f-9abfe1fa3502'
GATT_CHARACTERISTICS = {'shots': ('a50ea15c-351b-43ad-a3ae-45ff01ac1699', ('notify',)), 'control': ('7d811be2-8a37-45a0-8ca0-d0434a32da72', ('write',)), 'status': ('885db0be-c723-48e2-a5ca-26f631423129', ('read', 'notify')), 'pose': ('a58cc18d-bd56-4f8d-b2e4-1ad3bfd0fda0', ('notify',))}
MESSAGE_CHARACTERISTIC = {ShotSummary.ID: 'shots', WindowChunk.ID: 'shots', RawBlock.ID: 'shots', TapEvent.ID: 'shots', Pose.ID: 'pose', Status.ID: 'status', CommandResponse.ID: 'status', CrashLog.ID: 'status', SetTime.ID: 'control', SetShotConfig.ID: 'control', SetMode.ID: 'control', AckShot.ID: 'control', RequestChunks.ID: 'control', ReadCrashLog.ID: 'control', Reboot.ID: 'control'}


MESSAGES = {ShotSummary.ID: ShotSummary, WindowChunk.ID: WindowChunk, RawBlock.ID: RawBlock, TapEvent.ID: TapEvent, Pose.ID: Pose, Status.ID: Status, CommandResponse.ID: CommandResponse, CrashLog.ID: CrashLog, SetTime.ID: SetTime, SetShotConfig.ID: SetShotConfig, SetMode.ID: SetMode, AckShot.ID: AckShot, RequestChunks.ID: RequestChunks, ReadCrashLog.ID: ReadCrashLog, Reboot.ID: Reboot}


def decode_any(buf: bytes):
    """Decode any message by its id byte."""
    if not buf:
        raise ProtoError('ERR_SHORT')
    cls = MESSAGES.get(buf[0])
    if cls is None:
        raise ProtoError('ERR_ID', str(buf[0]))
    return cls.decode(buf)
