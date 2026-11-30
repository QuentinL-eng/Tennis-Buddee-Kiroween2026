// GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml
// schema sha256 7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2
// Regenerate with `make protocol`.

export const MAJOR = 2;
export const MINOR = 1;
export const SCHEMA_SHA256 = "7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2";
export const MTU_PAYLOAD = 182;

export class ProtoError extends Error {
  /** Matches the C tb_err_t name without TB_ (for example "ERR_SHORT"). */
  readonly code: string;
  constructor(code: string, detail = "") {
    super(detail ? `${code}: ${detail}` : code);
    this.code = code;
  }
}

const f32 = Math.fround;

function si(raw: number, scale: number): number {
  return f32(f32(raw) * f32(scale));
}

function quant(value: number, scale: number, lo: number, hi: number): number {
  let q = f32(f32(value) / f32(scale));
  if (Number.isNaN(q)) throw new ProtoError("ERR_RANGE", "NaN");
  q = q >= 0 ? f32(q + 0.5) : f32(q - 0.5);
  if (q <= lo - 1 || q >= hi + 1) throw new ProtoError("ERR_RANGE", `${value} at scale ${scale}`);
  return Math.trunc(q);
}

class W {
  private bytes: number[] = [];
  private dv = new DataView(new ArrayBuffer(8));
  put(kind: string, size: number, v: number): void {
    switch (kind) {
      case "Uint8": this.dv.setUint8(0, v); break;
      case "Uint16": this.dv.setUint16(0, v, true); break;
      case "Uint32": this.dv.setUint32(0, v, true); break;
      case "Int8": this.dv.setInt8(0, v); break;
      case "Int16": this.dv.setInt16(0, v, true); break;
      case "Int32": this.dv.setInt32(0, v, true); break;
      case "Float32": this.dv.setFloat32(0, v, true); break;
    }
    for (let i = 0; i < size; i++) this.bytes.push(this.dv.getUint8(i));
  }
  int(kind: string, size: number, lo: number, hi: number, v: number): void {
    if (!Number.isInteger(v) || v < lo || v > hi) throw new ProtoError("ERR_RANGE", `${v}`);
    this.put(kind, size, v);
  }
  u64(v: bigint): void {
    if (v < 0n || v > 0xffffffffffffffffn) throw new ProtoError("ERR_RANGE", `${v}`);
    this.dv.setBigUint64(0, v, true);
    for (let i = 0; i < 8; i++) this.bytes.push(this.dv.getUint8(i));
  }
  bool(v: boolean): void { this.bytes.push(v ? 1 : 0); }
  done(): Uint8Array { return Uint8Array.from(this.bytes); }
}

class R {
  private readonly buf: Uint8Array;
  private readonly dv: DataView;
  n = 0;
  constructor(buf: Uint8Array) {
    this.buf = buf;
    this.dv = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  }
  private need(k: number): void {
    if (this.buf.length - this.n < k) throw new ProtoError("ERR_SHORT");
  }
  get(kind: string, size: number): number {
    this.need(size);
    const at = this.n;
    this.n += size;
    switch (kind) {
      case "Uint8": return this.dv.getUint8(at);
      case "Uint16": return this.dv.getUint16(at, true);
      case "Uint32": return this.dv.getUint32(at, true);
      case "Int8": return this.dv.getInt8(at);
      case "Int16": return this.dv.getInt16(at, true);
      case "Int32": return this.dv.getInt32(at, true);
      default: return this.dv.getFloat32(at, true);
    }
  }
  u64(): bigint { this.need(8); const v = this.dv.getBigUint64(this.n, true); this.n += 8; return v; }
  bool(): boolean {
    const v = this.get("Uint8", 1);
    if (v > 1) throw new ProtoError("ERR_BOOL");
    return v === 1;
  }
  end(): void { if (this.n !== this.buf.length) throw new ProtoError("ERR_LONG"); }
}

export const StrokeType = { forehand: 0, backhand: 1, serve: 2, volley: 3, unknown: 255 } as const;
export type StrokeType = (typeof StrokeType)[keyof typeof StrokeType];
const StrokeTypeValues: ReadonlySet<number> = new Set(Object.values(StrokeType));
function asStrokeType(v: number): StrokeType {
  if (!StrokeTypeValues.has(v)) throw new ProtoError("ERR_ENUM", `StrokeType=${v}`);
  return v as StrokeType;
}

export const SpinType = { topspin: 0, flat: 1, slice: 2, unknown: 255 } as const;
export type SpinType = (typeof SpinType)[keyof typeof SpinType];
const SpinTypeValues: ReadonlySet<number> = new Set(Object.values(SpinType));
function asSpinType(v: number): SpinType {
  if (!SpinTypeValues.has(v)) throw new ProtoError("ERR_ENUM", `SpinType=${v}`);
  return v as SpinType;
}

export const Detector = { highgJump: 0, micConfirmed: 1 } as const;
export type Detector = (typeof Detector)[keyof typeof Detector];
const DetectorValues: ReadonlySet<number> = new Set(Object.values(Detector));
function asDetector(v: number): Detector {
  if (!DetectorValues.has(v)) throw new ProtoError("ERR_ENUM", `Detector=${v}`);
  return v as Detector;
}

export const Mode = { production: 0, rawDebug: 1 } as const;
export type Mode = (typeof Mode)[keyof typeof Mode];
const ModeValues: ReadonlySet<number> = new Set(Object.values(Mode));
function asMode(v: number): Mode {
  if (!ModeValues.has(v)) throw new ProtoError("ERR_ENUM", `Mode=${v}`);
  return v as Mode;
}

export const TapGesture = { single: 1, double: 2, triple: 3 } as const;
export type TapGesture = (typeof TapGesture)[keyof typeof TapGesture];
const TapGestureValues: ReadonlySet<number> = new Set(Object.values(TapGesture));
function asTapGesture(v: number): TapGesture {
  if (!TapGestureValues.has(v)) throw new ProtoError("ERR_ENUM", `TapGesture=${v}`);
  return v as TapGesture;
}

