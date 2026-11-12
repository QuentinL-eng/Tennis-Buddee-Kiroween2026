"""Swift emitter (requirement P-2). Decoded values are SI `Float`s (float32, same arithmetic as C)."""

from __future__ import annotations

from .model import Field, Message, Schema, Struct, camel, pascal

STYPE = {"u8": "UInt8", "u16": "UInt16", "u32": "UInt32", "u64": "UInt64", "i8": "Int8", "i16": "Int16",
         "i32": "Int32", "f32": "Float", "bool": "Bool"}
UNS = {"i8": "u8", "i16": "u16", "i32": "u32"}
LIMITS = {"u8": (0, 255), "u16": (0, 65535), "u32": (0, 4294967295),
          "i8": (-128, 127), "i16": (-32768, 32767), "i32": (-2147483648, 2147483647)}

RUNTIME = """
public struct ProtoError: Error, Equatable, CustomStringConvertible {
    /// Matches the C tb_err_t name without TB_ (for example "ERR_SHORT").
    public let code: String
    public init(_ code: String) { self.code = code }
    public var description: String { code }
}

struct _W {
    var bytes: [UInt8] = []
    mutating func u8(_ v: UInt8) { bytes.append(v) }
    mutating func u16(_ v: UInt16) { for i in 0..<2 { bytes.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
    mutating func u32(_ v: UInt32) { for i in 0..<4 { bytes.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
    mutating func u64(_ v: UInt64) { for i in 0..<8 { bytes.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
    mutating func f32(_ v: Float) { u32(v.bitPattern) }
    mutating func bool(_ v: Bool) { u8(v ? 1 : 0) }
}

struct _R {
    let b: [UInt8]
    var n = 0
    init(_ b: [UInt8]) { self.b = b }
    mutating func take(_ k: Int) throws -> UInt64 {
        guard b.count - n >= k else { throw ProtoError("ERR_SHORT") }
        var x: UInt64 = 0
        for i in 0..<k { x |= UInt64(b[n + i]) << (8 * UInt64(i)) }
        n += k
        return x
    }
    mutating func u8() throws -> UInt8 { UInt8(try take(1)) }
    mutating func u16() throws -> UInt16 { UInt16(try take(2)) }
    mutating func u32() throws -> UInt32 { UInt32(try take(4)) }
    mutating func u64() throws -> UInt64 { try take(8) }
    mutating func f32() throws -> Float { Float(bitPattern: try u32()) }
    mutating func bool() throws -> Bool {
        let v = try u8()
        guard v <= 1 else { throw ProtoError("ERR_BOOL") }
        return v == 1
    }
    func end() throws { guard n == b.count else { throw ProtoError("ERR_LONG") } }
}

@inline(__always) func _si<T: BinaryInteger>(_ raw: T, _ scale: Float) -> Float { Float(raw) * scale }

func _q(_ value: Float, _ scale: Float, _ lo: Float, _ hi: Float) throws -> Int64 {
    var q = value / scale
    guard !q.isNaN else { throw ProtoError("ERR_RANGE") }
    q += q >= 0 ? 0.5 : -0.5
    guard q > lo - 1, q < hi + 1 else { throw ProtoError("ERR_RANGE") }
    return Int64(q)
}
"""


