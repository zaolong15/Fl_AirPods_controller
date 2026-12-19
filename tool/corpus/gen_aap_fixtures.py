#!/usr/bin/env python3
"""Deterministic corpus generator for the AAP protocol golden fixtures (M1-M3).

It builds edge-case and seeded-random inputs, executes them against the real
legacy Kotlin implementation through tool/legacy_harness, and writes
test/fixtures/aap/aap_core.json (inputs + expected outputs).

Requires the harness distribution to be built first:
    gradle -p tool/legacy_harness installDist
Usage:
    python tool/corpus/gen_aap_fixtures.py [--java <java.exe>] [--out <fixture.json>]
"""

from __future__ import annotations

import argparse
import json
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HARNESS_LIB = ROOT / "tool/legacy_harness/build/install/legacy-harness/lib"
OUT_DEFAULT = ROOT / "test/fixtures/aap/aap_core.json"


def find_java() -> str:
    candidates = [
        os.environ.get("JAVA_EXE"),
        r"D:/Program Files/Java/jdk-22/bin/java.exe",
        shutil.which("java"),
    ]
    for c in candidates:
        if c and Path(c.replace("\\", "/")).exists():
            return c
    raise SystemExit("java executable not found; pass --java")


# ---------- byte / protobuf helpers ----------

def u8(*hex_tokens: str) -> list[int]:
    out: list[int] = []
    for t in hex_tokens:
        out.extend(int(x, 16) for x in t.split())
    return out


def varint_u(v: int) -> list[int]:
    v &= (1 << 64) - 1
    out: list[int] = []
    while True:
        b = v & 0x7F
        v >>= 7
        if v:
            out.append(b | 0x80)
        else:
            out.append(b)
            return out


def key(num: int, wire: int) -> list[int]:
    return varint_u((num << 3) | wire)


def pb_varint(num: int, v: int) -> list[int]:
    return key(num, 0) + varint_u(v)


def pb_fixed32(num: int, v: int) -> list[int]:
    return key(num, 5) + list(struct.pack("<I", v & 0xFFFFFFFF))


def pb_fixed64(num: int, v: int) -> list[int]:
    return key(num, 1) + list(struct.pack("<Q", v & 0xFFFFFFFFFFFFFFFF))


def pb_bytes(num: int, data: list[int]) -> list[int]:
    return key(num, 2) + varint_u(len(data)) + list(data)


def f32_bits(x: float) -> int:
    raw = struct.unpack("<I", struct.pack("<f", x))[0]
    return raw - (1 << 32) if raw >= (1 << 31) else raw


def f_varint(num: int, v: int) -> dict:
    return {"number": num, "value": {"type": "varint", "value": str(v)}}


def f_fixed32(num: int, bits: int) -> dict:
    return {"number": num, "value": {"type": "fixed32", "value": bits}}


def f_fixed64(num: int, v: int) -> dict:
    return {"number": num, "value": {"type": "fixed64", "value": str(v)}}


def f_bytes(num: int, data: list[int]) -> dict:
    return {"number": num, "value": {"type": "bytes", "value": data}}


def head_frame(start: int, payload: list[int]) -> list[int]:
    header = u8("04 00 04 00 17 00")
    if start < 6:
        raise ValueError("start < 6")
    return header + [0] * (start - 6) + payload


def parse_ctx_frame(op: int, payload: list[int]) -> list[int]:
    return [4, 0, 4, 0, op & 0xFF, (op >> 8) & 0xFF] + payload


def aap_cmd_noise(mode: str) -> list[int]:
    return parse_ctx_frame(0x09, [0x0D, {"OFF": 1, "ANC": 2, "TRANSPARENCY": 3, "ADAPTIVE": 4}[mode], 0, 0, 0])


def aap_cmd_conv(on: bool) -> list[int]:
    return parse_ctx_frame(0x09, [0x28, 1 if on else 2, 0, 0, 0])


def aap_cmd_adaptive(level: int) -> list[int]:
    return parse_ctx_frame(0x09, [0x2E, level & 0xFF, 0, 0, 0])


def aap_cmd_ctl_pkt(cid: int, values: list[int]) -> list[int]:
    out = parse_ctx_frame(0x09, [cid, 0, 0, 0, 0])
    for i, v in enumerate(values[:4]):
        out[7 + i] = v & 0xFF
    return out


def aap_cmd_custom_eq(on: bool, low: int, mid: int, high: int) -> list[int]:
    return parse_ctx_frame(0x63, [0x05, 0x00, 0x01, 2 if on else 1, max(0, min(100, low)), max(0, min(100, mid)), max(0, min(100, high))])


def aap_cmd_rename(name: str) -> list[int]:
    raw = name.encode("utf-8")[:200]
    return [4, 0, 4, 0, 0x1A, 0, 1, len(raw) & 0xFF, 0] + list(raw)


# ---------- corpus construction ----------