export const TapSide = { unknown: 0, face: 1, edge: 2 } as const;
export type TapSide = (typeof TapSide)[keyof typeof TapSide];
const TapSideValues: ReadonlySet<number> = new Set(Object.values(TapSide));
function asTapSide(v: number): TapSide {
  if (!TapSideValues.has(v)) throw new ProtoError("ERR_ENUM", `TapSide=${v}`);
  return v as TapSide;
}

export const Handedness = { right: 0, left: 1 } as const;
export type Handedness = (typeof Handedness)[keyof typeof Handedness];
const HandednessValues: ReadonlySet<number> = new Set(Object.values(Handedness));
function asHandedness(v: number): Handedness {
  if (!HandednessValues.has(v)) throw new ProtoError("ERR_ENUM", `Handedness=${v}`);
  return v as Handedness;
}

export const Provenance = { measured: 0, fitted: 1, assumed: 2 } as const;
export type Provenance = (typeof Provenance)[keyof typeof Provenance];
const ProvenanceValues: ReadonlySet<number> = new Set(Object.values(Provenance));
function asProvenance(v: number): Provenance {
  if (!ProvenanceValues.has(v)) throw new ProtoError("ERR_ENUM", `Provenance=${v}`);
  return v as Provenance;
}

export const ResetReason = { unknown: 0, powerOn: 1, external: 2, software: 3, panic: 4, intWatchdog: 5, taskWatchdog: 6, otherWatchdog: 7, deepSleep: 8, brownout: 9 } as const;
export type ResetReason = (typeof ResetReason)[keyof typeof ResetReason];
const ResetReasonValues: ReadonlySet<number> = new Set(Object.values(ResetReason));
function asResetReason(v: number): ResetReason {
  if (!ResetReasonValues.has(v)) throw new ProtoError("ERR_ENUM", `ResetReason=${v}`);
  return v as ResetReason;
}

export const CommandResult = { ok: 0, badVersion: 1, outOfRange: 2, busy: 3, unknownShot: 4, invalidState: 5, storageError: 6 } as const;
export type CommandResult = (typeof CommandResult)[keyof typeof CommandResult];
const CommandResultValues: ReadonlySet<number> = new Set(Object.values(CommandResult));
function asCommandResult(v: number): CommandResult {
  if (!CommandResultValues.has(v)) throw new ProtoError("ERR_ENUM", `CommandResult=${v}`);
  return v as CommandResult;
}

export interface Sample9 {
  ax: number;  // m/s2
  ay: number;  // m/s2
  az: number;  // m/s2
  gx: number;  // rad/s
  gy: number;  // rad/s
  gz: number;  // rad/s
  hx: number;  // m/s2
  hy: number;  // m/s2
  hz: number;  // m/s2
}

function encSample9(w: W, v: Sample9, sc: { accel_scale: number; gyro_scale: number; highg_scale: number }): void {
  w.int("Int16", 2, -32768, 32767, quant(v.ax, sc.accel_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.ay, sc.accel_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.az, sc.accel_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.gx, sc.gyro_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.gy, sc.gyro_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.gz, sc.gyro_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.hx, sc.highg_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.hy, sc.highg_scale, -32768, 32767));
  w.int("Int16", 2, -32768, 32767, quant(v.hz, sc.highg_scale, -32768, 32767));
}

function decSample9(r: R, sc: { accel_scale: number; gyro_scale: number; highg_scale: number }): Sample9 {
  const v1_ax = si(r.get("Int16", 2), sc.accel_scale);
  const v2_ay = si(r.get("Int16", 2), sc.accel_scale);
  const v3_az = si(r.get("Int16", 2), sc.accel_scale);
  const v4_gx = si(r.get("Int16", 2), sc.gyro_scale);
  const v5_gy = si(r.get("Int16", 2), sc.gyro_scale);
  const v6_gz = si(r.get("Int16", 2), sc.gyro_scale);
  const v7_hx = si(r.get("Int16", 2), sc.highg_scale);
  const v8_hy = si(r.get("Int16", 2), sc.highg_scale);
  const v9_hz = si(r.get("Int16", 2), sc.highg_scale);
  return { ax: v1_ax, ay: v2_ay, az: v3_az, gx: v4_gx, gy: v5_gy, gz: v6_gz, hx: v7_hx, hy: v8_hy, hz: v9_hz };
}

export interface ShotSummaryTimeBootRelative {
  uptimeMs: number;  // ms
}

export interface ShotSummaryTimeWallClock {
  unixMs: bigint;  // ms
}

export type ShotSummaryTime = ({ kind: "bootRelative" } & ShotSummaryTimeBootRelative) | ({ kind: "wallClock" } & ShotSummaryTimeWallClock);

export interface ShotSummaryAnalysisNotAvailable {
}

export interface ShotSummaryAnalysisAvailable {
  stroke: StrokeType;
  spinType: SpinType;
  swingSpeed: number;  // m/s
  ballSpeed: number;  // m/s, estimate
  ballSpin: number;  // rad/s, estimate
  faceAngle: number;  // rad
  swingPath: number;  // rad
  impactAlong: number;  // m, estimate
  impactAcross: number;  // m, estimate
}

export type ShotSummaryAnalysis = ({ kind: "notAvailable" } & ShotSummaryAnalysisNotAvailable) | ({ kind: "available" } & ShotSummaryAnalysisAvailable);

export interface ShotSummarySweetNotAvailable {
}

export interface ShotSummarySweetAvailable {
  isSweet: boolean;
  towardFrame: number;  // percent
  loudness: number;  // dBFS
}

export type ShotSummarySweet = ({ kind: "notAvailable" } & ShotSummarySweetNotAvailable) | ({ kind: "available" } & ShotSummarySweetAvailable);

