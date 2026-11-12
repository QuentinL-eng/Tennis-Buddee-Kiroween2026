// Round-trip test for TS generated from the test schema in test_validate.py.
// Same values and golden bytes as c_roundtrip.c, test_gen_py.py and swift_roundtrip.swift.
import assert from "node:assert/strict";
import { test } from "node:test";
import { Chunk, ProtoError, Shot, Stroke, type Vec3 } from "./tb_proto.ts";

const golden = Uint8Array.from([0x01, 0xef, 0xbe, 0xad, 0xde, 0x01, 0x44, 0x0c, 0x01, 0x01]);
const shot: Shot = { shotId: 0xdeadbeef, stroke: Stroke.backhand, speed: 31.4, sweet: { kind: "present", isSweet: true } };

function code(fn: () => unknown): string {
  try { fn(); } catch (e) { if (e instanceof ProtoError) return e.code; throw e; }
  return "no error";
}

test("golden bytes match C", () => {
  assert.deepEqual(Shot.encode(shot), golden);
  assert.deepEqual(Shot.encode({ ...shot, shotId: 0, stroke: Stroke.forehand, speed: 0, sweet: { kind: "absent" } }),
    Uint8Array.from([1, 0, 0, 0, 0, 0, 0, 0, 0]));
});

test("decode is bit-equal to float32", () => {
  const d = Shot.decode(golden);
  assert.equal(d.speed, Math.fround(Math.fround(3140) * Math.fround(0.01)));
  assert.deepEqual(d.sweet, { kind: "present", isSweet: true });
  assert.deepEqual(Shot.decode(Shot.encode(d)), d);
});

test("rejections use the C error codes", () => {
  const bad = (i: number, v: number) => { const b = golden.slice(); b[i] = v; return b; };
  assert.equal(code(() => Shot.decode(golden.slice(0, 3))), "ERR_SHORT");
  assert.equal(code(() => Shot.decode(Uint8Array.from([...golden, 0]))), "ERR_LONG");
  assert.equal(code(() => Shot.decode(bad(0, 2))), "ERR_ID");
  assert.equal(code(() => Shot.decode(bad(5, 9))), "ERR_ENUM");
  assert.equal(code(() => Shot.decode(bad(8, 7))), "ERR_TAG");
  assert.equal(code(() => Shot.decode(bad(9, 2))), "ERR_BOOL");
  assert.equal(code(() => Shot.encode({ ...shot, speed: 1000 })), "ERR_RANGE");
  assert.equal(code(() => Shot.encode({ ...shot, speed: NaN })), "ERR_RANGE");
  assert.equal(code(() => Shot.encode({ ...shot, shotId: -1 })), "ERR_RANGE");
  assert.equal(code(() => Shot.encode({ ...shot, stroke: 7 as Stroke })), "ERR_ENUM");
  const v: Vec3 = { x: 0, y: 0, z: 0 };
  assert.equal(code(() => Chunk.encode({ scale: 1, samples: Array(10).fill(v) })), "ERR_COUNT");
});

test("struct fields scale by the enclosing message", () => {
  const scale = Math.fround(Math.fround(Math.fround(16) * Math.fround(9.80665)) / Math.fround(32767));
  const head = new Uint8Array(5);
  head[0] = 2;
  new DataView(head.buffer).setFloat32(1, scale, true);
  const bytes = Uint8Array.from([...head, 2, 0x00, 0x08, 0x00, 0x80, 0, 0, 0, 0, 0, 0, 0xff, 0x7f]);
  const c = Chunk.decode(bytes);
  assert.equal(c.scale, scale);
  assert.equal(c.samples[0]!.x, Math.fround(2048 * scale));
  assert.equal(c.samples[0]!.y, Math.fround(-32768 * scale));
  assert.deepEqual(Chunk.encode(c), bytes);
});
