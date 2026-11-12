"""TypeScript emitter (requirement P-2). Erasable syntax only, so Node can run it without a build step.

Scaled fields decode to `number` rounded through Math.fround at every step, bit-equal to the C float32 value.
u64 fields are `bigint`.
"""

from __future__ import annotations

from .model import Field, Message, Schema, Struct, camel, pascal

LIMITS = {"u8": (0, 255), "u16": (0, 65535), "u32": (0, 4294967295),
          "i8": (-128, 127), "i16": (-32768, 32767), "i32": (-2147483648, 2147483647)}
DV = {"u8": "Uint8", "u16": "Uint16", "u32": "Uint32", "i8": "Int8", "i16": "Int16", "i32": "Int32",
      "f32": "Float32"}
SIZE = {"u8": 1, "u16": 2, "u32": 4, "u64": 8, "i8": 1, "i16": 2, "i32": 4, "f32": 4, "bool": 1}

RUNTIME = """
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
"""


class _Ts:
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
        return {"bool": "boolean", "u64": "bigint"}.get(f.type, "number")

    def record(self, name: str, fields: list[Field], owner: str) -> None:
        for f in fields:
            if f.kind == "variant":
                alts = []
                for c in f.cases:
                    cname = f"{owner}{pascal(f.name)}{pascal(c.name)}"
                    self.record(cname, c.fields, cname)
                    alts.append(f'({{ kind: "{camel(c.name)}" }} & {cname})')
                self.out += ["", f"export type {owner}{pascal(f.name)} = {' | '.join(alts)};"]
        self.out += ["", f"export interface {name} {{"]
        for f in fields:
            note = f"  // {f.unit}{', estimate' if f.estimate else ''}" if f.is_physical else ""
            t = self.vtype(f, owner)
            self.out.append(f"  {camel(f.name)}: {t + '[]' if f.is_array else t};{note}")
        self.out.append("}")

    def enc_one(self, f: Field, e: str, scope: dict[str, str]) -> str:
        if f.kind == "struct":
            return f"enc{f.type}(w, {e}, {self.scale_args(f.type, scope)});"
        if f.kind == "enum":
            et = self.s.enum(f.type).type
            return f'if (!{f.type}Values.has({e})) throw new ProtoError("ERR_ENUM", `${{{e}}}`); ' \
                   f'w.put("{DV[et]}", {SIZE[et]}, {e});'
        if f.type == "bool":
            return f"w.bool({e});"
        if f.type == "u64":
            return f"w.u64({e});"
        if f.type == "f32":
            return f'w.put("Float32", 4, {e});'
        lo, hi = LIMITS[f.type]
        if f.is_scaled:
            sc = repr(f.scale) if f.scale is not None else scope[f.scale_field]
            e = f"quant({e}, {sc}, {lo}, {hi})"
        return f'w.int("{DV[f.type]}", {SIZE[f.type]}, {lo}, {hi}, {e});'

    def enc_fields(self, fields: list[Field], obj: str, owner: str, scope: dict[str, str], ind: str) -> list[str]:
        out, scope = [], dict(scope)
        for f in fields:
            e = f"{obj}.{camel(f.name)}"
            scope[f.name] = e
            if f.kind == "variant":
                out.append(f"{ind}switch ({e}.kind) {{")
                for c in f.cases:
                    out.append(f'{ind}  case "{camel(c.name)}": {{')
                    out.append(f'{ind}    w.put("Uint8", 1, {c.tag});')
                    out += self.enc_fields(c.fields, e, f"{owner}{pascal(f.name)}{pascal(c.name)}", scope, ind + "    ")
                    out.append(f"{ind}    break;")
                    out.append(f"{ind}  }}")
                out += [f'{ind}  default: throw new ProtoError("ERR_TAG");', f"{ind}}}"]
            elif f.is_array:
                if f.max_count:
                    out += [f'{ind}if ({e}.length > {f.max_count}) throw new ProtoError("ERR_COUNT", "{f.name}");',
                            f'{ind}w.put("{DV[f.prefix_type]}", {SIZE[f.prefix_type]}, {e}.length);']
                else:
                    out.append(f'{ind}if ({e}.length !== {f.count}) throw new ProtoError("ERR_COUNT", "{f.name}");')
                out.append(f"{ind}for (const x of {e}) {{ {self.enc_one(f, 'x', scope)} }}")
            else:
                out.append(f"{ind}{self.enc_one(f, e, scope)}")
        return out

    def dec_one(self, f: Field, scope: dict[str, str]) -> str:
        if f.kind == "struct":
            return f"dec{f.type}(r, {self.scale_args(f.type, scope)})"
        if f.kind == "enum":
            et = self.s.enum(f.type).type
            return f'as{f.type}(r.get("{DV[et]}", {SIZE[et]}))'
        if f.type == "bool":
            return "r.bool()"
        if f.type == "u64":
            return "r.u64()"
        raw = f'r.get("{DV[f.type]}", {SIZE[f.type]})'
        if f.is_scaled:
            sc = repr(f.scale) if f.scale is not None else scope[f.scale_field]
            return f"si({raw}, {sc})"
        return raw

    def dec_fields(self, fields: list[Field], owner: str, scope: dict[str, str], ind: str) -> tuple[list[str], str]:
        out, args, scope = [], [], dict(scope)
        for f in fields:
            v = self.var(camel(f.name))
            scope[f.name] = v
            args.append(f"{camel(f.name)}: {v}")
            if f.kind == "variant":
                out += [f"{ind}let {v}: {owner}{pascal(f.name)};", f'{ind}switch (r.get("Uint8", 1)) {{']
                for c in f.cases:
                    cname = f"{owner}{pascal(f.name)}{pascal(c.name)}"
                    lines, cargs = self.dec_fields(c.fields, cname, scope, ind + "    ")
                    sep = ", " if cargs else ""
                    out += [f"{ind}  case {c.tag}: {{", *lines,
                            f'{ind}    {v} = {{ kind: "{camel(c.name)}"{sep}{cargs} }};', f"{ind}    break;", f"{ind}  }}"]
                out += [f'{ind}  default: throw new ProtoError("ERR_TAG");', f"{ind}}}"]
            elif f.is_array:
                n = self.var("n")
                if f.max_count:
                    out += [f'{ind}const {n} = r.get("{DV[f.prefix_type]}", {SIZE[f.prefix_type]});',
                            f'{ind}if ({n} > {f.max_count}) throw new ProtoError("ERR_COUNT", "{f.name}");']
                else:
                    out.append(f"{ind}const {n} = {f.count};")
                out += [f"{ind}const {v}: {self.vtype(f, owner)}[] = [];",
                        f"{ind}for (let i = 0; i < {n}; i++) {v}.push({self.dec_one(f, scope)});"]
            else:
                out.append(f"{ind}const {v} = {self.dec_one(f, scope)};")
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
        return "{ " + ", ".join(f"{n}: {scope[n]}" for n in self.needed_scales(name)) + " }"

    def struct(self, st: Struct) -> None:
        self.record(st.name, st.fields, st.name)
        names = self.needed_scales(st.name)
        sc_t = "{ " + "; ".join(f"{n}: number" for n in names) + " }" if names else "Record<string, never>"
        scope = {n: f"sc.{n}" for n in names}
        lines, args = self.dec_fields(st.fields, st.name, scope, "  ")
        self.out += ["", f"function enc{st.name}(w: W, v: {st.name}, sc: {sc_t}): void {{",
                     *self.enc_fields(st.fields, "v", st.name, scope, "  "), "}", "",
                     f"function dec{st.name}(r: R, sc: {sc_t}): {st.name} {{", *lines,
                     f"  return {{ {args} }};", "}"]

    def message(self, m: Message) -> None:
        self.record(m.name, m.fields, m.name)
        lines, args = self.dec_fields(m.fields, m.name, {}, "    ")
        doc = m.doc.strip() or m.name
        self.out += ["", f'/** {doc} (characteristic "{m.characteristic}"). */', f"export const {m.name} = {{",
                     f"  id: 0x{m.id:02x},", f"  maxSize: {m.max_size},",
                     f"  encode(m: {m.name}): Uint8Array {{", "    const w = new W();",
                     '    w.put("Uint8", 1, 0x%02x);' % m.id, *self.enc_fields(m.fields, "m", m.name, {}, "    "),
                     "    return w.done();", "  },", f"  decode(buf: Uint8Array): {m.name} {{", "    const r = new R(buf);",
                     f'    if (r.get("Uint8", 1) !== 0x{m.id:02x}) throw new ProtoError("ERR_ID");', *lines,
                     "    r.end();", f"    return {{ {args} }};", "  },", "} as const;"]