def build_cases() -> list[dict]:
    cases: list[dict] = []

    def add(cid: str, command: str, inp: dict, prefs: dict | None = None) -> None:
        case = {"id": cid, "command": command, "input": inp}
        if prefs is not None:
            case["prefs"] = prefs
        cases.append(case)

    # ----- proto.readAll edge cases -----
    add("proto/empty", "proto.readAll", {"bytes": []})
    add("proto/single-zero", "proto.readAll", {"bytes": [0]})
    add("proto/truncated-key-cont", "proto.readAll", {"bytes": [0x80]})
    add("proto/truncated-value", "proto.readAll", {"bytes": [0x08]})
    add("proto/truncated-varint", "proto.readAll", {"bytes": [0x08, 0x80]})
    for v in [0, 1, 127, 128, 300, 2**31 - 1, 2**32, 2**63 - 1, -1, -(2**63)]:
        add(f"proto/varint-{v}", "proto.readAll", {"bytes": pb_varint(1, v)})
    # 10th byte carries extra high bits: legacy masks silently.
    add("proto/varint-10byte-highbits", "proto.readAll", {"bytes": [0x08] + [0x80] * 9 + [0x7F]})
    # 10th byte still has continuation bit -> consumed then null -> partial list.
    add("proto/varint-10byte-continued", "proto.readAll", {"bytes": pb_varint(1, 5) + [0x10] + [0x80] * 10})
    add("proto/fixed32", "proto.readAll", {"bytes": pb_fixed32(2, 0x12345678)})
    add("proto/fixed32-neg", "proto.readAll", {"bytes": pb_fixed32(2, 0xFFFFFFFF)})
    add("proto/fixed32-truncated", "proto.readAll", {"bytes": pb_fixed32(2, 1)[:6]})
    add("proto/fixed64", "proto.readAll", {"bytes": pb_fixed64(3, 0x0123456789ABCDEF)})
    add("proto/fixed64-neg", "proto.readAll", {"bytes": pb_fixed64(3, -2)})
    add("proto/fixed64-truncated", "proto.readAll", {"bytes": pb_fixed64(3, 1)[:10]})
    add("proto/bytes-empty", "proto.readAll", {"bytes": pb_bytes(4, [])})
    add("proto/bytes", "proto.readAll", {"bytes": pb_bytes(4, [1, 2, 3])})
    add("proto/bytes-truncated", "proto.readAll", {"bytes": pb_bytes(4, [1, 2, 3])[:-1]})
    add("proto/bytes-len-huge", "proto.readAll", {"bytes": [0x22] + varint_u((1 << 63) - 1)})
    add("proto/bytes-len-neg", "proto.readAll", {"bytes": [0x22] + [0xFF] * 9 + [0x01]})
    add("proto/field0", "proto.readAll", {"bytes": [0x00, 0x01, 0x08, 0x05]})
    add("proto/field-huge-int-trunc", "proto.readAll", {"bytes": [0xFF] * 9 + [0x01], "pos": 0})
    for wire in [3, 4, 6, 7]:
        add(f"proto/unknown-wire-{wire}", "proto.readAll", {"bytes": [0x08, 0x01, (1 << 3) | wire, 0x00, 0x08, 0x02]})
    add("proto/partial-then-bad", "proto.readAll", {"bytes": pb_varint(1, 7) + pb_varint(2, 9) + [0x18, 0x80]})
    add("proto/pos-mid", "proto.readAll", {"bytes": pb_varint(1, 1) + pb_varint(2, 2), "pos": 2})
    add("proto/pos-eq-end", "proto.readAll", {"bytes": pb_varint(1, 1), "pos": 2, "end": 2})
    add("proto/end-clips-field", "proto.readAll", {"bytes": pb_varint(1, 300), "pos": 0, "end": 2})
    multi = pb_varint(1, 1) + pb_fixed32(2, 0) + pb_bytes(3, [9]) + pb_fixed64(4, 42)
    add("proto/multi", "proto.readAll", {"bytes": multi})
    rng = random.Random(20261218)
    for i in range(120):
        n = rng.randint(0, 32)
        data = [rng.randint(0, 255) for _ in range(n)]
        add(f"proto/fuzz-{i:03d}", "proto.readAll", {"bytes": data})
    for i in range(40):
        prefix = pb_varint(rng.randint(1, 20), rng.randint(-1000, 1000))
        n = rng.randint(0, 24)
        data = prefix + [rng.randint(0, 255) for _ in range(n)]
        add(f"proto/fuzz-after-valid-{i:03d}", "proto.readAll", {"bytes": data})

    # ----- HeadCodec.FieldMap / numbers / decode / describe / calibrate -----
    parse_texts = [
        "1,2,3,4,5",
        " 1 , 2 ,3,4,5 ",
        "1,,2,3,4,5",
        "1,2,3,4,x,5",
        "1,2,3,4",
        "1,2,3,4,5,6",
        "",
        " , , , ",
        "+1,-2,3,4,5",
        "2147483647,1,2,3,4",
        "2147483648,1,2,3,4",
        "-2147483648,-2147483649,3,4,5",
        "1,2,3,4,9999999999",
        "0x1,2,3,4,5",
        "1\t,2,3,4,5",
        "1,2,3,4,5,",
        ",1,2,3,4,5",
        "-0,+0,3,4,5",
    ]
    for i, text in enumerate(parse_texts):
        add(f"head/parse-map-{i:02d}", "head.parseMap", {"text": text})
    for i, m in enumerate([
        {"o1": 1, "o2": 2, "o3": 3, "ax": 4, "ay": 5},
        {"o1": -1, "o2": 0, "o3": 2147483647, "ax": -2147483648, "ay": 99},
        {"o1": 0, "o2": 0, "o3": 0, "ax": 0, "ay": 0},
    ]):
        add(f"head/encode-map-{i}", "head.encodeMap", {"map": m})

    float_vals = [
        0.0, -0.0, 1.0, -1.5, 0.0005, -0.0005, 0.0015, -0.0015,
        0.5, -0.5, 99.999, -99.999, 100.0, 99999.0, 99999.99,
        100000.0, -100000.0, 100001.0, 1000000.0, 3.4028235e38,
        float("nan"), float("inf"), float("-inf"), 1e-40, -1e-40,
    ]
    numbers_fields = [
        f_varint(1, 10),
        f_fixed32(2, f32_bits(1.5)),
        f_fixed64(3, 1234567890123),
        f_bytes(4, [1, 2, 3]),
        f_varint(5, -5),
        f_varint(1, 99),  # duplicate field number: last value wins, first position kept
        f_fixed32(6, 0x7FC00000),  # NaN bits
        f_fixed32(7, 0x7F800000),  # +Inf
        f_fixed32(8, 0xFF800000),  # -Inf
        f_fixed32(9, 0x80000000),  # -0.0
    ]
    add("head/numbers-mixed", "head.numbers", {"fields": numbers_fields})
    for i, x in enumerate(float_vals):
        add(f"head/numbers-f32-{i:02d}", "head.numbers", {"fields": [f_fixed32(1, f32_bits(x))]})

    # describe
    add("head/describe-empty", "head.describe", {"fields": []})
    add("head/describe-all", "head.describe", {"fields": numbers_fields})

    # decode: positional fallback (no map configured)
    add("head/decode-3-varint", "head.decode", {"fields": [f_varint(1, 1), f_varint(2, 2), f_varint(3, 3)]})
    add("head/decode-2-varint", "head.decode", {"fields": [f_varint(1, 1), f_varint(2, 2)]})
    add("head/decode-3-with-bytes", "head.decode", {"fields": [f_varint(1, 1), f_bytes(2, [1]), f_bytes(3, [2]), f_varint(4, 3)]})
    add("head/decode-5-varint", "head.decode", {"fields": [f_varint(10, 1), f_varint(20, 2), f_varint(30, 3), f_varint(40, 4), f_varint(50, 5)]})
    add("head/decode-empty", "head.decode", {"fields": []})
    add("head/decode-nan-fields", "head.decode", {"fields": numbers_fields[:5]})
    f32_decode = [f_fixed32(1, f32_bits(0.0005)), f_fixed32(2, f32_bits(-0.0005)), f_fixed32(3, f32_bits(100000.0))]
    add("head/decode-rounding", "head.decode", {"fields": f32_decode})
    f32_decode2 = [f_fixed32(1, f32_bits(99999.99)), f_fixed32(2, f32_bits(-99999.99)), f_fixed32(3, f32_bits(1.0005)),
                   f_fixed32(4, f32_bits(-1.0005)), f_fixed32(5, f32_bits(0.0004999))]
    add("head/decode-rounding2", "head.decode", {"fields": f32_decode2})
    f32_decode3 = [f_varint(1, 200000), f_varint(2, -200000), f_fixed32(3, 0x7FC00000), f_fixed32(4, 0x7F800000), f_fixed32(5, 0x80000000)]
    add("head/decode-clamp", "head.decode", {"fields": f32_decode3})

    # decode with explicit map argument
    map5 = {"o1": 10, "o2": 20, "o3": 30, "ax": 40, "ay": 50}
    fields_m5 = [f_varint(10, 1), f_varint(20, 2), f_varint(30, 3), f_varint(40, 4), f_varint(50, 5)]
    add("head/decode-map-exact", "head.decode", {"fields": fields_m5, "map": map5})
    add("head/decode-map-missing-all", "head.decode", {"fields": fields_m5, "map": {"o1": 99, "o2": 98, "o3": 97, "ax": 96, "ay": 95}})
    fields_partial = [f_varint(10, 1), f_varint(20, 2), f_varint(30, 3), f_varint(40, 4)]
    add("head/decode-map-missing-ay", "head.decode", {"fields": fields_partial, "map": map5})
    fields_partial2 = [f_varint(20, 2), f_varint(30, 3), f_varint(50, 5)]
    add("head/decode-map-missing-o1", "head.decode", {"fields": fields_partial2, "map": map5})
    fields_partial3 = [f_varint(10, 1), f_varint(20, 2), f_varint(30, 3)]
    add("head/decode-map-only-3", "head.decode", {"fields": fields_partial3, "map": map5})
    add("head/decode-explicit-null-map", "head.decode", {"fields": fields_m5, "map": None})
    add("head/decode-stored-map", "head.decode", {"fields": fields_m5}, prefs={"head_map": "10,20,30,40,50"})
    add("head/decode-stored-map-partial", "head.decode", {"fields": fields_partial2}, prefs={"head_map": "10,20,30,40,50"})
    add("head/decode-stored-bad-map", "head.decode", {"fields": fields_m5}, prefs={"head_map": "bad"})
    add("head/decode-map-bytes-field", "head.decode", {
        "fields": [f_varint(1, 1), f_varint(2, 2), f_bytes(3, [9, 9]), f_varint(4, 4)],
        "map": {"o1": 1, "o2": 2, "o3": 3, "ax": 4, "ay": 4},
    })

    # calibrate / loadMap
    add("head/calibrate-3", "head.calibrate", {"fields": [f_varint(7, 1), f_varint(8, 2), f_varint(9, 3)]})
    add("head/calibrate-5", "head.calibrate", {"fields": fields_m5})
    add("head/calibrate-dup", "head.calibrate", {"fields": [f_varint(7, 1), f_varint(8, 2), f_varint(9, 3), f_varint(7, 4)]})
    add("head/calibrate-with-bytes", "head.calibrate", {"fields": [f_bytes(1, [1, 2]), f_varint(2, 1), f_varint(3, 2), f_varint(4, 3)]})
    add("head/calibrate-2", "head.calibrate", {"fields": [f_varint(1, 1), f_varint(2, 2)]}, prefs={"head_map": "9,9,9,9,9"})
    add("head/load-map-empty", "head.loadMap", {})
    add("head/load-map-valid", "head.loadMap", {}, prefs={"head_map": "1,2,3,4,5"})
    add("head/load-map-invalid", "head.loadMap", {}, prefs={"head_map": "1,,x,4,5,6"})

    # ----- Aap constants & command builders -----
    add("aap/constants", "aap.constants", {})
    for mode in ["OFF", "ANC", "TRANSPARENCY", "ADAPTIVE"]:
        add(f"aap/cmd-noise-{mode}", "aap.command", {"kind": "setNoiseMode", "mode": mode})
    for on in [True, False]:
        add(f"aap/cmd-conv-{on}", "aap.command", {"kind": "setConversationAwareness", "on": on})
    for level in [-100, -1, 0, 1, 50, 99, 100, 101, 1000]:
        add(f"aap/cmd-adaptive-{level}", "aap.command", {"kind": "setAdaptiveLevel", "level": level})
    rename_names = [
        "", "a", "AirPods", "中文名字", "  spaced  ", "é" * 100,
        "a" * 199, "a" * 200, "a" * 201, "a" * 199 + "中", "中" * 67,
        "x" * 199 + "\u00e9", "emoji 😀" * 20,
    ]
    for i, name in enumerate(rename_names):
        add(f"aap/cmd-rename-{i:02d}", "aap.command", {"kind": "rename", "name": name})
    for i, values in enumerate([[], [1], [1, 2], [1, 2, 3], [1, 2, 3, 4], [1, 2, 3, 4, 5], [-1, 255, 256, 511]]):
        add(f"aap/cmd-ctlPkt-{i}", "aap.command", {"kind": "ctlPkt", "id": 0x33, "values": values})
    for on in [True, False]:
        add(f"aap/cmd-onOff-{on}", "aap.command", {"kind": "ctlOnOff", "id": 0x37, "on": on})
    for i, (on, lo, mi, hi) in enumerate([
        (True, 0, 50, 100), (False, 100, 0, 50), (True, -5, 150, 255), (True, 101, 99, 100),
    ]):
        add(f"aap/cmd-customEq-{i}", "aap.command", {"kind": "ctlCustomEq", "on": on, "low": lo, "mid": mi, "high": hi})

    # hex / unhex
    add("aap/hex-all", "aap.hex", {"bytes": list(range(256))})
    add("aap/hex-empty", "aap.hex", {"bytes": []})
    unhex_texts = [
        "", "  ", "04 00 04 00", "0x1A", "1 2 3 4 5", "100", "-1", "+1A", "ff", "FF",
        "04\t00\n04\r00", "  04  00  ", "GG 01", "01 GG 02", "-0", "+0", "7f 80",
        "1e 2E", "--1", "  \t\n ",
    ]
    for i, text in enumerate(unhex_texts):
        add(f"aap/unhex-{i:02d}", "aap.unhex", {"text": text})

    # parseHeadFields
    head_payload = pb_varint(1, 10) + pb_varint(2, -20) + pb_fixed32(3, f32_bits(1.5)) + pb_varint(4, 7)
    add("aap/parseHeadFields-start6", "aap.parseHeadFields", {"text": "04 00 04 00 17 00 " + " ".join(f"{b:02X}" for b in head_payload)})
    add("aap/parseHeadFields-start8", "aap.parseHeadFields", {"text": " ".join(f"{b:02X}" for b in head_frame(8, head_payload))})
    add("aap/parseHeadFields-start12", "aap.parseHeadFields", {"text": " ".join(f"{b:02X}" for b in head_frame(12, head_payload))})
    add("aap/parseHeadFields-only-2", "aap.parseHeadFields", {"text": "04 00 04 00 17 00 " + " ".join(f"{b:02X}" for b in pb_varint(1, 1) + pb_varint(2, 2))})
    add("aap/parseHeadFields-bytes-only", "aap.parseHeadFields", {"text": "04 00 04 00 17 00 " + " ".join(f"{b:02X}" for b in pb_bytes(1, [1]) + pb_bytes(2, [2]) + pb_bytes(3, [3]))})
    add("aap/parseHeadFields-short", "aap.parseHeadFields", {"text": "04 00"})
    add("aap/parseHeadFields-garbage", "aap.parseHeadFields", {"text": "GG HH"})
    add("aap/parseHeadFields-high-token", "aap.parseHeadFields", {
        "text": "04 00 04 00 17 00 100 08 01 10 02 18 03 00 00 00 00 00 00 00 00 00"
    })

    # ----- aap.parse: short/invalid frames -----
    for i, data in enumerate([[], [4], [4, 0, 4, 0, 9], [4, 0, 4, 0, 9, 0]]):
        add(f"aap/parse-short-{i}", "aap.parse", {"bytes": data})
    add("aap/parse-bad-header", "aap.parse", {"bytes": [5, 0, 4, 0, 9, 0, 13, 2, 0, 0, 0]})
    add("aap/parse-bad-header-long", "aap.parse", {"bytes": [1, 2, 3, 4, 5, 6] + list(range(60))})
    add("aap/parse-unknown-op-small", "aap.parse", {"bytes": parse_ctx_frame(0x0099, [1, 2, 3])})
    add("aap/parse-unknown-op-long", "aap.parse", {"bytes": parse_ctx_frame(0x0099, list(range(60)))})
    add("aap/parse-op-0001", "aap.parse", {"bytes": parse_ctx_frame(0x0001, [1, 2, 3])})
    add("aap/parse-op-000D", "aap.parse", {"bytes": parse_ctx_frame(0x000D, [1, 2, 3])})
    add("aap/parse-op-001A", "aap.parse", {"bytes": parse_ctx_frame(0x001A, [1, 2, 3])})
    add("aap/parse-op-00FF", "aap.parse", {"bytes": parse_ctx_frame(0x00FF, [1, 2])})

    # 0x0004 battery
    add("aap/battery-short6", "aap.parse", {"bytes": parse_ctx_frame(0x0004, [])})
    add("aap/battery-count0", "aap.parse", {"bytes": parse_ctx_frame(0x0004, [0])})
    add("aap/battery-count0-extra", "aap.parse", {"bytes": parse_ctx_frame(0x0004, [0, 1, 2, 3, 4, 5])})
    batt_entries = {
        "all3": [3, 0x04, 0, 80, 2, 0, 0x02, 1, 55, 1, 0, 0x08, 2, 100, 4, 0],
        "unknown-part": [2, 0x01, 1, 50, 1, 0, 0x04, 2, 60, 2, 0],
        "dup-part": [2, 0x04, 2, 10, 1, 0, 0x04, 3, 20, 4, 0],
        "clamp-level": [3, 0x04, 0, 250, 2, 0, 0x02, 0, 101, 1, 0, 0x08, 0, 255, 0, 0],
        "unknown-charge": [1, 0x08, 9, 33, 9, 0],
        "truncated-entry": [2, 0x04, 0, 80, 2, 0, 0x02, 1],
        "truncated-4bytes": [1, 0x04, 0, 80, 2],
        "count65535": [2, 0x04, 0, 80, 2, 0, 0x02, 0, 70, 1, 0],
        "count-larger-than-entries": [5, 0x04, 0, 80, 2, 0, 0x02, 0, 70, 1, 0, 0x08, 0, 90, 2, 0],
    }
    for name, payload in batt_entries.items():
        add(f"aap/battery-{name}", "aap.parse", {"bytes": parse_ctx_frame(0x0004, payload)})
        add(f"aap/battery-{name}-junk-tail", "aap.parse", {"bytes": parse_ctx_frame(0x0004, payload + [0xAA, 0xBB, 0xCC])})

    # 0x0006 ear
    add("aap/ear-short7", "aap.parse", {"bytes": parse_ctx_frame(0x0006, [0])})
    for i, (a, b) in enumerate([(0, 0), (0, 1), (1, 2), (2, 0), (3, 4), (255, 1)]):
        add(f"aap/ear-{i}", "aap.parse", {"bytes": parse_ctx_frame(0x0006, [a, b])})
    add("aap/ear-extra", "aap.parse", {"bytes": parse_ctx_frame(0x0006, [0, 2, 9, 9])})

    # 0x004B CaLevel
    add("aap/calevel-short9", "aap.parse", {"bytes": parse_ctx_frame(0x004B, [0, 0, 0])})
    for i, payload in enumerate([[0, 0, 0, 0], [0, 0, 0, 1], [0, 0, 0, 2], [0, 0, 0, 3], [0, 0, 0, 8], [0, 0, 0, 255], [9, 8, 7, 6, 5]]):
        add(f"aap/calevel-{i}", "aap.parse", {"bytes": parse_ctx_frame(0x004B, payload)})

    # 0x0009 control
    add("aap/ctl-short-7", "aap.parse", {"bytes": parse_ctx_frame(0x0009, [0x0D])})
    add("aap/ctl-7bytes-id0", "aap.parse", {"bytes": parse_ctx_frame(0x0009, [0x0D, 0x02])[:7]})
    for i, v in enumerate([0, 1, 2, 3, 4, 5, 255]):
        add(f"aap/ctl-noise-{i}", "aap.parse", {"bytes": aap_cmd_noise_raw(v)})
    for i, v in enumerate([0, 1, 2, 255]):
        add(f"aap/ctl-conv-{i}", "aap.parse", {"bytes": parse_ctx_frame(0x0009, [0x28, v, 0, 0, 0])})
    for i, v in enumerate([0, 50, 100, 101, 255]):
        add(f"aap/ctl-adaptive-{i}", "aap.parse", {"bytes": parse_ctx_frame(0x0009, [0x2E, v, 0, 0, 0])})
    for cid in [0x16, 0x30, 0x37, 0x38]:
        add(f"aap/ctl-single-{cid:02x}", "aap.parse", {"bytes": aap_cmd_ctl_pkt(cid, [0x01, 0x09, 0x08])})
    add("aap/ctl-single-16-zero", "aap.parse", {"bytes": aap_cmd_ctl_pkt(0x16, [0])})
    add("aap/ctl-assist-full", "aap.parse", {"bytes": aap_cmd_ctl_pkt(0x33, [10, 20, 30, 0])})
    add("aap/ctl-assist-short", "aap.parse", {"bytes": parse_ctx_frame(0x0009, [0x33, 7])})
    add("aap/ctl-assist-missing-mid", "aap.parse", {"bytes": parse_ctx_frame(0x0009, [0x33, 7, 8])})
    add("aap/ctl-unknown-39", "aap.parse", {"bytes": aap_cmd_ctl_pkt(0x39, [1, 2, 3, 4])})
    add("aap/ctl-unknown-00", "aap.parse", {"bytes": aap_cmd_ctl_pkt(0x00, [1])})
    add("aap/ctl-unknown-ff", "aap.parse", {"bytes": aap_cmd_ctl_pkt(0xFF, [])})
    add("aap/ctl-extra-bytes", "aap.parse", {"bytes": parse_ctx_frame(0x0009, [0x0D, 2, 0, 0, 0, 9, 9, 9])})

    # 0x0063 custom eq
    add("aap/eq-short12", "aap.parse", {"bytes": parse_ctx_frame(0x0063, [0x05, 0, 1, 2, 10, 20, 30])})
    for i, (state, lo, mi, hi) in enumerate([
        (1, 0, 50, 100), (2, 0, 50, 100), (0, 10, 20, 30), (255, 101, 250, 99), (2, 100, 100, 100),
    ]):
        add(f"aap/eq-{i}", "aap.parse", {"bytes": parse_ctx_frame(0x0063, [0x05, 0, 1, state, lo, mi, hi])})
    add("aap/eq-extra", "aap.parse", {"bytes": parse_ctx_frame(0x0063, [0x05, 0, 1, 2, 10, 20, 30, 99, 99])})

    # 0x001D meta
    def meta_frame(payload: list[int]) -> list[int]:
        return parse_ctx_frame(0x001D, payload)

    meta_payloads = {
        "standard": list(b"AirPods Pro\x00A2084\x00Apple\x00H2XYZ\x007A305\x00"),
        "5-strings": list(b"Name123\x00ModelX\x00Maker\x00Serial\x00Fw1\x00Ignored\x00"),
        "empty-strings": list(b"Name\x00\x00\x00\x00\x00"),
        "4-short-first": list(b"abc\x00defg\x00"),
        "run3-then-run4": list(b"abc\x00abcd\x00efgh\x00"),
        "run4-not-nul": list(b"abcdXefgh\x00Tail\x00"),
        "no-nul": list(b"abcdefgh"),
        "tail-no-nul": list(b"Name\x00Model\x00tail"),
        "tail-nonascii": list(b"Name\x00Model\x00") + list("中文".encode("utf-8")),
        "utf8-invalid": list(b"Name\x00A\xff\xfeB\x00Model\x00"),
        "utf8-truncated": list(b"Name\x00A\xe4\xb8\x00Model\x00"),
        "printable-until-end": list(b"Name\x00") + list(b"tailprintable"),
        "junk-prefix": [0xFF, 0x00, 0x01] + list(b"Dev1\x00M1\x00"),
        "chinese-name": list("我的耳机".encode("utf-8")) + [0] + list(b"Model\x00"),
        "chinese-then-ascii": list("我的耳机".encode("utf-8")) + [0] + list(b"Model1\x00"),
        "nil-inside": [0x00] * 10,
    }
    for name, payload in meta_payloads.items():
        add(f"aap/meta-{name}", "aap.parse", {"bytes": meta_frame(payload)})
    add("aap/meta-short6", "aap.parse", {"bytes": meta_frame([])})

    # 0x0017 head
    hpayload = pb_varint(1, 1000) + pb_varint(2, -2000) + pb_fixed32(3, f32_bits(12.5)) + pb_varint(4, 3) + pb_varint(5, -4)
    for start in [6, 8, 10, 12]:
        add(f"aap/head-start{start}", "aap.parse", {"bytes": head_frame(start, hpayload)})
    add("aap/head-start8-junk2", "aap.parse", {"bytes": head_frame(8, hpayload)})
    add("aap/head-all-starts-fail", "aap.parse", {"bytes": parse_ctx_frame(0x0017, [0xFF, 0xFF])})
    add("aap/head-2-numeric-2-bytes", "aap.parse", {"bytes": head_frame(6, pb_varint(1, 1) + pb_varint(2, 2) + pb_bytes(3, [9]) + pb_bytes(4, [9]))})
    add("aap/head-3-fields-with-bytes-start6-vs-8", "aap.parse", {
        "bytes": head_frame(8, pb_varint(1, 5) + pb_varint(2, 6) + pb_varint(3, 7))
    })
    # Start 6 parses a synthetic valid field stream out of the padding; ensure behavior is captured.
    add("aap/head-stored-map", "aap.parse", {"bytes": head_frame(6, hpayload)}, prefs={"head_map": "1,2,3,4,5"})
    add("aap/head-stored-map-missing", "aap.parse", {"bytes": head_frame(6, hpayload)}, prefs={"head_map": "9,8,7,6,5"})
    add("aap/head-long-raw", "aap.parse", {"bytes": head_frame(6, [0xFF] * 20)})
    add("aap/head-short6", "aap.parse", {"bytes": parse_ctx_frame(0x0017, [])})
    add("aap/head-prehdr-junk", "aap.parse", {"bytes": head_frame(6, pb_varint(1, 0) + pb_varint(2, 0) + pb_varint(3, 0))})

    # invalid UTF-8 / random parse fuzz
    rng2 = random.Random(424242)
    for i in range(150):
        n = rng2.randint(6, 64)
        data = [4, 0, 4, 0, rng2.choice([0x04, 0x06, 0x09, 0x17, 0x1D, 0x4B, 0x63, 0x99,
                                          rng2.randint(0, 255)]), 0] + [rng2.randint(0, 255) for _ in range(n - 6)]
        add(f"aap/parse-fuzz-{i:03d}", "aap.parse", {"bytes": data})
    # random raw frames with arbitrary header
    for i in range(60):
        n = rng2.randint(0, 40)
        data = [rng2.randint(0, 255) for _ in range(n)]
        add(f"aap/parse-rawfuzz-{i:03d}", "aap.parse", {"bytes": data})

    # parseAll
    p_noise = aap_cmd_noise("ANC")
    p_conv = aap_cmd_conv(True)
    p_batt = parse_ctx_frame(0x0004, batt_entries["all3"])
    p_eq = aap_cmd_custom_eq(True, 10, 20, 30)
    add("aap/parseAll-empty", "aap.parseAll", {"bytes": []})
    add("aap/parseAll-short5", "aap.parseAll", {"bytes": [4, 0, 4, 0, 9]})
    add("aap/parseAll-single", "aap.parseAll", {"bytes": p_batt})
    add("aap/parseAll-two", "aap.parseAll", {"bytes": p_noise + p_batt})
    add("aap/parseAll-three", "aap.parseAll", {"bytes": p_noise + p_batt + p_conv})
    add("aap/parseAll-four", "aap.parseAll", {"bytes": p_noise + p_batt + p_conv + p_eq})
    add("aap/parseAll-trailing-3-bytes", "aap.parseAll", {"bytes": p_noise + [1, 2, 3]})
    add("aap/parseAll-trailing-6-bytes", "aap.parseAll", {"bytes": p_noise + [1, 2, 3, 4, 5, 6]})
    add("aap/parseAll-leading-junk", "aap.parseAll", {"bytes": [1, 2, 3, 4, 5, 6, 7] + p_noise})
    add("aap/parseAll-leading-junk2", "aap.parseAll", {"bytes": [4, 0, 9, 0, 9, 0] + p_noise})
    add("aap/parseAll-embedded-header", "aap.parseAll", {
        "bytes": parse_ctx_frame(0x0099, [1, 2] + p_noise + [9, 9])
    })
    add("aap/parseAll-embedded-header-at-start2", "aap.parseAll", {"bytes": p_noise + p_noise})
    add("aap/parseAll-unknown-known-ops", "aap.parseAll", {
        "bytes": parse_ctx_frame(0x0001, [0]) + parse_ctx_frame(0x000F, [1, 2, 3, 4]) + parse_ctx_frame(0x0028, [1]) + parse_ctx_frame(0x002E, [50])
    })
    add("aap/parseAll-null-packet-dropped", "aap.parseAll", {"bytes": parse_ctx_frame(0x0006, [0]) + parse_ctx_frame(0x0004, [0])})
    add("aap/parseAll-null-between-valid", "aap.parseAll", {"bytes": p_noise + parse_ctx_frame(0x0006, [0]) + p_conv})
    add("aap/parseAll-head-with-prefs", "aap.parseAll", {"bytes": p_noise + head_frame(6, hpayload)}, prefs={"head_map": "1,2,3,4,5"})
    for i in range(60):
        parts = []
        for _ in range(rng2.randint(1, 4)):
            choice = rng2.randint(0, 5)
            if choice == 0:
                parts += p_noise
            elif choice == 1:
                parts += p_batt
            elif choice == 2:
                parts += p_conv
            elif choice == 3:
                parts += p_eq
            elif choice == 4:
                parts += head_frame(6, hpayload)
            else:
                parts += [rng2.randint(0, 255) for _ in range(rng2.randint(1, 8))]
        add(f"aap/parseAll-fuzz-{i:03d}", "aap.parseAll", {"bytes": parts})

    return cases