class _Sw:
    def __init__(self, s: Schema):
        self.s = s
        self.out: list[str] = []
        self.n = 0

    def var(self, base: str) -> str:
        self.n += 1
        return f"v{self.n}_{base}"

    def vtype(self, f: Field, owner: str) -> str:
        if f.kind == "variant":
            return f"{owner}{pascal(f.name)}"
        if f.kind in ("enum", "struct"):
            return f.type
        return "Float" if f.is_scaled else STYPE[f.type]

    def ftype(self, f: Field, owner: str) -> str:
        t = self.vtype(f, owner)
        return f"[{t}]" if f.is_array else t

    def default(self, f: Field, owner: str) -> str:
        if f.is_array:
            return "[]"
        if f.kind == "variant":
            c = f.cases[0]
            return f".{camel(c.name)}" + (f"({owner}{pascal(f.name)}{pascal(c.name)}())" if c.fields else "")
        if f.kind == "struct":
            return f"{f.type}()"
        if f.kind == "enum":
            return f".{camel(self.s.enum(f.type).values[0][0])}"
        return "false" if f.type == "bool" else "0"

    def record(self, name: str, fields: list[Field], owner: str, header: list[str]) -> None:
        for f in fields:
            if f.kind == "variant":
                for c in f.cases:
                    if c.fields:
                        cname = f"{owner}{pascal(f.name)}{pascal(c.name)}"
                        self.record(cname, c.fields, cname, [])
                cases = []
                for c in f.cases:
                    payload = f"(_ value: {owner}{pascal(f.name)}{pascal(c.name)})" if c.fields else ""
                    cases.append(f"    case {camel(c.name)}{payload}")
                self.out += ["", f"public enum {owner}{pascal(f.name)}: Equatable, Sendable {{", *cases, "}"]
        self.out += ["", f"public struct {name}: Equatable, Sendable {{", *header]
        for f in fields:
            note = f"  // {f.unit}{', estimate' if f.estimate else ''}" if f.is_physical else ""
            self.out.append(f"    public var {camel(f.name)}: {self.ftype(f, owner)}{note}")
        params = ", ".join(f"{camel(f.name)}: {self.ftype(f, owner)} = {self.default(f, owner)}" for f in fields)
        self.out.append(f"    public init({params}) {{")
        self.out += [f"        self.{camel(f.name)} = {camel(f.name)}" for f in fields]
        self.out.append("    }")
        self.out.append("}")

    # --- encode -------------------------------------------------------------
    def enc_one(self, f: Field, e: str, scope: dict[str, str], ind: str) -> list[str]:
        if f.kind == "struct":
            return [f"{ind}try _enc{f.type}(&w, {e}, {self.scale_args(f.type, scope)})"]
        if f.kind == "enum":
            return [f"{ind}w.{self.s.enum(f.type).type}({e}.rawValue)"]
        if f.type == "bool":
            return [f"{ind}w.bool({e})"]
        if f.type == "f32":
            return [f"{ind}w.f32({e})"]
        wire = UNS.get(f.type, f.type)
        if f.is_scaled:
            sc = f"Float({f.scale!r})" if f.scale is not None else scope[f.scale_field]
            lo, hi = LIMITS[f.type]
            raw = f"{STYPE[f.type]}(try _q({e}, {sc}, {lo}, {hi}))"
        else:
            raw = e
        if f.type in UNS:
            raw = f"{STYPE[wire]}(bitPattern: {raw})"
        return [f"{ind}w.{wire}({raw})"]

    def enc_fields(self, fields: list[Field], obj: str, owner: str, scope: dict[str, str], ind: str) -> list[str]:
        out, scope = [], dict(scope)
        for f in fields:
            e = f"{obj}.{camel(f.name)}" if obj else camel(f.name)
            scope[f.name] = e
            if f.kind == "variant":
                out.append(f"{ind}switch {e} {{")
                for c in f.cases:
                    if c.fields:
                        out.append(f"{ind}case .{camel(c.name)}(let c):")
                        out.append(f"{ind}    w.u8({c.tag})")
                        out += self.enc_fields(c.fields, "c", f"{owner}{pascal(f.name)}{pascal(c.name)}", scope,
                                               ind + "    ")
                    else:
                        out += [f"{ind}case .{camel(c.name)}:", f"{ind}    w.u8({c.tag})"]
                out.append(f"{ind}}}")
            elif f.is_array:
                if f.max_count:
                    out += [f"{ind}guard {e}.count <= {f.max_count} else {{ throw ProtoError(\"ERR_COUNT\") }}",
                            f"{ind}w.{f.prefix_type}({STYPE[f.prefix_type]}({e}.count))"]
                else:
                    out.append(f"{ind}guard {e}.count == {f.count} else {{ throw ProtoError(\"ERR_COUNT\") }}")
                out += [f"{ind}for x in {e} {{", *self.enc_one(f, "x", scope, ind + "    "), f"{ind}}}"]
            else:
                out += self.enc_one(f, e, scope, ind)
        return out

    # --- decode -------------------------------------------------------------
    def dec_one(self, f: Field, scope: dict[str, str]) -> str:
        if f.kind == "struct":
            return f"try _dec{f.type}(&r, {self.scale_args(f.type, scope)})"
        if f.kind == "enum":
            et = self.s.enum(f.type).type
            return f"try {{ let raw = try r.{et}(); guard let v = {f.type}(rawValue: raw) else {{ " \
                   f"throw ProtoError(\"ERR_ENUM\") }}; return v }}()"
        if f.type in ("bool", "f32"):
            return f"try r.{f.type}()"
        wire = UNS.get(f.type, f.type)
        raw = f"try r.{wire}()"
        if f.type in UNS:
            raw = f"{STYPE[f.type]}(bitPattern: {raw})"
        if f.is_scaled:
            sc = f"Float({f.scale!r})" if f.scale is not None else scope[f.scale_field]
            return f"_si({raw}, {sc})"
        return raw

    def dec_fields(self, fields: list[Field], owner: str, scope: dict[str, str], ind: str) -> tuple[list[str], str]:
        """Emit decode statements; return (lines, constructor-argument list)."""
        out, args, scope = [], [], dict(scope)
        for f in fields:
            v = self.var(camel(f.name))
            scope[f.name] = v
            args.append(f"{camel(f.name)}: {v}")
            if f.kind == "variant":
                out += [f"{ind}let {v}: {owner}{pascal(f.name)}", f"{ind}switch try r.u8() {{"]
                for c in f.cases:
                    out.append(f"{ind}case {c.tag}:")
                    if c.fields:
                        cname = f"{owner}{pascal(f.name)}{pascal(c.name)}"
                        lines, cargs = self.dec_fields(c.fields, cname, scope, ind + "    ")
                        out += lines + [f"{ind}    {v} = .{camel(c.name)}({cname}({cargs}))"]
                    else:
                        out.append(f"{ind}    {v} = .{camel(c.name)}")
                out += [f"{ind}default: throw ProtoError(\"ERR_TAG\")", f"{ind}}}"]
            elif f.is_array:
                n = self.var("n")
                if f.max_count:
                    out += [f"{ind}let {n} = Int(try r.{f.prefix_type}())",
                            f"{ind}guard {n} <= {f.max_count} else {{ throw ProtoError(\"ERR_COUNT\") }}"]
                else:
                    out.append(f"{ind}let {n} = {f.count}")
                out += [f"{ind}var {v}: [{self.vtype(f, owner)}] = []", f"{ind}{v}.reserveCapacity({n})",
                        f"{ind}for _ in 0..<{n} {{ {v}.append({self.dec_one(f, scope)}) }}"]
            else:
                out.append(f"{ind}let {v} = {self.dec_one(f, scope)}")
        return out, ", ".join(args)

    def needed_scales(self, name: str) -> list[str]:
        names: list[str] = []
        for f in self.s.struct(name).fields:
            for n in ([f.scale_field] if f.scale_field else []) + (self.needed_scales(f.type) if f.kind == "struct"
                                                                    else []):
                if n not in names:
                    names.append(n)
        return names

    def scale_args(self, name: str, scope: dict[str, str]) -> str:
        items = ", ".join(f'"{n}": {scope[n]}' for n in self.needed_scales(name))
        return f"[{items}]" if items else "[:]"

    def struct(self, st: Struct) -> None:
        self.record(st.name, st.fields, st.name, [])
        scope = {n: f'sc["{n}"]!' for n in self.needed_scales(st.name)}
        lines, args = self.dec_fields(st.fields, st.name, scope, "    ")
        self.out += ["", f"func _enc{st.name}(_ w: inout _W, _ v: {st.name}, _ sc: [String: Float]) throws {{",
                     *self.enc_fields(st.fields, "v", st.name, scope, "    "), "}", "",
                     f"func _dec{st.name}(_ r: inout _R, _ sc: [String: Float]) throws -> {st.name} {{",
                     *lines, f"    return {st.name}({args})", "}"]

    def message(self, m: Message) -> None:
        header = [f"    /// {m.doc.strip() or m.name} (characteristic \"{m.characteristic}\").",
                  f"    public static let id: UInt8 = 0x{m.id:02x}", f"    public static let maxSize = {m.max_size}"]
        self.record(m.name, m.fields, m.name, header)
        lines, args = self.dec_fields(m.fields, m.name, {}, "        ")
        self.out += ["", f"extension {m.name} {{", "    public func encode() throws -> [UInt8] {",
                     "        var w = _W()", "        w.u8(Self.id)",
                     *self.enc_fields(m.fields, "self", m.name, {}, "        "), "        return w.bytes", "    }",
                     "", "    public static func decode(_ buf: [UInt8]) throws -> Self {", "        var r = _R(buf)",
                     "        guard try r.u8() == id else { throw ProtoError(\"ERR_ID\") }", *lines,
                     "        try r.end()", f"        return Self({args})", "    }", "}"]


