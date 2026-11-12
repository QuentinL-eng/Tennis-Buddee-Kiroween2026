"""C emitter: one header + one source, no heap, explicit little-endian (requirement P-2).

Structs hold WIRE values (integers as sent), so firmware can pass core's packed samples straight through.
Every scaled field gets generated `_si()` getters and `_set_si()` setters: the scale is applied here only.
"""

from __future__ import annotations

from .model import Field, Message, Schema, Struct, snake

CTYPE = {"u8": "uint8_t", "u16": "uint16_t", "u32": "uint32_t", "u64": "uint64_t", "i8": "int8_t",
         "i16": "int16_t", "i32": "int32_t", "f32": "float", "bool": "bool"}
SIZE = {"u8": 1, "u16": 2, "u32": 4, "u64": 8, "i8": 1, "i16": 2, "i32": 4, "f32": 4, "bool": 1}
UNSIGNED = {"i8": "uint8_t", "i16": "uint16_t", "i32": "uint32_t"}
LIMITS = {"u8": ("0", "255"), "u16": ("0", "65535"), "u32": ("0", "4294967295.0"),
          "i8": ("-128", "127"), "i16": ("-32768", "32767"), "i32": ("-2147483648.0", "2147483647.0")}
ERRORS = [("OK", 0, "success"), ("ERR_CAP", -1, "output buffer too small"),
          ("ERR_SHORT", -2, "input ended early"), ("ERR_LONG", -3, "trailing bytes after message"),
          ("ERR_ID", -4, "wrong message id"), ("ERR_ENUM", -5, "unknown enum value"),
          ("ERR_TAG", -6, "unknown variant tag"), ("ERR_BOOL", -7, "bool byte not 0 or 1"),
          ("ERR_COUNT", -8, "array count above maximum"), ("ERR_RANGE", -9, "value does not fit the wire type"),
          ("ERR_VERSION", -10, "peer speaks a different protocol major version")]


def _flit(x: float) -> str:
    s = repr(float(x))
    return s + "f"