export interface ShotSummary {
  shotId: number;
  time: ShotSummaryTime;
  detector: Detector;
  analysis: ShotSummaryAnalysis;
  accelSaturated: boolean;
  gyroSaturated: boolean;
  highgSaturated: boolean;
  micClipped: boolean;
  sweet: ShotSummarySweet;
  sampleRate: number;  // Hz
  windowSamples: number;
  impactIndex: number;
  windowChunks: number;
  windowGap: boolean;
  configCrc: number;
  computeUs: number;  // us
}

/** Sent first for every hit; the window follows as WindowChunks. Resent until AckShot. (characteristic "shots"). */
export const ShotSummary = {
  id: 0x01,
  maxSize: 57,
  encode(m: ShotSummary): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x01);
    w.int("Uint32", 4, 0, 4294967295, m.shotId);
    switch (m.time.kind) {
      case "bootRelative": {
        w.put("Uint8", 1, 0);
        w.int("Uint32", 4, 0, 4294967295, m.time.uptimeMs);
        break;
      }
      case "wallClock": {
        w.put("Uint8", 1, 1);
        w.u64(m.time.unixMs);
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    if (!DetectorValues.has(m.detector)) throw new ProtoError("ERR_ENUM", `${m.detector}`); w.put("Uint8", 1, m.detector);
    switch (m.analysis.kind) {
      case "notAvailable": {
        w.put("Uint8", 1, 0);
        break;
      }
      case "available": {
        w.put("Uint8", 1, 1);
        if (!StrokeTypeValues.has(m.analysis.stroke)) throw new ProtoError("ERR_ENUM", `${m.analysis.stroke}`); w.put("Uint8", 1, m.analysis.stroke);
        if (!SpinTypeValues.has(m.analysis.spinType)) throw new ProtoError("ERR_ENUM", `${m.analysis.spinType}`); w.put("Uint8", 1, m.analysis.spinType);
        w.int("Int16", 2, -32768, 32767, quant(m.analysis.swingSpeed, 0.01, -32768, 32767));
        w.int("Int16", 2, -32768, 32767, quant(m.analysis.ballSpeed, 0.01, -32768, 32767));
        w.int("Int16", 2, -32768, 32767, quant(m.analysis.ballSpin, 0.1, -32768, 32767));
        w.int("Int16", 2, -32768, 32767, quant(m.analysis.faceAngle, 0.0001, -32768, 32767));
        w.int("Int16", 2, -32768, 32767, quant(m.analysis.swingPath, 0.0001, -32768, 32767));
        w.int("Int16", 2, -32768, 32767, quant(m.analysis.impactAlong, 0.0001, -32768, 32767));
        w.int("Int16", 2, -32768, 32767, quant(m.analysis.impactAcross, 0.0001, -32768, 32767));
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    w.bool(m.accelSaturated);
    w.bool(m.gyroSaturated);
    w.bool(m.highgSaturated);
    w.bool(m.micClipped);
    switch (m.sweet.kind) {
      case "notAvailable": {
        w.put("Uint8", 1, 0);
        break;
      }
      case "available": {
        w.put("Uint8", 1, 1);
        w.bool(m.sweet.isSweet);
        w.int("Uint8", 1, 0, 255, m.sweet.towardFrame);
        w.int("Int16", 2, -32768, 32767, quant(m.sweet.loudness, 0.01, -32768, 32767));
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    w.int("Uint16", 2, 0, 65535, m.sampleRate);
    w.int("Uint16", 2, 0, 65535, m.windowSamples);
    w.int("Uint16", 2, 0, 65535, m.impactIndex);
    w.int("Uint8", 1, 0, 255, m.windowChunks);
    w.bool(m.windowGap);
    w.int("Uint32", 4, 0, 4294967295, m.configCrc);
    w.int("Uint32", 4, 0, 4294967295, m.computeUs);
    return w.done();
  },
  decode(buf: Uint8Array): ShotSummary {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x01) throw new ProtoError("ERR_ID");
    const v10_shotId = r.get("Uint32", 4);
    let v11_time: ShotSummaryTime;
    switch (r.get("Uint8", 1)) {
      case 0: {
        const v12_uptimeMs = r.get("Uint32", 4);
        v11_time = { kind: "bootRelative", uptimeMs: v12_uptimeMs };
        break;
      }
      case 1: {
        const v13_unixMs = r.u64();
        v11_time = { kind: "wallClock", unixMs: v13_unixMs };
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    const v14_detector = asDetector(r.get("Uint8", 1));
    let v15_analysis: ShotSummaryAnalysis;
    switch (r.get("Uint8", 1)) {
      case 0: {
        v15_analysis = { kind: "notAvailable" };
        break;
      }
      case 1: {
        const v16_stroke = asStrokeType(r.get("Uint8", 1));
        const v17_spinType = asSpinType(r.get("Uint8", 1));
        const v18_swingSpeed = si(r.get("Int16", 2), 0.01);
        const v19_ballSpeed = si(r.get("Int16", 2), 0.01);
        const v20_ballSpin = si(r.get("Int16", 2), 0.1);
        const v21_faceAngle = si(r.get("Int16", 2), 0.0001);
        const v22_swingPath = si(r.get("Int16", 2), 0.0001);
        const v23_impactAlong = si(r.get("Int16", 2), 0.0001);
        const v24_impactAcross = si(r.get("Int16", 2), 0.0001);
        v15_analysis = { kind: "available", stroke: v16_stroke, spinType: v17_spinType, swingSpeed: v18_swingSpeed, ballSpeed: v19_ballSpeed, ballSpin: v20_ballSpin, faceAngle: v21_faceAngle, swingPath: v22_swingPath, impactAlong: v23_impactAlong, impactAcross: v24_impactAcross };
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    const v25_accelSaturated = r.bool();
    const v26_gyroSaturated = r.bool();
    const v27_highgSaturated = r.bool();
    const v28_micClipped = r.bool();
    let v29_sweet: ShotSummarySweet;
    switch (r.get("Uint8", 1)) {
      case 0: {
        v29_sweet = { kind: "notAvailable" };
        break;
      }
      case 1: {
        const v30_isSweet = r.bool();
        const v31_towardFrame = r.get("Uint8", 1);
        const v32_loudness = si(r.get("Int16", 2), 0.01);
        v29_sweet = { kind: "available", isSweet: v30_isSweet, towardFrame: v31_towardFrame, loudness: v32_loudness };
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    const v33_sampleRate = r.get("Uint16", 2);
    const v34_windowSamples = r.get("Uint16", 2);
    const v35_impactIndex = r.get("Uint16", 2);
    const v36_windowChunks = r.get("Uint8", 1);
    const v37_windowGap = r.bool();
    const v38_configCrc = r.get("Uint32", 4);
    const v39_computeUs = r.get("Uint32", 4);
    r.end();
    return { shotId: v10_shotId, time: v11_time, detector: v14_detector, analysis: v15_analysis, accelSaturated: v25_accelSaturated, gyroSaturated: v26_gyroSaturated, highgSaturated: v27_highgSaturated, micClipped: v28_micClipped, sweet: v29_sweet, sampleRate: v33_sampleRate, windowSamples: v34_windowSamples, impactIndex: v35_impactIndex, windowChunks: v36_windowChunks, windowGap: v37_windowGap, configCrc: v38_configCrc, computeUs: v39_computeUs };
  },
} as const;

export interface WindowChunk {
  shotId: number;
  index: number;
  firstSample: number;
  accelScale: number;  // m/s2/count
  gyroScale: number;  // rad/s/count
  highgScale: number;  // m/s2/count
  samples: Sample9[];
}

/** Part of a shot's 448-sample window. Every chunk states its own scales. (characteristic "shots"). */
export const WindowChunk = {
  id: 0x02,
  maxSize: 165,
  encode(m: WindowChunk): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x02);
    w.int("Uint32", 4, 0, 4294967295, m.shotId);
    w.int("Uint8", 1, 0, 255, m.index);
    w.int("Uint16", 2, 0, 65535, m.firstSample);
    w.put("Float32", 4, m.accelScale);
    w.put("Float32", 4, m.gyroScale);
    w.put("Float32", 4, m.highgScale);
    if (m.samples.length > 8) throw new ProtoError("ERR_COUNT", "samples");
    w.put("Uint8", 1, m.samples.length);
    for (const x of m.samples) { encSample9(w, x, { accel_scale: m.accelScale, gyro_scale: m.gyroScale, highg_scale: m.highgScale }); }
    return w.done();
  },
  decode(buf: Uint8Array): WindowChunk {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x02) throw new ProtoError("ERR_ID");
    const v40_shotId = r.get("Uint32", 4);
    const v41_index = r.get("Uint8", 1);
    const v42_firstSample = r.get("Uint16", 2);
    const v43_accelScale = r.get("Float32", 4);
    const v44_gyroScale = r.get("Float32", 4);
    const v45_highgScale = r.get("Float32", 4);
    const v47_n = r.get("Uint8", 1);
    if (v47_n > 8) throw new ProtoError("ERR_COUNT", "samples");
    const v46_samples: Sample9[] = [];
    for (let i = 0; i < v47_n; i++) v46_samples.push(decSample9(r, { accel_scale: v43_accelScale, gyro_scale: v44_gyroScale, highg_scale: v45_highgScale }));
    r.end();
    return { shotId: v40_shotId, index: v41_index, firstSample: v42_firstSample, accelScale: v43_accelScale, gyroScale: v44_gyroScale, highgScale: v45_highgScale, samples: v46_samples };
  },
} as const;

export interface RawBlock {
  seq: number;
  firstSample: number;
  gapsTotal: number;
  accelScale: number;  // m/s2/count
  gyroScale: number;  // rad/s/count
  highgScale: number;  // m/s2/count
  samples: Sample9[];
}

/** Debug mode only (raw_debug). Up to 8 consecutive samples starting at the running sample index first_sample, in raw counts with their scales. Blocks are not in time order: after each shot the racket sends the samples nearest the impact first, alternating before and after, then outward until the next shot (middle out). Best effort, never acknowledged or resent. gaps_total counts the samples the racket wanted to send but did not, since boot. (characteristic "shots"). */
export const RawBlock = {
  id: 0x03,
  maxSize: 170,
  encode(m: RawBlock): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x03);
    w.int("Uint32", 4, 0, 4294967295, m.seq);
    w.int("Uint32", 4, 0, 4294967295, m.firstSample);
    w.int("Uint32", 4, 0, 4294967295, m.gapsTotal);
    w.put("Float32", 4, m.accelScale);
    w.put("Float32", 4, m.gyroScale);
    w.put("Float32", 4, m.highgScale);
    if (m.samples.length > 8) throw new ProtoError("ERR_COUNT", "samples");
    w.put("Uint8", 1, m.samples.length);
    for (const x of m.samples) { encSample9(w, x, { accel_scale: m.accelScale, gyro_scale: m.gyroScale, highg_scale: m.highgScale }); }
    return w.done();
  },
  decode(buf: Uint8Array): RawBlock {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x03) throw new ProtoError("ERR_ID");
    const v48_seq = r.get("Uint32", 4);
    const v49_firstSample = r.get("Uint32", 4);
    const v50_gapsTotal = r.get("Uint32", 4);
    const v51_accelScale = r.get("Float32", 4);
    const v52_gyroScale = r.get("Float32", 4);
    const v53_highgScale = r.get("Float32", 4);
    const v55_n = r.get("Uint8", 1);
    if (v55_n > 8) throw new ProtoError("ERR_COUNT", "samples");
    const v54_samples: Sample9[] = [];
    for (let i = 0; i < v55_n; i++) v54_samples.push(decSample9(r, { accel_scale: v51_accelScale, gyro_scale: v52_gyroScale, highg_scale: v53_highgScale }));
    r.end();
    return { seq: v48_seq, firstSample: v49_firstSample, gapsTotal: v50_gapsTotal, accelScale: v51_accelScale, gyroScale: v52_gyroScale, highgScale: v53_highgScale, samples: v54_samples };
  },
} as const;

export interface TapEvent {
  tapId: number;
  gesture: TapGesture;
  side: TapSide;
  uptimeMs: number;  // ms
}

/** TapEvent (characteristic "shots"). */
export const TapEvent = {
  id: 0x04,
  maxSize: 11,
  encode(m: TapEvent): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x04);
    w.int("Uint32", 4, 0, 4294967295, m.tapId);
    if (!TapGestureValues.has(m.gesture)) throw new ProtoError("ERR_ENUM", `${m.gesture}`); w.put("Uint8", 1, m.gesture);
    if (!TapSideValues.has(m.side)) throw new ProtoError("ERR_ENUM", `${m.side}`); w.put("Uint8", 1, m.side);
    w.int("Uint32", 4, 0, 4294967295, m.uptimeMs);
    return w.done();
  },
  decode(buf: Uint8Array): TapEvent {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x04) throw new ProtoError("ERR_ID");
    const v56_tapId = r.get("Uint32", 4);
    const v57_gesture = asTapGesture(r.get("Uint8", 1));
    const v58_side = asTapSide(r.get("Uint8", 1));
    const v59_uptimeMs = r.get("Uint32", 4);
    r.end();
    return { tapId: v56_tapId, gesture: v57_gesture, side: v58_side, uptimeMs: v59_uptimeMs };
  },
} as const;

