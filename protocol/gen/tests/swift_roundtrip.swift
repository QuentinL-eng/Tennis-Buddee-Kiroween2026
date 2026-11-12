// Round-trip test for Swift generated from the test schema in test_validate.py.
// Same values and golden bytes as c_roundtrip.c and test_gen_py.py.

func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { print("FAIL line \(line): \(what)"); exit(1) }
}

func expectError(_ code: String, _ body: () throws -> Void, line: Int = #line) {
    do { try body(); check(false, "expected \(code)", line: line) } catch let e as ProtoError {
        check(e.code == code, "got \(e.code), want \(code)", line: line)
    } catch { check(false, "wrong error type", line: line) }
}

let golden: [UInt8] = [0x01, 0xEF, 0xBE, 0xAD, 0xDE, 0x01, 0x44, 0x0C, 0x01, 0x01]
let shot = Shot(shotId: 0xDEADBEEF, stroke: .backhand, speed: 31.4, sweet: .present(ShotSweetPresent(isSweet: true)))
check(try! shot.encode() == golden, "golden bytes")
check(try! Shot().encode() == [1, 0, 0, 0, 0, 0, 0, 0, 0], "absent variant")

let d = try! Shot.decode(golden)
check(d.speed == Float(3140) * Float(0.01), "bit-equal float32 decode")
check(d.sweet == .present(ShotSweetPresent(isSweet: true)), "variant decode")
check(try! Shot.decode(d.encode()) == d, "fixed point")

expectError("ERR_SHORT") { _ = try Shot.decode([1, 0, 0]) }
expectError("ERR_LONG") { _ = try Shot.decode(golden + [0]) }
expectError("ERR_ID") { _ = try Shot.decode([2] + golden.dropFirst()) }
expectError("ERR_ENUM") { var b = golden; b[5] = 9; _ = try Shot.decode(b) }
expectError("ERR_TAG") { var b = golden; b[8] = 7; _ = try Shot.decode(b) }
expectError("ERR_BOOL") { var b = golden; b[9] = 2; _ = try Shot.decode(b) }
expectError("ERR_RANGE") { _ = try Shot(speed: 1000).encode() }
expectError("ERR_RANGE") { _ = try Shot(speed: .nan).encode() }
expectError("ERR_COUNT") { _ = try Chunk(scale: 1, samples: Array(repeating: Vec3(), count: 10)).encode() }

// Chunk: struct fields scaled by a field of the enclosing message.
let scale = Float(16) * Float(9.80665) / Float(32767)
var bytes: [UInt8] = [2]
withUnsafeBytes(of: scale.bitPattern.littleEndian) { bytes += $0 }
bytes += [2, 0x00, 0x08, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x7F]
let c = try! Chunk.decode(bytes)
check(c.scale == scale && c.samples.count == 2, "chunk header")
check(c.samples[0].x == Float(2048) * scale && c.samples[0].y == Float(-32768) * scale, "struct scale")
check(c.samples[1].z == Float(32767) * scale, "max count")
check(try! c.encode() == bytes, "chunk re-encodes to same bytes")
print("swift roundtrip ok")