def emit(s: Schema) -> dict[str, str]:
    g = _Ts(s)
    g.out += ["// GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml", f"// schema sha256 {s.sha256}",
              "// Regenerate with `make protocol`.", "", f"export const MAJOR = {s.major};",
              f"export const MINOR = {s.minor};", f'export const SCHEMA_SHA256 = "{s.sha256}";',
              f"export const MTU_PAYLOAD = {s.mtu_payload};", RUNTIME.rstrip()]
    for e in s.enums:
        vals = ", ".join(f"{camel(k)}: {v}" for k, v in e.values)
        g.out += ["", f"export const {e.name} = {{ {vals} }} as const;",
                  f"export type {e.name} = (typeof {e.name})[keyof typeof {e.name}];",
                  f"const {e.name}Values: ReadonlySet<number> = new Set(Object.values({e.name}));",
                  f"function as{e.name}(v: number): {e.name} {{",
                  f'  if (!{e.name}Values.has(v)) throw new ProtoError("ERR_ENUM", `{e.name}=${{v}}`);',
                  f"  return v as {e.name};", "}"]
    for st in s.structs:
        g.struct(st)
    for m in s.messages:
        g.message(m)
    if s.handshake:
        hs = s.handshake
        major = camel(hs["major_field"])
        g.out += ["", "/** P-8: throws ProtoError(\"ERR_VERSION\") unless the peer reports our protocol major. */",
                  f"export function checkCompatible(peer: {hs['message']}): void {{",
                  f'  if (peer.{major} !== MAJOR) throw new ProtoError("ERR_VERSION", `peer ${{peer.{major}}}`);',
                  "}"]
    if s.service_uuid:
        chars = ", ".join(f'{camel(n)}: {{ uuid: "{c["uuid"]}", properties: [{", ".join(f'"{p}"' for p in c["properties"])}] }}'
                          for n, c in s.characteristics.items())
        msg = ", ".join(f'[{m.name}.id]: "{m.characteristic}"' for m in s.messages)
        g.out += ["", "/** GATT layout (racket = peripheral). */",
                  f'export const GATT = {{ serviceUuid: "{s.service_uuid}", characteristics: {{ {chars} }} }} as const;',
                  f"export const MESSAGE_CHARACTERISTIC: Readonly<Record<number, string>> = {{ {msg} }};"]
    ids = ", ".join(f"[{m.name}.id]: {m.name}" for m in s.messages)
    g.out += ["", f"export const MESSAGES = {{ {ids} }} as const;", ""]
    return {"tb_proto.ts": "\n".join(g.out)}