export interface Pose {
  seq: number;
  uptimeMs: number;  // ms
  q: number[];  // ratio
}

/** Racket orientation (racket frame relative to a gravity-aligned world frame). (characteristic "pose"). */
export const Pose = {
  id: 0x10,
  maxSize: 15,
  encode(m: Pose): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x10);
    w.int("Uint16", 2, 0, 65535, m.seq);
    w.int("Uint32", 4, 0, 4294967295, m.uptimeMs);
    if (m.q.length !== 4) throw new ProtoError("ERR_COUNT", "q");
    for (const x of m.q) { w.int("Int16", 2, -32768, 32767, quant(x, 3.051850947599719e-05, -32768, 32767)); }
    return w.done();
  },
  decode(buf: Uint8Array): Pose {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x10) throw new ProtoError("ERR_ID");
    const v60_seq = r.get("Uint16", 2);
    const v61_uptimeMs = r.get("Uint32", 4);
    const v63_n = 4;
    const v62_q: number[] = [];
    for (let i = 0; i < v63_n; i++) v62_q.push(si(r.get("Int16", 2), 3.051850947599719e-05));
    r.end();
    return { seq: v60_seq, uptimeMs: v61_uptimeMs, q: v62_q };
  },
} as const;

export interface StatusBatteryNotFitted {
}