class _C:
    def __init__(self, s: Schema):
        self.s = s
        self.used: set[str] = set()
        self.h: list[str] = []
        self.c: list[str] = []

    def wire(self, f: Field) -> str:
        return self.s.enum(f.type).type if f.kind == "enum" else f.type

    def tname(self, f: Field, owner: str) -> str:
        if f.kind == "prim":
            return CTYPE[f.type]
        if f.kind in ("enum", "struct"):
            return f"tb_{snake(f.type)}_t"
        return f"tb_{owner}_{f.name}_t"

    # --- declarations ------------------------------------------------------
    def decl_fields(self, fields: list[Field], owner: str) -> list[str]:
        out = []
        for f in fields:
            if f.kind == "variant":
                self.decl_variant(f, owner)
            note = ""
            if f.is_physical:
                how = f", x{f.scale:g} per count" if f.scale else f", scale in {f.scale_field}" if f.scale_field else ""
                note = f"  /* {f.unit}{how}{', ESTIMATE' if f.estimate else ''} */"
            t = self.tname(f, owner)
            if f.max_count:
                out.append(f"    {CTYPE[f.prefix_type]} {f.name}_count;")
                out.append(f"    {t} {f.name}[{f.max_count}];{note}")
            elif f.count:
                out.append(f"    {t} {f.name}[{f.count}];{note}")
            else:
                out.append(f"    {t} {f.name};{note}")
        return out

    def decl_variant(self, f: Field, owner: str) -> None:
        base = f"tb_{owner}_{f.name}"
        tags = ", ".join(f"{base.upper()}_{c.name.upper()} = {c.tag}" for c in f.cases)
        self.h.append(f"typedef enum {{ {tags} }} {base}_tag_t;")
        members = []
        for c in f.cases:
            if c.fields:
                body = self.decl_fields(c.fields, f"{owner}_{f.name}_{c.name}")
                self.h += ["typedef struct {", *body, f"}} {base}_{c.name}_t;"]
                members.append(f"        {base}_{c.name}_t {c.name};")
        self.h += ["typedef struct {", f"    {base}_tag_t tag;"]
        if members:
            self.h += ["    union {", *members, "    } as;"]
        self.h += [f"}} {base}_t;", ""]

    # --- codec bodies (w / r are pointers; rc is declared by the caller) ------
    def put(self, f: Field, e: str, owner: str, ind: str) -> list[str]:
        if f.kind == "prim":
            self.used.add(f.type)
            return [f"{ind}put_{f.type}(w, {e});"]
        if f.kind == "enum":
            t = self.wire(f)
            self.used.add(t)
            return [f"{ind}if (!tb_{snake(f.type)}_valid((uint32_t){e})) return TB_ERR_ENUM;",
                    f"{ind}put_{t}(w, ({CTYPE[t]}){e});"]
        if f.kind == "struct":
            return [f"{ind}if ((rc = enc_{snake(f.type)}(w, &{e})) != TB_OK) return rc;"]
        self.used.add("u8")
        base = f"tb_{owner}_{f.name}".upper()
        out = [f"{ind}switch ({e}.tag) {{"]
        for c in f.cases:
            out += [f"{ind}case {base}_{c.name.upper()}:", f"{ind}    put_u8(w, {c.tag});",
                    *self.put_fields(c.fields, f"{e}.as.{c.name}.", f"{owner}_{f.name}_{c.name}", ind + "    "),
                    f"{ind}    break;"]
        return out + [f"{ind}default: return TB_ERR_TAG;", f"{ind}}}"]

    def get(self, f: Field, e: str, owner: str, ind: str) -> list[str]:
        if f.kind == "prim":
            self.used.add(f.type)
            return [f"{ind}if ((rc = get_{f.type}(r, &{e})) != TB_OK) return rc;"]
        if f.kind == "enum":
            t = self.wire(f)
            self.used.add(t)
            return [f"{ind}{{ {CTYPE[t]} raw; if ((rc = get_{t}(r, &raw)) != TB_OK) return rc;",
                    f"{ind}  if (!tb_{snake(f.type)}_valid(raw)) return TB_ERR_ENUM;",
                    f"{ind}  {e} = (tb_{snake(f.type)}_t)raw; }}"]
        if f.kind == "struct":
            return [f"{ind}if ((rc = dec_{snake(f.type)}(r, &{e})) != TB_OK) return rc;"]
        self.used.add("u8")
        base = f"tb_{owner}_{f.name}".upper()
        out = [f"{ind}{{ uint8_t tag; if ((rc = get_u8(r, &tag)) != TB_OK) return rc;", f"{ind}  switch (tag) {{"]
        for c in f.cases:
            out += [f"{ind}  case {c.tag}:", f"{ind}      {e}.tag = {base}_{c.name.upper()};",
                    *self.get_fields(c.fields, f"{e}.as.{c.name}.", f"{owner}_{f.name}_{c.name}", ind + "      "),
                    f"{ind}      break;"]
        return out + [f"{ind}  default: return TB_ERR_TAG;", f"{ind}  }}", f"{ind}}}"]

    def _loop(self, f: Field, e: str, owner: str, ind: str, one) -> list[str]:
        n = f"{e}_count" if f.max_count else str(f.count)
        return [f"{ind}for (size_t i = 0; i < (size_t){n}; i++) {{", *one(f, f"{e}[i]", owner, ind + "    "),
                f"{ind}}}"]

    def put_fields(self, fields: list[Field], pre: str, owner: str, ind: str) -> list[str]:
        out = []
        for f in fields:
            e = pre + f.name
            if f.max_count:
                self.used.add(f.prefix_type)
                out += [f"{ind}if ({e}_count > {f.max_count}) return TB_ERR_COUNT;",
                        f"{ind}put_{f.prefix_type}(w, {e}_count);"]
            out += self._loop(f, e, owner, ind, self.put) if f.is_array else self.put(f, e, owner, ind)
        return out

    def get_fields(self, fields: list[Field], pre: str, owner: str, ind: str) -> list[str]:
        out = []
        for f in fields:
            e = pre + f.name
            if f.max_count:
                self.used.add(f.prefix_type)
                out += [f"{ind}if ((rc = get_{f.prefix_type}(r, &{e}_count)) != TB_OK) return rc;",
                        f"{ind}if ({e}_count > {f.max_count}) return TB_ERR_COUNT;"]
            out += self._loop(f, e, owner, ind, self.get) if f.is_array else self.get(f, e, owner, ind)
        return out

    # --- SI accessors --------------------------------------------------------
    def accessors(self, fields: list[Field], rtype: str, pre: str, name: str, scope: dict[str, str],
                  struct_level: bool) -> None:
        scope = dict(scope)
        for f in fields:
            path = pre + f.name
            scope[f.name] = path
            if f.kind == "variant":
                for c in f.cases:
                    self.accessors(c.fields, rtype, f"{path}.as.{c.name}.", f"{name}_{f.name}_{c.name}",
                                   scope, struct_level)
            if not f.is_scaled:
                continue
            extra = []
            if f.scale is not None:
                scale = _flit(f.scale)
            elif struct_level:
                extra.append("float scale_per_count")
                scale = "scale_per_count"
            else:
                scale = f"m->{scope[f.scale_field]}"
            if f.is_array:
                extra.append("size_t i")
            idx = "[i]" if f.is_array else ""
            fn = f"tb_{name}_{f.name}"
            tail = "".join(", " + x for x in extra)
            self.h += [f"/* {f.unit}{', ESTIMATE' if f.estimate else ''} */",
                       f"static inline float {fn}_si(const {rtype} *m{tail})",
                       f"{{ return (float)m->{path}{idx} * {scale}; }}",
                       f"int {fn}_set_si({rtype} *m{tail}, float value);"]
            lo, hi = LIMITS[f.type]
            self.c += [f"int {fn}_set_si({rtype} *m{tail}, float value)", "{",
                       f"    float q = value / {scale};",
                       "    if (q != q) return TB_ERR_RANGE; /* NaN */",
                       "    q += (q >= 0.0f) ? 0.5f : -0.5f;",
                       f"    if (q <= (float){lo} - 1.0f || q >= (float){hi} + 1.0f) return TB_ERR_RANGE;",
                       f"    m->{path}{idx} = ({CTYPE[f.type]})q;", "    return TB_OK;", "}", ""]

    # --- units of output -----------------------------------------------------
    def struct(self, st: Struct) -> None:
        n = snake(st.name)
        self.h += ["typedef struct {", *self.decl_fields(st.fields, n), f"}} tb_{n}_t;"]
        self.accessors(st.fields, f"tb_{n}_t", "", n, {}, True)
        self.h.append("")
        self.c += [f"static int enc_{n}(wr_t *w, const tb_{n}_t *v)", "{", "    int rc = TB_OK;",
                   *self.put_fields(st.fields, "v->", n, "    "), "    return rc;", "}", "",
                   f"static int dec_{n}(rd_t *r, tb_{n}_t *v)", "{", "    int rc;",
                   *self.get_fields(st.fields, "v->", n, "    "), "    return TB_OK;", "}", ""]

    def message(self, m: Message) -> None:
        n = snake(m.name)
        N = n.upper()
        doc = f" {m.doc.strip()}" if m.doc.strip() else ""
        self.h += [f"/* {m.name} (characteristic '{m.characteristic}').{doc} */",
                   f"#define TB_MSG_{N} 0x{m.id:02x}", f"#define TB_{N}_MAX_SIZE {m.max_size}u"]
        body = self.decl_fields(m.fields, n)
        self.h += ["typedef struct {", *body, f"}} tb_{n}_t;",
                   f"int tb_{n}_encode(const tb_{n}_t *m, uint8_t *buf, size_t cap, size_t *out_len);",
                   f"int tb_{n}_decode(tb_{n}_t *m, const uint8_t *buf, size_t len);"]
        self.accessors(m.fields, f"tb_{n}_t", "", n, {}, False)
        self.h.append("")
        self.used.add("u8")
        self.c += [f"int tb_{n}_encode(const tb_{n}_t *m, uint8_t *buf, size_t cap, size_t *out_len)", "{",
                   "    wr_t w_ = { buf, cap, 0, TB_OK }, *w = &w_;", "    int rc = TB_OK;",
                   f"    put_u8(w, TB_MSG_{N});", *self.put_fields(m.fields, "m->", n, "    "),
                   "    (void)rc;", "    if (w->err != TB_OK) return w->err;", "    *out_len = w->n;",
                   "    return TB_OK;", "}", "",
                   f"int tb_{n}_decode(tb_{n}_t *m, const uint8_t *buf, size_t len)", "{",
                   "    rd_t r_ = { buf, len, 0 }, *r = &r_;", "    int rc;", "    uint8_t id;",
                   "    memset(m, 0, sizeof *m);", "    if ((rc = get_u8(r, &id)) != TB_OK) return rc;",
                   f"    if (id != TB_MSG_{N}) return TB_ERR_ID;", *self.get_fields(m.fields, "m->", n, "    "),
                   "    return r->n == r->len ? TB_OK : TB_ERR_LONG;", "}", ""]

    def prim_helpers(self) -> list[str]:
        out = []
        for t in sorted(self.used, key=lambda t: list(CTYPE).index(t)):
            ct, k = CTYPE[t], SIZE[t]
            if t == "f32":
                put = "uint32_t u; memcpy(&u, &v, 4); put_le(w, u, 4);"
                get = "uint32_t u = (uint32_t)x; memcpy(v, &u, 4);"
            elif t == "bool":
                put = "put_le(w, v ? 1u : 0u, 1);"
                get = "if (x > 1u) return TB_ERR_BOOL; *v = x == 1u;"
            elif t in UNSIGNED:
                put = f"put_le(w, ({UNSIGNED[t]})v, {k});"
                get = f"*v = ({ct})({UNSIGNED[t]})x;"
            else:
                put = f"put_le(w, v, {k});"
                get = f"*v = ({ct})x;"
            out += [f"static void put_{t}(wr_t *w, {ct} v) {{ {put} }}",
                    f"static int get_{t}(rd_t *r, {ct} *v)",
                    f"{{ uint64_t x; int rc = get_le(r, &x, {k}); if (rc != TB_OK) return rc; {get} return TB_OK; }}"]
        return out


