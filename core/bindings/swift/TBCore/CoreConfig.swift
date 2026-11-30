// GENERATED, DO NOT EDIT. Source: core/include/rk/config.h (sha256 634289bdcb76b38df2679bb037b88745cba32689a64dd2a880bb163ab7a26c9d).
// Regenerate with `make core-config`.

public enum CoreConfig {
    /// m/s2, defined. standard gravity (CGPM 1901)
    public static let standardGravity: Float = 9.806650161743164
    /// rad/deg, defined. pi / 180
    public static let degToRad: Float = 0.01745329238474369
    /// Hz, measured. IMU output rate used on court; raw BLE got ~17% of it (ADR 0003)
    public static let sampleRateHz: Int = 1000
    /// code, datasheet. FS_XL = 11 selects +-16 g
    public static let accelFsCode: Int = 3
    /// code, datasheet. FS_G = 100 selects +-2000 dps; pinned (ADR 0004)
    public static let gyroFsCode: Int = 4
    /// code, datasheet. FS_XL_HG = 100 selects +-320 g
    public static let highgFsCode: Int = 4
    /// mg/LSB, datasheet. FS_XL 00..11 = +-2..16 g
    public static let accelSensMgByCode: [Float] = [0.061000000685453415, 0.12200000137090683, 0.24400000274181366, 0.4880000054836273]
    /// mg/LSB, datasheet. FS_XL_HG 000..100 = +-32..320 g
    public static let highgSensMgByCode: [Float] = [0.9760000109672546, 1.9520000219345093, 3.9040000438690186, 7.808000087738037, 10.416999816894531]
    /// mdps/LSB, datasheet. FS_G 001..100; 000 reserved; 101 (4000 dps per datasheet) refused until bench-verified, ADR 0004
    public static let gyroSensMdpsByCode: [Float] = [0.0, 8.75, 17.5, 35.0, 70.0]
    /// g, datasheet. nominal low-g range; saturates on hard hits, so impacts use high-g
    public static let accelRangeG: Int = 16
    /// g, datasheet. nominal high-g range
    public static let highgRangeG: Int = 320
    /// dps, measured. nominal range in use; codes 0x05-0x07 read back as +-2000 on the old firmware (ADR 0004)
    public static let gyroRangeDps: Int = 2000
    /// code, datasheet. HAODR_CFG = 01 with ODR code 1001 gives exactly 1000 Hz (high-performance mode gives 960)
    public static let imuHaodrSel: Int = 1
    /// code, datasheet. ODR_XL / ODR_G = 1001
    public static let imuOdrCode: Int = 9
    /// code, datasheet. ODR_XL_HG = 100 (960 Hz; HAODR applies to the high-g channel too)
    public static let imuHighgOdrCode: Int = 4
    /// samples, assumed. carried over from the old firmware (384 ms); not optimised
    public static let windowPreSamples: Int = 384
    /// samples, assumed. carried over from the old firmware (64 ms); not optimised
    public static let windowPostSamples: Int = 64
    /// samples, derived. 448
    public static let windowSamples: Int = 448
    /// m, measured. butt to tip
    public static let racketLengthM: Float = 0.6859999895095825
    /// m, measured. IMU to sweet spot along racket +x
    public static let sweetSpotDistanceM: Float = 0.47999998927116394
    /// m, assumed. swing effective radius; never fitted, the swing-radius calibration replaces it
    public static let swingRadiusM: Float = 1.149999976158142
    /// ratio, fitted. robot-arm fit, confirmed by gravity
    public static let defaultSensorToRacket: [Float] = [0.0, -1.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, -1.0]
    /// 1/s, assumed. gravity correction gain, ~0.5 s time constant; to be tuned on fixtures
    public static let orientKp: Float = 2.0
    /// m/s2, assumed. use accel only when its magnitude is within 0.1 g of 1 g
    public static let orientAccelGateMps2: Float = 0.9800000190734863
    /// s, assumed. a longer step is a gap: the filter restarts from gravity
    public static let orientMaxDtS: Float = 0.05000000074505806
    /// m/s2, assumed. 10 g high-g step between samples; old firmware's inline value, never fitted
    public static let impactJumpMps2: Float = 98.06649780273438
    /// rad/s, assumed. 290 dps swing gate; old firmware's inline value, never fitted
    public static let impactGyroGateRads: Float = 5.061454772949219
    /// samples, assumed. 100 ms: one ball contact plus string ring-down
    public static let impactRefractorySamples: Int = 100
    /// m/s2, assumed. smaller high-g step that confirms a mic trigger (blocks, soft volleys)
    public static let micConfirmJumpMps2: Float = 29.419950485229492
    /// samples, assumed. mic trigger and confirming jump within 20 ms of each other
    public static let micConfirmSamples: Int = 20
    /// rad/s, assumed. a mic hit needs some racket movement, so a tap on a still racket is not a hit (old firmware impact.cpp MIC_SWING_RADS)
    public static let micSwingGateRads: Float = 2.0
    /// samples, assumed. that movement within the 300 ms before the jump (old firmware impact.cpp MIC_SWING_LOOKBACK)
    public static let micSwingLookbackSamples: Int = 300
    /// deg, assumed. volley = racket turned less than this in the 350 ms before contact (old ShotAnalyzer.volleyMaxSwingDeg; fitted on the room session)
    public static let shotVolleyMaxSwingDeg: Float = 45.0
    /// samples, assumed. span of that turn, 350 ms at 1 kHz (old ShotAnalyzer.swingSpan); must fit the window's 384 pre-impact samples
    public static let shotSwingSpanSamples: Int = 350
    /// ratio, assumed. serve = racket long axis within this of vertical at contact (old serveMinTipUp)
    public static let shotServeMinTipUp: Float = 0.6000000238418579
    /// rad/s, assumed. and turning at least this fast (old analyze(): omega greater than 4)
    public static let shotServeMinOmegaRads: Float = 4.0
    /// ratio, assumed. with a taught forehand sign, a forehand-face hit that turns the backhand way past this is a serve (old serveMaxVertical)
    public static let shotServeMaxVertical: Float = -0.10000000149011612
    /// cm, assumed. across-face offset per unit roll ratio (old ImpactModel.lateralGain)
    public static let shotLateralGainCm: Float = 1.649999976158142
    /// cm, assumed. tip/throat offset per unit normalised frame ringing (old ImpactModel.longitudinalGain)
    public static let shotLongitudinalGainCm: Float = 10.0
    /// ratio, assumed. handle kick below this counts as centred, no tip/throat sign (old joltDeadband)
    public static let shotJoltDeadband: Float = 0.019999999552965164
    /// ratio, assumed. apparent coefficient of restitution at the sweet spot (old acorCenter)
    public static let shotAcorCenter: Float = 0.41999998688697815
    /// ratio, assumed. share of the brushing speed that becomes ball surface speed (old spinGain)
    public static let shotSpinGain: Float = 0.699999988079071
    /// m, assumed. tennis ball radius for the spin estimate (old analyze(): 0.0335)
    public static let shotBallRadiusM: Float = 0.03350000083446503
    /// rad/s, assumed. below this (600 rpm) the spin is called flat (old analyze(): spinRPM less than 600)
    public static let shotFlatSpinRads: Float = 62.83184814453125
    /// mg, measured. jolt of the low-g vector from its resting baseline that opens a tap. Racket 2026-11-22, light taps by hand: face 400-930 mg, edge 230-390 mg (the edge moves less), so the old 400 (TAP_TRIG_MG) missed light edge taps. A flat 300 counted the shake after each tap; RK_TAP_SHADOW_RATIO handles that
    public static let tapTriggerMg: Int = 200
    /// ratio, measured. within the gesture gap, the next jolt must exceed this share of the last one. Racket 2026-11-22: the shake after a tap reached 0.45 of it, the second tap of a light double 0.72-0.9
    public static let tapShadowRatio: Float = 0.550000011920929
    /// mg, assumed. an open jolt ends when the deviation falls under this (old firmware: a third of its 400 mg trigger, kept when the trigger dropped)
    public static let tapQuietMg: Int = 133
    /// samples, assumed. a tap's jolt may last this long, 25 ms at 1 kHz (old TAP_MAX_LEN)
    public static let tapMaxLenSamples: Int = 25
    /// ms, assumed. ignore a new tap this soon after one ended (old TAP_REFRACTORY_MS)
    public static let tapRefractoryMs: Int = 100
    /// shift, assumed. running resting baseline follows the vector with weight 1/128 (old cfg_base_shift)
    public static let tapBaselineShift: Int = 7
    /// ms, assumed. a tap this soon after the previous one joins its gesture (old TAP_GAP_MS)
    public static let tapGapMs: Int = 450
    /// mg, assumed. a jolt this big, near the 16 g rail, is a ball impact not a tap (old TAP_MAX_JOLT_MG)
    public static let tapMaxJoltMg: Int = 12000
    /// rad/s, assumed. rotation this fast on any axis, 150 dps, means a swing is under way (old TAP_MAX_GYRO_DPS)
    public static let tapMaxGyroRads: Float = 2.618000030517578
    /// ms, assumed. taps are ignored until it has been calm this long after a swing (old TAP_SWING_HOLD_MS)
    public static let tapSwingHoldMs: Int = 300
    /// ms, assumed. no taps this soon after a ball hit: a rally is still going (old TAP_RALLY_HOLD_MS)
    public static let tapRallyHoldMs: Int = 2500
    /// taps, defined. single, double, triple are the protocol gestures; more taps are refused, not truncated (old firmware allowed 5)
    public static let tapMaxGesture: Int = 3
    /// ratio, assumed. a tap's jolt is on the face (z) or edge (y) when that axis is this much bigger than the other; no labelled side taps yet
    public static let tapSideRatio: Float = 1.5
    /// samples, assumed. ring size: the 448-sample window plus 64 samples of pipeline latency
    public static let historySamples: Int = 512
    /// ratio, assumed. a channel counts as saturated at 98% of its real clip point
    public static let saturationFraction: Float = 0.9800000190734863
    /// bytes, datasheet. ESP32-C3 SPI flash erase unit
    public static let flashSectorBytes: Int = 4096
    /// bytes, datasheet. SPI flash program page
    public static let flashPageBytes: Int = 256
    /// bytes, derived. one record: 32 B header + summary + packed window
    public static let backlogSlotBytes: Int = 8192
    /// records, assumed. ~33 KB of RAM: covers a short link stall without touching flash
    public static let backlogRamSlots: Int = 4
    /// records, assumed. while connected, spill once more than this many wait; with no link every record spills. Up to this many in-delivery shots can be lost on a sudden power cut
    public static let backlogSpillAbove: Int = 2
    /// GPIO, datasheet. XIAO pin D4
    public static let pinI2cSda: Int = 6
    /// GPIO, datasheet. XIAO pin D5
    public static let pinI2cScl: Int = 7
    /// addr, datasheet. 0x6A: LSM6DSV320X with SDO tied to GND
    public static let imuI2cAddr: Int = 106
    /// Hz, assumed. I2C fast mode; FIFO words are 7 B, so 1 kHz x 3 words is ~170 kbit/s plus overhead
    public static let i2cHz: Int = 400000
    /// ms, assumed. FIFO drain period: 4 samples per read keeps the status-read overhead small; FIFO holds ~70 ms
    public static let samplingDrainMs: Int = 4
    /// words, assumed. most FIFO words read per drain (32 samples); the rest wait for the next drain
    public static let samplingMaxWords: Int = 96
    /// GPIO, measured. XIAO pin D1 (INMP441 SCK); from the old firmware's i2s_set_pin, not the D6 the build prompt says
    public static let pinMicSck: Int = 3
    /// GPIO, measured. XIAO pin D2 (INMP441 WS); from the old firmware's i2s_set_pin
    public static let pinMicWs: Int = 4
    /// GPIO, measured. XIAO pin D3 (INMP441 SD); from the old firmware's i2s_set_pin
    public static let pinMicSd: Int = 5
    /// Hz, assumed. audio sample rate; the sweet-spot model may need another
    public static let micRateHz: Int = 16000
    /// samples, assumed. one DMA frame, 5 ms: the trigger's time resolution
    public static let micFrameSamples: Int = 80
    /// counts, datasheet. 24-bit two's complement maximum
    public static let micFullScale: Int = 8388607
    /// counts, assumed. a sample this close to full scale counts as clipped
    public static let micClipCounts: Int = 8380000
    /// counts, assumed. boot check: the mic's own noise (-87 dBFS EIN, ~370 counts rms) keeps most samples above this
    public static let micNoiseMinCounts: Int = 16
    /// counts, assumed. boot check: a quiet room stays below -18 dBFS; byte-swapped data does not
    public static let micQuietMaxCounts: Int = 1048576
    /// counts, assumed. frame peak above -12 dBFS can be a hit; never fitted
    public static let micTriggerCounts: Int = 2097152
    /// ratio, assumed. and at least 8x the running noise floor (court noise, voices)
    public static let micTriggerFloorRatio: Int = 8
    /// ms, assumed. one trigger per hit, like RK_IMPACT_REFRACTORY_SAMPLES
    public static let micRefractoryMs: Int = 100
    /// flag, measured. the current board has no divider on A0 (old firmware: PIN_VBAT = -1)
    public static let batteryDividerFitted: Int = 0
    /// ohm, assumed. planned divider, battery side (not fitted yet)
    public static let batteryRTopOhm: Float = 220000.0
    /// ohm, assumed. planned divider, ground side (not fitted yet)
    public static let batteryRBottomOhm: Float = 220000.0
    /// ratio, derived. V_batt = ratio x V_A0
    public static let batteryDividerRatio: Float = 2.0
    /// ms, assumed. no AckShot this long after the last packet of a shot: send it again
    public static let linkResendMs: Int = 2000
    /// samples, measured. middle-out store depth (24 KB), a power of two. Racket 2026-11-17 with BLE and the mic: 2048 (48 KB) left 68 KB before BLE, BLE init failed (Malloc failed) and the mic failed; 1024 leaves 93 KB before BLE and 26 KB after it, both start
    public static let extStoreSamples: Int = 1024
    /// buffers, assumed. of the 12 NimBLE message buffers, these stay free for shots, acks, pose and status: the extension sends only while more than this many are free (CONFIG_BT_NIMBLE_MSYS_1_BLOCK_COUNT)
    public static let extReservedBuffers: Int = 6
    /// buffers, assumed. shot packets send only while more than this many NimBLE buffers are free, so the app's Status read and subscriptions always get an answer (bench 2026-11-22: a 91-shot backlog took them all, rc=6)
    public static let linkAttReservedBuffers: Int = 3
    /// packets, assumed. shot packets sent per 5 ms link step (400/s, a shot in ~65 ms); a whole-shot burst starved the app's ATT requests while a 91-shot backlog drained (bench 2026-11-22)
    public static let linkPacketsPerStep: Int = 2
    /// samples, assumed. the extension after a shot stops this long after the impact (10 s) if no new shot came
    public static let extTimeLimitSamples: Int = 10000
    /// frames/s, defined. capture video frame rate (CAP-2); the real rate is measured from frame timestamps and stored in the session manifest
    public static let videoFps: Int = 240
    /// s, assumed. racket-to-phone fit keeps the fastest packet of every bin this long (about 60 pose packets)
    public static let clockBinS: Float = 2.0
    /// s, assumed. shorter data cannot separate drift from offset
    public static let clockMinSpanS: Float = 60.0
    /// bins, assumed. fewer fastest packets than this: no fit
    public static let clockMinPoints: Int = 20
    /// sigma, assumed. a fastest packet further than this from the first fit is dropped and the line fitted again
    public static let clockOutlierSigma: Float = 3.0
    /// s, assumed. fit residual RMS at or below this: status ok
    public static let clockOkRmsS: Float = 0.0010000000474974513
    /// s, assumed. at or below this (about one video frame, 1/240 s): status weak; above: no fit
    public static let clockWeakRmsS: Float = 0.004000000189989805
    /// ratio, assumed. max error of R R^T vs identity and of det vs 1; protocol sends entries at 1/32767 (~1e-4)
    public static let rotationTolerance: Float = 0.0010000000474974513
}