export interface StatusBatteryFitted {
  voltage: number;  // V
}

export type StatusBattery = ({ kind: "notFitted" } & StatusBatteryNotFitted) | ({ kind: "fitted" } & StatusBatteryFitted);

export interface Status {
  fwMajor: number;
  fwMinor: number;
  fwPatch: number;
  protocolMajor: number;
  protocolMinor: number;
  coreVersion: number;
  mode: Mode;
  resetReason: ResetReason;
  uptimeMs: number;  // ms
  timeSet: boolean;
  battery: StatusBattery;
  imuOk: boolean;
  imuReinitCount: number;
  micOk: boolean;
  accelFullScale: number;  // m/s2
  gyroFullScale: number;  // rad/s
  highgFullScale: number;  // m/s2
  sampleGapCount: number;
  fifoOverrunCount: number;
  worstFifoLatencyUs: number;  // us
  backlogRam: number;
  backlogFlash: number;
  backlogDropped: number;
  backlogCrcErrors: number;
  lastComputeUs: number;  // us
  bleQueueDepth: number;
  bleQueueMax: number;
  configCrc: number;
  crashLogAvailable: boolean;
}

/** Status (characteristic "status"). */
export const Status = {
  id: 0x20,
  maxSize: 66,
  encode(m: Status): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x20);
    w.int("Uint8", 1, 0, 255, m.fwMajor);
    w.int("Uint8", 1, 0, 255, m.fwMinor);
    w.int("Uint8", 1, 0, 255, m.fwPatch);
    w.int("Uint8", 1, 0, 255, m.protocolMajor);
    w.int("Uint8", 1, 0, 255, m.protocolMinor);
    w.int("Uint32", 4, 0, 4294967295, m.coreVersion);
    if (!ModeValues.has(m.mode)) throw new ProtoError("ERR_ENUM", `${m.mode}`); w.put("Uint8", 1, m.mode);
    if (!ResetReasonValues.has(m.resetReason)) throw new ProtoError("ERR_ENUM", `${m.resetReason}`); w.put("Uint8", 1, m.resetReason);
    w.int("Uint32", 4, 0, 4294967295, m.uptimeMs);
    w.bool(m.timeSet);
    switch (m.battery.kind) {
      case "notFitted": {
        w.put("Uint8", 1, 0);
        break;
      }
      case "fitted": {
        w.put("Uint8", 1, 1);
        w.int("Uint16", 2, 0, 65535, quant(m.battery.voltage, 0.001, 0, 65535));
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    w.bool(m.imuOk);
    w.int("Uint16", 2, 0, 65535, m.imuReinitCount);
    w.bool(m.micOk);
    w.put("Float32", 4, m.accelFullScale);
    w.put("Float32", 4, m.gyroFullScale);
    w.put("Float32", 4, m.highgFullScale);
    w.int("Uint32", 4, 0, 4294967295, m.sampleGapCount);
    w.int("Uint32", 4, 0, 4294967295, m.fifoOverrunCount);
    w.int("Uint16", 2, 0, 65535, m.worstFifoLatencyUs);
    w.int("Uint8", 1, 0, 255, m.backlogRam);
    w.int("Uint16", 2, 0, 65535, m.backlogFlash);
    w.int("Uint32", 4, 0, 4294967295, m.backlogDropped);
    w.int("Uint16", 2, 0, 65535, m.backlogCrcErrors);
    w.int("Uint32", 4, 0, 4294967295, m.lastComputeUs);
    w.int("Uint8", 1, 0, 255, m.bleQueueDepth);
    w.int("Uint8", 1, 0, 255, m.bleQueueMax);
    w.int("Uint32", 4, 0, 4294967295, m.configCrc);
    w.bool(m.crashLogAvailable);
    return w.done();
  },
  decode(buf: Uint8Array): Status {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x20) throw new ProtoError("ERR_ID");
    const v64_fwMajor = r.get("Uint8", 1);
    const v65_fwMinor = r.get("Uint8", 1);
    const v66_fwPatch = r.get("Uint8", 1);
    const v67_protocolMajor = r.get("Uint8", 1);
    const v68_protocolMinor = r.get("Uint8", 1);
    const v69_coreVersion = r.get("Uint32", 4);
    const v70_mode = asMode(r.get("Uint8", 1));
    const v71_resetReason = asResetReason(r.get("Uint8", 1));
    const v72_uptimeMs = r.get("Uint32", 4);
    const v73_timeSet = r.bool();
    let v74_battery: StatusBattery;
    switch (r.get("Uint8", 1)) {
      case 0: {
        v74_battery = { kind: "notFitted" };
        break;
      }
      case 1: {
        const v75_voltage = si(r.get("Uint16", 2), 0.001);
        v74_battery = { kind: "fitted", voltage: v75_voltage };
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    const v76_imuOk = r.bool();
    const v77_imuReinitCount = r.get("Uint16", 2);
    const v78_micOk = r.bool();
    const v79_accelFullScale = r.get("Float32", 4);
    const v80_gyroFullScale = r.get("Float32", 4);
    const v81_highgFullScale = r.get("Float32", 4);
    const v82_sampleGapCount = r.get("Uint32", 4);
    const v83_fifoOverrunCount = r.get("Uint32", 4);
    const v84_worstFifoLatencyUs = r.get("Uint16", 2);
    const v85_backlogRam = r.get("Uint8", 1);
    const v86_backlogFlash = r.get("Uint16", 2);
    const v87_backlogDropped = r.get("Uint32", 4);
    const v88_backlogCrcErrors = r.get("Uint16", 2);
    const v89_lastComputeUs = r.get("Uint32", 4);
    const v90_bleQueueDepth = r.get("Uint8", 1);
    const v91_bleQueueMax = r.get("Uint8", 1);
    const v92_configCrc = r.get("Uint32", 4);
    const v93_crashLogAvailable = r.bool();
    r.end();
    return { fwMajor: v64_fwMajor, fwMinor: v65_fwMinor, fwPatch: v66_fwPatch, protocolMajor: v67_protocolMajor, protocolMinor: v68_protocolMinor, coreVersion: v69_coreVersion, mode: v70_mode, resetReason: v71_resetReason, uptimeMs: v72_uptimeMs, timeSet: v73_timeSet, battery: v74_battery, imuOk: v76_imuOk, imuReinitCount: v77_imuReinitCount, micOk: v78_micOk, accelFullScale: v79_accelFullScale, gyroFullScale: v80_gyroFullScale, highgFullScale: v81_highgFullScale, sampleGapCount: v82_sampleGapCount, fifoOverrunCount: v83_fifoOverrunCount, worstFifoLatencyUs: v84_worstFifoLatencyUs, backlogRam: v85_backlogRam, backlogFlash: v86_backlogFlash, backlogDropped: v87_backlogDropped, backlogCrcErrors: v88_backlogCrcErrors, lastComputeUs: v89_lastComputeUs, bleQueueDepth: v90_bleQueueDepth, bleQueueMax: v91_bleQueueMax, configCrc: v92_configCrc, crashLogAvailable: v93_crashLogAvailable };
  },
} as const;

export interface CommandResponse {
  seq: number;
  commandId: number;
  result: CommandResult;
}

/** CommandResponse (characteristic "status"). */
export const CommandResponse = {
  id: 0x21,
  maxSize: 4,
  encode(m: CommandResponse): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x21);
    w.int("Uint8", 1, 0, 255, m.seq);
    w.int("Uint8", 1, 0, 255, m.commandId);
    if (!CommandResultValues.has(m.result)) throw new ProtoError("ERR_ENUM", `${m.result}`); w.put("Uint8", 1, m.result);
    return w.done();
  },
  decode(buf: Uint8Array): CommandResponse {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x21) throw new ProtoError("ERR_ID");
    const v94_seq = r.get("Uint8", 1);
    const v95_commandId = r.get("Uint8", 1);
    const v96_result = asCommandResult(r.get("Uint8", 1));
    r.end();
    return { seq: v94_seq, commandId: v95_commandId, result: v96_result };
  },
} as const;