def uuid128_le(u: str) -> str:
    """'xxxxxxxx-...' -> C byte list, least significant byte first (the order BLE stacks store 128-bit UUIDs)."""
    b = bytes.fromhex(u.replace("-", ""))
    return ", ".join(f"0x{x:02x}" for x in reversed(b))


def _gatt(s: Schema) -> list[str]:
    """GATT layout: service and characteristic UUIDs (string and byte forms), properties, and which
    characteristic each message travels on."""
    if not s.service_uuid:
        return []
    names = list(s.characteristics)
    out = ["/* GATT (racket = peripheral). UUID128 lists are little-endian bytes, e.g. for BLE_UUID128_INIT(). */",
           f'#define TB_GATT_SERVICE_UUID "{s.service_uuid}"',
           f"#define TB_GATT_SERVICE_UUID128 {uuid128_le(s.service_uuid)}",
           "#define TB_GATT_PROP_READ 0x01u", "#define TB_GATT_PROP_WRITE 0x02u", "#define TB_GATT_PROP_NOTIFY 0x04u"]
    for n in names:
        c = s.characteristics[n]
        props = " | ".join(f"TB_GATT_PROP_{p.upper()}" for p in c["properties"])
        out += [f'#define TB_GATT_{n.upper()}_UUID "{c["uuid"]}"',
                f"#define TB_GATT_{n.upper()}_UUID128 {uuid128_le(c['uuid'])}",
                f"#define TB_GATT_{n.upper()}_PROPS ({props})"]
    out += ["typedef enum {", *[f"    TB_CHAR_{n.upper()} = {i}," for i, n in enumerate(names)],
            f"    TB_CHAR_COUNT = {len(names)}", "} tb_char_t;",
            "/* The characteristic a message id travels on; TB_CHAR_COUNT for an unknown id. */",
            "static inline tb_char_t tb_msg_characteristic(uint8_t id)", "{", "    switch (id) {",
            *[f"    case 0x{m.id:02x}: return TB_CHAR_{m.characteristic.upper()};" for m in s.messages],
            "    default: return TB_CHAR_COUNT;", "    }", "}", ""]
    return out