def aap_cmd_noise_raw(v: int) -> list[int]:
    return parse_ctx_frame(0x0009, [0x0D, v, 0, 0, 0])


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--java", default=None)
    ap.add_argument("--out", default=str(OUT_DEFAULT))
    args = ap.parse_args()
    java = args.java or find_java()

    cases = build_cases()
    ids = [c["id"] for c in cases]
    if len(ids) != len(set(ids)):
        dupes = sorted({x for x in ids if ids.count(x) > 1})
        raise SystemExit(f"duplicate case ids: {dupes}")

    lib_dir = HARNESS_LIB
    if not lib_dir.exists() or not any(lib_dir.glob("*.jar")):
        raise SystemExit(f"harness not built: {lib_dir} missing (run: gradle -p tool/legacy_harness installDist)")

    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as fh:
        json.dump({"cases": cases}, fh, ensure_ascii=False)
        tmp_path = fh.name

    try:
        proc = subprocess.run(
            [java, "-Dfile.encoding=UTF-8", "-cp", str(lib_dir / "*"), "app.podsbridge.harness.MainKt", "--cases", tmp_path],
            capture_output=True, text=True, encoding="utf-8",
        )
        if proc.returncode != 0:
            sys.stderr.write(proc.stderr)
            raise SystemExit(f"harness failed with exit code {proc.returncode}")
        results = json.loads(proc.stdout)["results"]
    finally:
        Path(tmp_path).unlink(missing_ok=True)

    if len(results) != len(cases):
        raise SystemExit(f"result count mismatch: {len(results)} vs {len(cases)}")
    by_id = {r["id"]: r for r in results}

    fixture_cases = []
    failed = 0
    for c in cases:
        r = by_id[c["id"]]
        expected = {k: v for k, v in r.items() if k != "id"}
        if not expected.get("ok", False):
            failed += 1
        item = dict(c)
        item["expected"] = expected
        fixture_cases.append(item)
    if failed:
        print(f"warning: {failed} case(s) returned ok=false (captured as expected errors)", file=sys.stderr)

    fixture = {
        "schema": 1,
        "module": "aap_core",
        "description": "M1 ProtoReader + M2 HeadCodec + M3 AAP protocol golden cases captured from legacy Kotlin via tool/legacy_harness.",
        "legacySources": [
            "legacy/app/src/main/java/app/podsbridge/Prefs.kt",
            "legacy/app/src/main/java/app/podsbridge/aap/Proto.kt",
            "legacy/app/src/main/java/app/podsbridge/aap/HeadCodec.kt",
            "legacy/app/src/main/java/app/podsbridge/aap/Aap.kt",
            "legacy/app/src/main/java/app/podsbridge/aap/AapCtl.kt",
            "legacy/app/src/main/java/app/podsbridge/aap/Transport.kt",
        ],
        "cases": fixture_cases,
    }
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(fixture, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"wrote {len(fixture_cases)} cases to {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