export interface CrashLogEntryEmpty {
}

export interface CrashLogEntryRecord {
  reason: ResetReason;
  taskName: number[];
  pc: number;
  uptimeMs: number;  // ms
  bootCount: number;
}

export type CrashLogEntry = ({ kind: "empty" } & CrashLogEntryEmpty) | ({ kind: "record" } & CrashLogEntryRecord);

export interface CrashLog {
  entry: CrashLogEntry;
}

/** CrashLog (characteristic "status"). */
export const CrashLog = {
  id: 0x22,
  maxSize: 31,
  encode(m: CrashLog): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x22);
    switch (m.entry.kind) {
      case "empty": {
        w.put("Uint8", 1, 0);
        break;
      }
      case "record": {
        w.put("Uint8", 1, 1);
        if (!ResetReasonValues.has(m.entry.reason)) throw new ProtoError("ERR_ENUM", `${m.entry.reason}`); w.put("Uint8", 1, m.entry.reason);
        if (m.entry.taskName.length !== 16) throw new ProtoError("ERR_COUNT", "task_name");
        for (const x of m.entry.taskName) { w.int("Uint8", 1, 0, 255, x); }
        w.int("Uint32", 4, 0, 4294967295, m.entry.pc);
        w.int("Uint32", 4, 0, 4294967295, m.entry.uptimeMs);
        w.int("Uint32", 4, 0, 4294967295, m.entry.bootCount);
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    return w.done();
  },
  decode(buf: Uint8Array): CrashLog {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x22) throw new ProtoError("ERR_ID");
    let v97_entry: CrashLogEntry;
    switch (r.get("Uint8", 1)) {
      case 0: {
        v97_entry = { kind: "empty" };
        break;
      }
      case 1: {
        const v98_reason = asResetReason(r.get("Uint8", 1));
        const v100_n = 16;
        const v99_taskName: number[] = [];
        for (let i = 0; i < v100_n; i++) v99_taskName.push(r.get("Uint8", 1));
        const v101_pc = r.get("Uint32", 4);
        const v102_uptimeMs = r.get("Uint32", 4);
        const v103_bootCount = r.get("Uint32", 4);
        v97_entry = { kind: "record", reason: v98_reason, taskName: v99_taskName, pc: v101_pc, uptimeMs: v102_uptimeMs, bootCount: v103_bootCount };
        break;
      }
      default: throw new ProtoError("ERR_TAG");
    }
    r.end();
    return { entry: v97_entry };
  },
} as const;