def emit(s: Schema) -> dict[str, str]:
    """Return {relative path: file text} for protocol/generated/c."""
    g = _C(s)
    banner = (f"/* GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml\n"
              f" * schema sha256 {s.sha256}\n * Regenerate with `make protocol`. */")
    g.h += [banner, "#ifndef TB_PROTO_H", "#define TB_PROTO_H", "",
            "#include <stdbool.h>", "#include <stddef.h>", "#include <stdint.h>", "",
            f"#define TB_PROTO_MAJOR {s.major}", f"#define TB_PROTO_MINOR {s.minor}",
            f'#define TB_PROTO_SCHEMA_SHA256 "{s.sha256}"', f"#define TB_PROTO_MTU_PAYLOAD {s.mtu_payload}u", "",
            "typedef enum {", *[f"    TB_{n} = {v}, /* {d} */" for n, v, d in ERRORS], "} tb_err_t;", "",
            "/* Returns the message id of an encoded message, or TB_ERR_SHORT. */",
            "int tb_peek_id(const uint8_t *buf, size_t len);", ""]
    for e in s.enums:
        n = snake(e.name)
        g.h += ["typedef enum {", *[f"    TB_{n.upper()}_{k.upper()} = {v}," for k, v in e.values],
                f"}} tb_{n}_t;",
                f"static inline bool tb_{n}_valid(uint32_t v)",
                "{ switch (v) { " + " ".join(f"case {v}:" for _, v in e.values) +
                " return true; default: return false; } }", ""]
    head_c = [banner, '#include "tb_proto/tb_proto.h"', "", "#include <string.h>", "",
              "typedef struct { uint8_t *b; size_t cap; size_t n; int err; } wr_t;",
              "typedef struct { const uint8_t *b; size_t len; size_t n; } rd_t;", "",
              "static void put_le(wr_t *w, uint64_t v, size_t k)", "{",
              "    if (w->err != TB_OK) return;", "    if (w->cap - w->n < k) { w->err = TB_ERR_CAP; return; }",
              "    for (size_t i = 0; i < k; i++) w->b[w->n++] = (uint8_t)(v >> (8u * i));", "}", "",
              "static int get_le(rd_t *r, uint64_t *v, size_t k)", "{",
              "    uint64_t x = 0;", "    if (r->len - r->n < k) return TB_ERR_SHORT;",
              "    for (size_t i = 0; i < k; i++) x |= (uint64_t)r->b[r->n++] << (8u * i);",
              "    *v = x;", "    return TB_OK;", "}", ""]
    for st in s.structs:
        g.struct(st)
    for m in s.messages:
        g.message(m)
    g.h += _gatt(s)
    if s.handshake:
        n, major = snake(s.handshake["message"]), s.handshake["major_field"]
        g.h += ["/* P-8: TB_OK when the peer's status reports our protocol major, else TB_ERR_VERSION. */",
                f"static inline int tb_check_compatible(const tb_{n}_t *peer)",
                f"{{ return peer->{major} == TB_PROTO_MAJOR ? TB_OK : TB_ERR_VERSION; }}", ""]
    g.h += ["#endif /* TB_PROTO_H */", ""]
    peek = ["int tb_peek_id(const uint8_t *buf, size_t len)", "{",
            "    return len < 1 ? TB_ERR_SHORT : (int)buf[0];", "}", ""]
    source = head_c + g.prim_helpers() + [""] + peek + g.c
    return {"include/tb_proto/tb_proto.h": "\n".join(g.h), "src/tb_proto.c": "\n".join(source)}