def emit(s: Schema) -> dict[str, str]:
    g = _Sw(s)
    g.out += [f"// GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml", f"// schema sha256 {s.sha256}",
              "// Regenerate with `make protocol`.", "", "public enum TBProto {",
              f"    public static let major = {s.major}", f"    public static let minor = {s.minor}",
              f'    public static let schemaSHA256 = "{s.sha256}"', f"    public static let mtuPayload = {s.mtu_payload}",
              "}", RUNTIME.rstrip()]
    for e in s.enums:
        g.out += ["", f"public enum {e.name}: {STYPE[e.type]}, Equatable, Sendable, CaseIterable {{",
                  *[f"    case {camel(k)} = {v}" for k, v in e.values], "}"]
    for st in s.structs:
        g.struct(st)
    for m in s.messages:
        g.message(m)
    if s.handshake:
        hs = s.handshake
        g.out += ["", "extension TBProto {",
                  "    /// P-8: throws ProtoError(\"ERR_VERSION\") unless the peer reports our protocol major.",
                  f"    public static func checkCompatible(_ peer: {hs['message']}) throws {{",
                  f"        guard Int(peer.{camel(hs['major_field'])}) == major else {{ throw ProtoError(\"ERR_VERSION\") }}",
                  "    }", "}"]
    if s.service_uuid:
        g.out += ["", "/// GATT layout (racket = peripheral).", "public enum TBGatt {",
                  f'    public static let serviceUUID = "{s.service_uuid}"',
                  *[f'    public static let {camel(n)}UUID = "{c["uuid"]}"' for n, c in s.characteristics.items()],
                  "    /// The characteristic name a message id travels on.",
                  "    public static let messageCharacteristic: [UInt8: String] = [" +
                  ", ".join(f'0x{m.id:02x}: "{m.characteristic}"' for m in s.messages) + "]", "}"]
    g.out.append("")
    return {"TBProtocol/TBProtocol.swift": "\n".join(g.out)}