export interface SetTime {
  seq: number;
  unixMs: bigint;  // ms
}

/** SetTime (characteristic "control"). */
export const SetTime = {
  id: 0x40,
  maxSize: 10,
  encode(m: SetTime): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x40);
    w.int("Uint8", 1, 0, 255, m.seq);
    w.u64(m.unixMs);
    return w.done();
  },
  decode(buf: Uint8Array): SetTime {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x40) throw new ProtoError("ERR_ID");
    const v104_seq = r.get("Uint8", 1);
    const v105_unixMs = r.u64();
    r.end();
    return { seq: v104_seq, unixMs: v105_unixMs };
  },
} as const;

export interface SetShotConfig {
  seq: number;
  configVersion: number;
  sensorToRacket: number[];  // ratio
  handedness: Handedness;
  racketLength: number;  // m
  sweetSpotDistance: number;  // m
  swingRadius: number;  // m
  swingRadiusProvenance: Provenance;
  gyroBias: number[];  // rad/s
  accelBias: number[];  // m/s2
}

/** Calibration + racket profile + handedness. Persisted in NVS by the racket. (characteristic "control"). */
export const SetShotConfig = {
  id: 0x41,
  maxSize: 42,
  encode(m: SetShotConfig): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x41);
    w.int("Uint8", 1, 0, 255, m.seq);
    w.int("Uint16", 2, 0, 65535, m.configVersion);
    if (m.sensorToRacket.length !== 9) throw new ProtoError("ERR_COUNT", "sensor_to_racket");
    for (const x of m.sensorToRacket) { w.int("Int16", 2, -32768, 32767, quant(x, 3.051850947599719e-05, -32768, 32767)); }
    if (!HandednessValues.has(m.handedness)) throw new ProtoError("ERR_ENUM", `${m.handedness}`); w.put("Uint8", 1, m.handedness);
    w.int("Uint16", 2, 0, 65535, quant(m.racketLength, 0.0001, 0, 65535));
    w.int("Uint16", 2, 0, 65535, quant(m.sweetSpotDistance, 0.0001, 0, 65535));
    w.int("Uint16", 2, 0, 65535, quant(m.swingRadius, 0.0001, 0, 65535));
    if (!ProvenanceValues.has(m.swingRadiusProvenance)) throw new ProtoError("ERR_ENUM", `${m.swingRadiusProvenance}`); w.put("Uint8", 1, m.swingRadiusProvenance);
    if (m.gyroBias.length !== 3) throw new ProtoError("ERR_COUNT", "gyro_bias");
    for (const x of m.gyroBias) { w.int("Int16", 2, -32768, 32767, quant(x, 0.0001, -32768, 32767)); }
    if (m.accelBias.length !== 3) throw new ProtoError("ERR_COUNT", "accel_bias");
    for (const x of m.accelBias) { w.int("Int16", 2, -32768, 32767, quant(x, 0.001, -32768, 32767)); }
    return w.done();
  },
  decode(buf: Uint8Array): SetShotConfig {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x41) throw new ProtoError("ERR_ID");
    const v106_seq = r.get("Uint8", 1);
    const v107_configVersion = r.get("Uint16", 2);
    const v109_n = 9;
    const v108_sensorToRacket: number[] = [];
    for (let i = 0; i < v109_n; i++) v108_sensorToRacket.push(si(r.get("Int16", 2), 3.051850947599719e-05));
    const v110_handedness = asHandedness(r.get("Uint8", 1));
    const v111_racketLength = si(r.get("Uint16", 2), 0.0001);
    const v112_sweetSpotDistance = si(r.get("Uint16", 2), 0.0001);
    const v113_swingRadius = si(r.get("Uint16", 2), 0.0001);
    const v114_swingRadiusProvenance = asProvenance(r.get("Uint8", 1));
    const v116_n = 3;
    const v115_gyroBias: number[] = [];
    for (let i = 0; i < v116_n; i++) v115_gyroBias.push(si(r.get("Int16", 2), 0.0001));
    const v118_n = 3;
    const v117_accelBias: number[] = [];
    for (let i = 0; i < v118_n; i++) v117_accelBias.push(si(r.get("Int16", 2), 0.001));
    r.end();
    return { seq: v106_seq, configVersion: v107_configVersion, sensorToRacket: v108_sensorToRacket, handedness: v110_handedness, racketLength: v111_racketLength, sweetSpotDistance: v112_sweetSpotDistance, swingRadius: v113_swingRadius, swingRadiusProvenance: v114_swingRadiusProvenance, gyroBias: v115_gyroBias, accelBias: v117_accelBias };
  },
} as const;

export interface SetMode {
  seq: number;
  mode: Mode;
}

/** SetMode (characteristic "control"). */
export const SetMode = {
  id: 0x42,
  maxSize: 3,
  encode(m: SetMode): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x42);
    w.int("Uint8", 1, 0, 255, m.seq);
    if (!ModeValues.has(m.mode)) throw new ProtoError("ERR_ENUM", `${m.mode}`); w.put("Uint8", 1, m.mode);
    return w.done();
  },
  decode(buf: Uint8Array): SetMode {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x42) throw new ProtoError("ERR_ID");
    const v119_seq = r.get("Uint8", 1);
    const v120_mode = asMode(r.get("Uint8", 1));
    r.end();
    return { seq: v119_seq, mode: v120_mode };
  },
} as const;

export interface AckShot {
  seq: number;
  shotId: number;
}

/** AckShot (characteristic "control"). */
export const AckShot = {
  id: 0x43,
  maxSize: 6,
  encode(m: AckShot): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x43);
    w.int("Uint8", 1, 0, 255, m.seq);
    w.int("Uint32", 4, 0, 4294967295, m.shotId);
    return w.done();
  },
  decode(buf: Uint8Array): AckShot {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x43) throw new ProtoError("ERR_ID");
    const v121_seq = r.get("Uint8", 1);
    const v122_shotId = r.get("Uint32", 4);
    r.end();
    return { seq: v121_seq, shotId: v122_shotId };
  },
} as const;

export interface RequestChunks {
  seq: number;
  shotId: number;
  chunks: number[];
}

/** RequestChunks (characteristic "control"). */
export const RequestChunks = {
  id: 0x44,
  maxSize: 63,
  encode(m: RequestChunks): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x44);
    w.int("Uint8", 1, 0, 255, m.seq);
    w.int("Uint32", 4, 0, 4294967295, m.shotId);
    if (m.chunks.length > 56) throw new ProtoError("ERR_COUNT", "chunks");
    w.put("Uint8", 1, m.chunks.length);
    for (const x of m.chunks) { w.int("Uint8", 1, 0, 255, x); }
    return w.done();
  },
  decode(buf: Uint8Array): RequestChunks {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x44) throw new ProtoError("ERR_ID");
    const v123_seq = r.get("Uint8", 1);
    const v124_shotId = r.get("Uint32", 4);
    const v126_n = r.get("Uint8", 1);
    if (v126_n > 56) throw new ProtoError("ERR_COUNT", "chunks");
    const v125_chunks: number[] = [];
    for (let i = 0; i < v126_n; i++) v125_chunks.push(r.get("Uint8", 1));
    r.end();
    return { seq: v123_seq, shotId: v124_shotId, chunks: v125_chunks };
  },
} as const;

export interface ReadCrashLog {
  seq: number;
}

/** ReadCrashLog (characteristic "control"). */
export const ReadCrashLog = {
  id: 0x45,
  maxSize: 2,
  encode(m: ReadCrashLog): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x45);
    w.int("Uint8", 1, 0, 255, m.seq);
    return w.done();
  },
  decode(buf: Uint8Array): ReadCrashLog {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x45) throw new ProtoError("ERR_ID");
    const v127_seq = r.get("Uint8", 1);
    r.end();
    return { seq: v127_seq };
  },
} as const;

export interface Reboot {
  seq: number;
}

/** Reboot (characteristic "control"). */
export const Reboot = {
  id: 0x46,
  maxSize: 2,
  encode(m: Reboot): Uint8Array {
    const w = new W();
    w.put("Uint8", 1, 0x46);
    w.int("Uint8", 1, 0, 255, m.seq);
    return w.done();
  },
  decode(buf: Uint8Array): Reboot {
    const r = new R(buf);
    if (r.get("Uint8", 1) !== 0x46) throw new ProtoError("ERR_ID");
    const v128_seq = r.get("Uint8", 1);
    r.end();
    return { seq: v128_seq };
  },
} as const;

/** P-8: throws ProtoError("ERR_VERSION") unless the peer reports our protocol major. */
export function checkCompatible(peer: Status): void {
  if (peer.protocolMajor !== MAJOR) throw new ProtoError("ERR_VERSION", `peer ${peer.protocolMajor}`);
}

/** GATT layout (racket = peripheral). */
export const GATT = { serviceUuid: "a7503876-9822-4da8-b39f-9abfe1fa3502", characteristics: { shots: { uuid: "a50ea15c-351b-43ad-a3ae-45ff01ac1699", properties: ["notify"] }, control: { uuid: "7d811be2-8a37-45a0-8ca0-d0434a32da72", properties: ["write"] }, status: { uuid: "885db0be-c723-48e2-a5ca-26f631423129", properties: ["read", "notify"] }, pose: { uuid: "a58cc18d-bd56-4f8d-b2e4-1ad3bfd0fda0", properties: ["notify"] } } } as const;
export const MESSAGE_CHARACTERISTIC: Readonly<Record<number, string>> = { [ShotSummary.id]: "shots", [WindowChunk.id]: "shots", [RawBlock.id]: "shots", [TapEvent.id]: "shots", [Pose.id]: "pose", [Status.id]: "status", [CommandResponse.id]: "status", [CrashLog.id]: "status", [SetTime.id]: "control", [SetShotConfig.id]: "control", [SetMode.id]: "control", [AckShot.id]: "control", [RequestChunks.id]: "control", [ReadCrashLog.id]: "control", [Reboot.id]: "control" };

export const MESSAGES = { [ShotSummary.id]: ShotSummary, [WindowChunk.id]: WindowChunk, [RawBlock.id]: RawBlock, [TapEvent.id]: TapEvent, [Pose.id]: Pose, [Status.id]: Status, [CommandResponse.id]: CommandResponse, [CrashLog.id]: CrashLog, [SetTime.id]: SetTime, [SetShotConfig.id]: SetShotConfig, [SetMode.id]: SetMode, [AckShot.id]: AckShot, [RequestChunks.id]: RequestChunks, [ReadCrashLog.id]: ReadCrashLog, [Reboot.id]: Reboot } as const;
