#!/usr/bin/env python3
"""Deterministic corpus generator for the M4-M7 golden fixtures.

Builds edge-case and seeded-random scenarios, executes them against the read-only
legacy Kotlin implementation through tool/legacy_harness, and writes:
    test/fixtures/gestures/gestures.json   (M4 Gestures)
    test/fixtures/effects/effects.json     (M5 audio/Effects)
    test/fixtures/ble/ble.json             (M6 ble/BleBattery)
    test/fixtures/media/media.json         (M7 media/MediaStore + NowPlaying)

Requires the harness distribution to be built first:
    gradle -p tool/legacy_harness installDist
Usage:
    python tool/corpus/gen_core_fixtures.py [--java <java.exe>] [--module gestures|effects|ble|media] [--out-dir <dir>]
"""

from __future__ import annotations

import argparse
import json
import os
import random
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HARNESS_LIB = ROOT / "tool/legacy_harness/build/install/legacy-harness/lib"
OUT_DIR_DEFAULT = ROOT / "test/fixtures"

PRESET_NAMES = [
    "平直", "低音增强", "低音人声", "人声清晰", "播客", "明亮", "舒缓",
    "流行", "摇滚", "电子", "古典", "爵士", "游戏", "夜间",
]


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


# ---------- small constructors ----------

def sample(o1: int = 0, o2: int = 0, o3: int = 0, ax: int = 0, ay: int = 0) -> dict:
    return {"o1": o1, "o2": o2, "o3": o3, "ax": ax, "ay": ay}


def feed(now: int, o1: int = 0, o2: int = 0, o3: int = 0, ax: int = 0, ay: int = 0) -> dict:
    return {"op": "feed", "now": now, "sample": sample(o1, o2, o3, ax, ay)}


def start_learn(kind: str, now: int = 0) -> dict:
    return {"op": "startLearn", "kind": kind, "now": now}


def set_profile(which: str, axis: int, thr: int) -> dict:
    return {"op": "setProfile", "which": which, "axis": axis, "thr": thr}


def ble_data(
    hi: int = 0,
    lo: int = 0,
    case: int = 0,
    flip: bool = True,
    chg_l: bool = False,
    chg_r: bool = False,
    chg_case: bool = False,
    *,
    d0: int = 0x07,
    size: int = 27,
    d5_other: int = 0,
    chg_extra: int = 0,
    pad_byte: int = 0,
) -> list[int]:
    """Build a 27-byte Apple 0x004C 0x07 BLE battery packet (or a deliberately malformed one)."""
    d5 = (d5_other & ~0x20) | (0x00 if flip else 0x20)
    if flip:
        chg = (2 if chg_l else 0) | (1 if chg_r else 0)
    else:
        chg = (1 if chg_l else 0) | (2 if chg_r else 0)
    chg |= (4 if chg_case else 0) | (chg_extra & 0x08)
    d7 = ((chg & 0x0F) << 4) | (case & 0x0F)
    data = [d0 & 0xFF, 0, 0, 0, 0, d5 & 0xFF, ((hi & 0x0F) << 4) | (lo & 0x0F), d7]
    if size <= len(data):
        return data[:size] if size >= 0 else []
    return data + [pad_byte] * (size - len(data))


# ---------- Gestures (M4) ----------

def build_gestures() -> list[dict]:
    cases: list[dict] = []

    def add(cid: str, steps: list[dict], prefs: dict | None = None) -> None:
        c = {"id": f"gestures/{cid}", "command": "gestures.scenario", "input": {"steps": steps}}
        if prefs is not None:
            c["prefs"] = prefs
        cases.append(c)

    # load / prefs edge cases
    add("load-empty", [{"op": "load"}])
    add("load-nod-axis0-thr10", [{"op": "load"}], {"g_nod_axis": 0, "g_nod_thr": 10})
    add("load-shake-axis2-default-thr", [{"op": "load"}], {"g_shake_axis": 2})
    add("load-negative-axis-and-thr", [{"op": "load"}], {"g_nod_axis": -1, "g_nod_thr": 5, "g_shake_axis": 1, "g_shake_thr": -3})
    add("load-overwrites-setprofile", [set_profile("nod", 1, 20), {"op": "load"}], {"g_nod_axis": 2, "g_nod_thr": 7})
    add("load-both-profiles", [{"op": "load"}], {"g_nod_axis": 0, "g_nod_thr": 4, "g_shake_axis": 2, "g_shake_thr": 9})

    # learning success / thresholds
    add("learn-nod-basic", [start_learn("nod", 0), feed(0), feed(1500, 5), feed(3000, 10, 1)])
    add("learn-shake-basic", [start_learn("shake", 100), feed(100), feed(3100, 0, 0, -9)])
    add("learn-fail-amplitude-3", [start_learn("nod", 0), feed(0), feed(3000, 3)])
    add("learn-min-amplitude-4-thr2", [start_learn("nod", 0), feed(0), feed(3000, 4)])
    add("learn-amplitude-5-thr2", [start_learn("nod", 0), feed(0), feed(3000, 5)])
    add("learn-amplitude-6-thr3", [start_learn("nod", 0), feed(0), feed(3000, 6)])
    add("learn-amplitude-7-thr3", [start_learn("nod", 0), feed(0), feed(3000, 7)])
    add("learn-amplitude-8-thr4", [start_learn("nod", 0), feed(0), feed(3000, 8)])
    add("learn-negative-values-axis1", [start_learn("nod", 0), feed(0), feed(3000, 0, -10, 5)])
    add("learn-exclude-other-axis-fail", [{"op": "load"}, start_learn("nod", 0), feed(0), feed(3000, 100, 3, 2)],
        {"g_shake_axis": 0, "g_shake_thr": 10})
    add("learn-exclude-other-only-motion-fail", [{"op": "load"}, start_learn("nod", 0), feed(0), feed(3000, 10)],
        {"g_shake_axis": 0, "g_shake_thr": 10})
    add("learn-exclude-other-axis-success", [{"op": "load"}, start_learn("nod", 0), feed(0), feed(3000, 50, 10, 5)],
        {"g_shake_axis": 0, "g_shake_thr": 10})
    add("learn-tie-axes-picks-lowest", [start_learn("nod", 0), feed(0), feed(3000, 10, 10, 0)])
    add("learn-tie-after-exclude", [{"op": "load"}, start_learn("nod", 0), feed(0), feed(3000, 50, 10, 10)],
        {"g_shake_axis": 0, "g_shake_thr": 10})
    add("learn-tie-axis1-axis2", [start_learn("nod", 0), feed(0), feed(3000, 2, 10, 10)])
    add("learn-shake-excludes-nod", [{"op": "load"}, start_learn("shake", 0), feed(0), feed(3000, 10, 0, 50)],
        {"g_nod_axis": 2, "g_nod_thr": 10})
    add("learn-timing-2999-still-learning", [start_learn("nod", 100), feed(100), feed(3099, 10)])
    add("learn-timing-3000-finishes", [start_learn("nod", 100), feed(100), feed(3100, 10)])
    add("learn-first-feed-after-deadline", [start_learn("nod", 0), feed(5000, 10)])
    add("learn-restart-resets-extrema", [start_learn("nod", 0), feed(0, 100), start_learn("shake", 10),
                                         feed(10), feed(3010, 20)])
    add("learn-multi-feed-extrema", [start_learn("nod", 0), feed(0, 0, 5, 0), feed(1000, 8, 0, 2),
                                     feed(2000, -2, 7, 0), feed(3000)])
    add("learn-ax-ay-ignored", [start_learn("nod", 0), feed(0, 0, 0, 0, 999, -999),
                                feed(3000, 10, 0, 0, -500, 500)])

    # feed windows / matching
    add("feed-no-profile", [feed(0, 10), feed(10, 0), feed(20, 10), feed(30, 0)])
    add("feed-match-nod-axis0", [set_profile("nod", 0, 10), feed(0), feed(10, 10), feed(20), feed(30, 10)])
    add("feed-match-shake-axis2", [set_profile("shake", 2, 8), feed(0),
                                   feed(10, 0, 0, -8), feed(20), feed(30, 0, 0, -8)])
    add("feed-p2p-below-thr", [set_profile("nod", 0, 10), feed(0), feed(10, 9), feed(20), feed(30, 9)])
    add("feed-p2p-equal-thr", [set_profile("nod", 0, 10), feed(0), feed(10, 10), feed(20), feed(30, 10)])
    add("feed-reversal-threshold-rounding", [set_profile("nod", 0, 5), feed(0), feed(10, 5),
                                             feed(20, 3), feed(30, 5)])
    add("feed-reversal-threshold-thr1", [set_profile("nod", 0, 1), feed(0, 0), feed(10, 1),
                                         feed(20, 0), feed(30, 1)])
    add("feed-reversal-dip-too-small", [set_profile("nod", 0, 10), feed(0), feed(10, 10),
                                        feed(20, 6), feed(30, 10), feed(40, 6)])
    add("feed-window-expiry-prune", [set_profile("nod", 0, 10), feed(0, 10), feed(100), feed(200, 10),
                                     feed(1501)])
    add("feed-window-boundary-1500-retained", [set_profile("nod", 0, 10), feed(0, 10), feed(100),
                                               feed(200, 10), feed(1500)])
    add("feed-nonmonotonic-time", [set_profile("nod", 0, 10), feed(100), feed(50, 10), feed(0), feed(-10, 10)])
    add("feed-ax-ay-ignored", [set_profile("nod", 0, 10), feed(0, 0, 0, 0, 1000, -1000),
                               feed(10, 10, 0, 0, -1000, 1000), feed(20, 0, 0, 0, 500, 500),
                               feed(30, 10, 0, 0, -500, -500)])
    add("feed-match-axis1", [set_profile("nod", 1, 6), feed(0), feed(10, 0, 6), feed(20), feed(30, 0, 6)])

    # cooldown
    add("cooldown-block-and-accumulate", [
        set_profile("nod", 0, 10), feed(0), feed(100, 10), feed(200), feed(300, 10),
        feed(1000), feed(1100, 10), feed(1200), feed(2299, 10), feed(2300),
    ])
    add("cooldown-exact-boundary", [
        set_profile("nod", 0, 10), feed(0), feed(100, 10), feed(200), feed(300, 10),
        feed(1300), feed(1400, 10), feed(1500), feed(2300, 10),
    ])

    # cross-axis suppression and nod-before-shake
    add("cross-axis-suppression-equal-0.7", [
        set_profile("nod", 0, 10), set_profile("shake", 1, 10),
        feed(0), feed(10, 10, 7), feed(20, 0, 0), feed(30, 10, 7),
    ])
    add("cross-axis-below-0.7-allows-nod", [
        set_profile("nod", 0, 10), set_profile("shake", 1, 10),
        feed(0), feed(10, 10, 6), feed(20, 0, 0), feed(30, 10, 6),
    ])
    add("cross-axis-same-axis-no-suppression", [
        set_profile("nod", 0, 10), set_profile("shake", 0, 50),
        feed(0), feed(10, 10), feed(20), feed(30, 10),
    ])
    add("shake-triggers-when-nod-not-matching", [
        set_profile("nod", 0, 100), set_profile("shake", 1, 5),
        feed(0), feed(10, 10, 10), feed(20), feed(30, 10, 10),
    ])
    add("nod-before-shake-same-axis", [
        set_profile("nod", 0, 10), set_profile("shake", 0, 5),
        feed(0), feed(10, 10), feed(20), feed(30, 10),
    ])
    add("nod-shake-cross-axis-suppresses-shake", [
        set_profile("nod", 0, 10), set_profile("shake", 1, 5),
        feed(0), feed(10, 10, 10), feed(20), feed(30, 10, 10),
    ])

    # clear / persistence
    add("clear-after-learn", [start_learn("nod", 0), feed(0), feed(3000, 10), {"op": "clear"}])
    add("clear-leaves-learning", [start_learn("shake", 0), feed(0), {"op": "clear"}, feed(3000, 0, 0, 10)])
    add("clear-then-feed", [set_profile("nod", 0, 10), {"op": "clear"}, feed(0), feed(10, 10), feed(20), feed(30, 10)])
    add("clear-then-load", [{"op": "load"}, {"op": "clear"}, {"op": "load"}],
        {"g_nod_axis": 0, "g_nod_thr": 5, "g_shake_axis": 2, "g_shake_thr": 8})
    add("clear-then-setprofile", [{"op": "clear"}, set_profile("shake", 1, 7), feed(0), feed(10, 0, 7),
                                  feed(20), feed(30, 0, 7)])
    add("load-persist-after-learn", [{"op": "load"}, start_learn("nod", 0), feed(0), feed(3000, 12), {"op": "load"}])

    # seeded random scenarios
    rng = random.Random(20261219)
    for idx in range(8):
        prefs = None
        if rng.random() < 0.5:
            prefs = {}
            if rng.random() < 0.7:
                prefs["g_nod_axis"] = rng.choice([-1, 0, 1, 2])
                prefs["g_nod_thr"] = rng.randint(1, 15)
            if rng.random() < 0.7:
                prefs["g_shake_axis"] = rng.choice([-1, 0, 1, 2])
                prefs["g_shake_thr"] = rng.randint(1, 15)
        steps: list[dict] = []
        now = 0
        if prefs and rng.random() < 0.8:
            steps.append({"op": "load"})
        for _ in range(rng.randint(5, 12)):
            r = rng.random()
            if r < 0.16:
                steps.append(start_learn(rng.choice(["nod", "shake"]), now))
            elif r < 0.68:
                steps.append(feed(now, rng.randint(-12, 12), rng.randint(-12, 12), rng.randint(-12, 12),
                                  rng.randint(-3, 3), rng.randint(-3, 3)))
            elif r < 0.78:
                steps.append({"op": "clear"})
            elif r < 0.88:
                steps.append(set_profile(rng.choice(["nod", "shake"]), rng.randint(0, 2), rng.randint(1, 12)))
            else:
                steps.append({"op": "load"})
            now += rng.choice([0, 50, 100, 250, 500, 800, 1200, 1600, 2100])
        add(f"random-{idx:02d}", steps, prefs)

    return cases


# ---------- Effects (M5) ----------

def fx_step(op: str, **kw) -> dict:
    return {"op": op, **kw}


def build_effects() -> list[dict]:
    cases: list[dict] = []

    def add(cid: str, steps: list[dict], prefs: dict | None = None, fake: dict | None = None) -> None:
        inp: dict = {"steps": steps}
        if fake is not None:
            inp["fake"] = fake
        c = {"id": f"effects/{cid}", "command": "effects.scenario", "input": inp}
        if prefs is not None:
            c["prefs"] = prefs
        cases.append(c)

    # load / probe
    add("load-defaults", [fx_step("load")])
    add("load-prefs", [fx_step("load")],
        {"fx_on": True, "fx_bass": 300, "fx_virt": -100, "fx_preset": "摇滚", "fx_bands": "1,2,3,4,5"})
    add("load-partial-prefs", [fx_step("load")], {"fx_on": True})
    add("load-wrong-types-ignored", [fx_step("load")], {"fx_on": "yes", "fx_bass": "200", "fx_preset": 7})
    add("load-unknown-preset", [fx_step("load")], {"fx_preset": "不存在"})

    add("probe-default", [fx_step("probe")])
    add("probe-custom-3bands", [fx_step("probe")],
        fake={"numberOfBands": 3, "centerFreqs": [100, 1000, 10000]})
    add("probe-custom-range", [fx_step("probe")],
        fake={"minLevel": -300, "maxLevel": 200, "centerFreqs": [60, 230, 910, 3600, 14000]})
    add("probe-eq-fails", [fx_step("probe")], fake={"eqFails": True})
    add("probe-eq-fails-saved-bands-ignored", [fx_step("probe")],
        {"fx_bands": "100,200,300,400,500"}, fake={"eqFails": True})
    add("probe-saved-bands-match", [fx_step("probe")], {"fx_bands": "100,-200,300,0,50"})
    add("probe-saved-bands-length-mismatch", [fx_step("probe")], {"fx_bands": "1,2,3,4"})
    add("probe-saved-bands-invalid-token", [fx_step("probe")], {"fx_bands": "1,x,3,4,5"})
    add("probe-saved-bands-empty-segments", [fx_step("probe")], {"fx_bands": ",1,,2,"})
    add("probe-saved-bands-whitespace", [fx_step("probe")], {"fx_bands": " 1,2,3,4,5"})
    add("probe-zero-bands-empty-saved-matches", [fx_step("probe")],
        {"fx_bands": ""}, fake={"numberOfBands": 0})
    add("probe-zero-bands-saved-nonempty", [fx_step("probe")],
        {"fx_bands": "0"}, fake={"numberOfBands": 0})
    add("probe-saved-bands-match-3bands", [fx_step("probe")],
        {"fx_bands": "10,20,30"}, fake={"numberOfBands": 3, "centerFreqs": [60, 910, 14000]})
    add("probe-idempotent", [fx_step("probe"), fx_step("probe")])
    add("probe-empty-manufacturer-range", [fx_step("probe")],
        fake={"minLevel": -32768, "maxLevel": 32767, "numberOfBands": 2, "centerFreqs": [20, 20000]})

    # presets
    add("preset-before-probe", [fx_step("setPreset", name="低音增强")])
    add("preset-unknown-ignored", [fx_step("probe"), fx_step("setPreset", name="不存在")])
    for name in PRESET_NAMES:
        add(f"preset-{name}", [fx_step("probe"), fx_step("setPreset", name=name)])

    custom_freqs = [30, 60, 100, 230, 500, 910, 2000, 3600, 8000, 14000, 20000]
    add("interp-custom-11bands-positive", [fx_step("probe"), fx_step("setPreset", name="低音增强")],
        fake={"numberOfBands": 11, "centerFreqs": custom_freqs})
    add("interp-custom-11bands-negative", [fx_step("probe"), fx_step("setPreset", name="夜间")],
        fake={"numberOfBands": 11, "centerFreqs": custom_freqs})
    add("interp-clamp-range", [fx_step("probe"), fx_step("setPreset", name="摇滚")],
        fake={"minLevel": -100, "maxLevel": 100})
    add("interp-edge-freqs", [fx_step("probe"), fx_step("setPreset", name="低音人声")],
        fake={"numberOfBands": 5, "centerFreqs": [0, 59, 60, 61, 50000]})
    add("interp-custom-range-negtive-values", [fx_step("probe"), fx_step("setPreset", name="人声清晰")],
        fake={"minLevel": -50, "maxLevel": 50})

    # band edits
    add("band-edit-in-range", [fx_step("probe"), fx_step("setBand", index=0, mb=500),
                               fx_step("setBand", index=2, mb=-700)])
    add("band-edit-out-of-range-index", [fx_step("probe"), fx_step("setBand", index=-1, mb=100),
                                         fx_step("setBand", index=5, mb=200)])
    add("band-edit-out-of-range-then-valid", [fx_step("probe"), fx_step("setBand", index=9, mb=100),
                                              fx_step("setBand", index=1, mb=333)])
    add("band-edit-before-probe", [fx_step("setBand", index=0, mb=100)])
    add("band-edit-clamped-only-on-device", [fx_step("probe"), fx_step("attach", session=1),
                                             fx_step("setBand", index=0, mb=9999),
                                             fx_step("setBand", index=1, mb=-9999)])
    add("band-edit-custom-range-clamp", [fx_step("probe"), fx_step("attach", session=0),
                                         fx_step("setBand", index=0, mb=-900), fx_step("setBand", index=1, mb=900)],
        fake={"minLevel": -400, "maxLevel": 600})
    add("band-edit-preset-becomes-custom", [fx_step("probe"), fx_step("setPreset", name="古典"),
                                            fx_step("setBand", index=3, mb=42)])

    # bass / virtualizer / attach / release
    add("bass-virt-before-attach", [fx_step("probe"), fx_step("setBass", value=250),
                                    fx_step("setVirt", value=400)])
    add("attach-session-5", [fx_step("probe"), fx_step("setBass", value=250), fx_step("setVirt", value=400),
                             fx_step("attach", session=5)])
    add("attach-global-session-0", [fx_step("probe"), fx_step("attach", session=0)])
    add("attach-duplicate-session", [fx_step("probe"), fx_step("attach", session=1),
                                     fx_step("attach", session=1)])
    add("attach-all-fail-global", [fx_step("probe"), fx_step("attach", session=0)],
        fake={"eqFails": True, "bassFails": True, "virtFails": True})
    add("attach-all-fail-nonzero", [fx_step("attach", session=7)],
        fake={"eqFails": True, "bassFails": True, "virtFails": True})
    add("attach-eq-fails-only", [fx_step("attach", session=1)], fake={"eqFails": True})
    add("attach-eq-fails-global", [fx_step("attach", session=0), fx_step("setEnabled", on=True)],
        fake={"eqFails": True})
    add("attach-bass-fails-only", [fx_step("attach", session=0)], fake={"bassFails": True})
    add("attach-virt-fails-only", [fx_step("attach", session=0)], fake={"virtFails": True})
    add("attach-multiple-sessions", [fx_step("probe"), fx_step("attach", session=0),
                                     fx_step("attach", session=1), fx_step("attach", session=2)])
    add("release-existing-keeps-global-flag", [fx_step("probe"), fx_step("attach", session=0),
                                               fx_step("attach", session=2), fx_step("release", session=0)])
    add("release-missing-session", [fx_step("attach", session=1), fx_step("release", session=9)])
    add("release-twice", [fx_step("attach", session=1), fx_step("release", session=1),
                          fx_step("release", session=1)])
    add("attach-strength-unsupported", [fx_step("probe"), fx_step("setBass", value=300),
                                        fx_step("setVirt", value=300), fx_step("setEnabled", on=True)],
        fake={"bassSupported": False, "virtSupported": False})
    add("attach-bass-strength-false-only", [fx_step("probe"), fx_step("setBass", value=300),
                                            fx_step("attach", session=0)], fake={"bassSupported": False})
    add("bass-zero-disables-on-device", [fx_step("probe"), fx_step("attach", session=0),
                                         fx_step("setBass", value=0), fx_step("setVirt", value=10)])
    add("setEnabled-no-chains-true", [fx_step("probe"), fx_step("setBass", value=100),
                                      fx_step("setEnabled", on=True)])
    add("setEnabled-no-chains-false", [fx_step("probe"), fx_step("setEnabled", on=False)])
    add("setEnabled-existing-global", [fx_step("probe"), fx_step("attach", session=0),
                                       fx_step("setEnabled", on=True)])
    add("setEnabled-load-enabled-then-attach", [fx_step("load"), fx_step("attach", session=0)],
        {"fx_on": True, "fx_bass": 50, "fx_virt": 60, "fx_preset": "流行"})

    # register / round trip
    add("register-disabled", [fx_step("register")])
    add("register-load-enabled", [fx_step("load"), fx_step("register")], {"fx_on": True})
    add("register-enabled-after-probe", [fx_step("load"), fx_step("probe"), fx_step("register")],
        {"fx_on": True})
    add("register-eq-fails-enabled", [fx_step("load"), fx_step("register")],
        {"fx_on": True}, fake={"eqFails": True})
    add("register-all-fails-enabled", [fx_step("load"), fx_step("register")],
        {"fx_on": True}, fake={"eqFails": True, "bassFails": True, "virtFails": True})
    add("register-custom-preset-bands", [fx_step("load"), fx_step("register")],
        {"fx_on": True, "fx_bass": 100, "fx_virt": 50, "fx_preset": "摇滚", "fx_bands": "100,200,300,400,500"})
    add("saved-bands-match-with-load", [fx_step("load"), fx_step("probe")],
        {"fx_bands": "100,200,300,400,500", "fx_preset": "古典"})
    add("save-load-roundtrip", [fx_step("probe"), fx_step("setPreset", name="摇滚"),
                                fx_step("setBand", index=0, mb=-250), fx_step("setBass", value=120),
                                fx_step("setVirt", value=80), fx_step("setEnabled", on=False),
                                fx_step("load")])
    add("preset-overwrites-saved-bands", [fx_step("load"), fx_step("probe"), fx_step("setPreset", name="古典")],
        {"fx_bands": "100,200,300,400,500"})
    add("release-then-setEnabled-reattaches", [fx_step("probe"), fx_step("attach", session=0),
                                               fx_step("release", session=0), fx_step("setEnabled", on=True)])

    # seeded random scenarios
    rng = random.Random(20261220)
    for idx in range(8):
        fake = {
            "eqFails": rng.random() < 0.12,
            "bassFails": rng.random() < 0.12,
            "virtFails": rng.random() < 0.12,
            "numberOfBands": (n := rng.randint(3, 7)),
            "centerFreqs": sorted(rng.sample([20, 60, 120, 230, 500, 910, 1800, 3600, 7000, 14000, 20000], n)),
            "minLevel": rng.choice([-1500, -1000, -600]),
            "maxLevel": rng.choice([600, 1000, 1500]),
            "bassSupported": rng.random() < 0.8,
            "virtSupported": rng.random() < 0.8,
        }
        prefs = None
        if rng.random() < 0.5:
            prefs = {
                "fx_on": rng.random() < 0.5,
                "fx_bass": rng.randint(-100, 500),
                "fx_virt": rng.randint(-100, 500),
                "fx_preset": rng.choice(PRESET_NAMES + ["未知"]),
            }
            if rng.random() < 0.5:
                prefs["fx_bands"] = ",".join(str(rng.randint(-2000, 2000)) for _ in range(rng.randint(2, 7)))
        steps: list[dict] = []
        for _ in range(rng.randint(5, 10)):
            r = rng.random()
            if r < 0.1:
                steps.append(fx_step("load"))
            elif r < 0.2:
                steps.append(fx_step("probe"))
            elif r < 0.32:
                steps.append(fx_step("setEnabled", on=rng.random() < 0.5))
            elif r < 0.44:
                steps.append(fx_step("setPreset", name=rng.choice(PRESET_NAMES + ["不存在"])))
            elif r < 0.56:
                steps.append(fx_step("setBand", index=rng.randint(-1, 7), mb=rng.randint(-2000, 2000)))
            elif r < 0.65:
                steps.append(fx_step("setBass", value=rng.randint(-50, 800)))
            elif r < 0.74:
                steps.append(fx_step("setVirt", value=rng.randint(-50, 800)))
            elif r < 0.87:
                steps.append(fx_step("attach", session=rng.randint(0, 3)))
            elif r < 0.94:
                steps.append(fx_step("release", session=rng.randint(0, 3)))
            else:
                steps.append(fx_step("register"))
        add(f"random-{idx:02d}", steps, prefs, fake)

    return cases


# ---------- BLE (M6) ----------

def build_ble() -> list[dict]:
    cases: list[dict] = []

    def add(cid: str, steps: list[dict], fake: dict | None = None) -> None:
        inp: dict = {"steps": steps}
        if fake is not None:
            inp["fake"] = fake
        cases.append({"id": f"ble/{cid}", "command": "ble.scenario", "input": inp})

    def result(data, rssi: int, manufacturer_id: int | None = None) -> dict:
        s: dict = {"op": "result", "data": data, "rssi": rssi}
        if manufacturer_id is not None:
            s["manufacturerId"] = manufacturer_id
        return s

    start = {"op": "start"}
    stop = {"op": "stop"}

    add("valid-packet", [start, result(ble_data(7, 5, 3, True, True, True, True), -60)])
    add("flip-true", [start, result(ble_data(7, 5, 3, True, True, False, True), -60)])
    add("flip-false", [start, result(ble_data(7, 5, 3, False, True, False, True), -60)])

    for flip in (True, False):
        steps = [start]
        for mask in range(8):
            steps.append(result(ble_data(2, 8, 4, flip, bool(mask & 1), bool(mask & 2), bool(mask & 4)), -60))
        add(f"charge-combos-flip-{'true' if flip else 'false'}", steps)

    steps = [start]
    for n in range(16):
        steps.append(result(ble_data(n, 10 - (n % 11), 5, True), -60))
    add("level-nibbles-left-0-15", steps)

    steps = [start]
    for n in range(16):
        steps.append(result(ble_data(5, n, n, True), -60))
    add("level-nibbles-right-case-0-15", steps)

    for size in (0, 1, 8, 26, 28, 54):
        add(f"size-{size}-ignored", [start, result(ble_data(7, 5, 3, True, True, True, True, size=size), -60)])
    add("size-27-padding-nonzero", [start, result(ble_data(7, 5, 3, True, True, True, True, pad_byte=0xAA), -60)])

    for d0 in (0x00, 0x06, 0x08, 0x87, 0xFF):
        add(f"d0-{d0:02x}-ignored", [start, result(ble_data(7, 5, 3, True, True, True, True, d0=d0), -60)])

    add("missing-manufacturer-data", [start, result(None, -60)])
    for mid in (0, 75, 77, 0x4C00):
        add(f"manufacturer-id-{mid}-ignored", [start, result(ble_data(7, 5, 3), -60, manufacturer_id=mid)])

    for rssi in (-75, -76, -74, 0, 127, -100):
        add(f"rssi-{rssi}", [start, result(ble_data(7, 5, 3), rssi)])

    add("d5-other-bits-ignored-flip-true", [start, result(ble_data(7, 5, 3, True, d5_other=0xDF), -60)])
    add("d5-other-bits-ignored-flip-false", [start, result(ble_data(7, 5, 3, False, d5_other=0xDF), -60)])
    add("d7-charge-extra-bit-ignored", [start, result(ble_data(7, 5, 3, True, True, False, True, chg_extra=8), -60)])

    add("dedup-stronger-drops-weaker", [
        start,
        result(ble_data(1, 2, 3, True), -60),
        result(ble_data(4, 5, 6, True), -70),
        result(ble_data(7, 8, 9, True), -50),
    ])
    add("dedup-equal-rssi-overwrites", [
        start,
        result(ble_data(1, 2, 3, True), -60),
        result(ble_data(4, 5, 6, True), -60),
    ])
    add("dedup-age-1000-still-drops", [
        start, result(ble_data(1, 2, 3, True), -60), {"op": "ageBle", "deltaMs": 1000},
        result(ble_data(4, 5, 6, True), -70),
    ])
    add("dedup-age-5000-accepts-weaker", [
        start, result(ble_data(1, 2, 3, True), -60), {"op": "ageBle", "deltaMs": 5000},
        result(ble_data(4, 5, 6, True), -70),
    ])
    add("dedup-age-0-drops", [
        start, result(ble_data(1, 2, 3, True), -60), {"op": "ageBle", "deltaMs": 0},
        result(ble_data(4, 5, 6, True), -70),
    ])
    add("dedup-age-negative-drops", [
        start, result(ble_data(1, 2, 3, True), -60), {"op": "ageBle", "deltaMs": -1000},
        result(ble_data(4, 5, 6, True), -70),
    ])
    add("dedup-age-10000-accepts-weaker", [
        start, result(ble_data(1, 2, 3, True), -60), {"op": "ageBle", "deltaMs": 10000},
        result(ble_data(4, 5, 6, True), -70),
    ])
    add("dedup-age-without-reading", [start, {"op": "ageBle", "deltaMs": 5000},
                                      result(ble_data(1, 2, 3, True), -60)])
    add("dedup-age-stronger-still-accepted", [
        start, result(ble_data(1, 2, 3, True), -60), {"op": "ageBle", "deltaMs": 1000},
        result(ble_data(4, 5, 6, True), -50),
    ])

    add("start-idempotent", [start, result(ble_data(1, 2, 3, True), -60), start,
                             result(ble_data(4, 5, 6, True), -50)])
    add("stop-before-start", [stop])
    add("stop-then-result-ignored-then-restart", [
        start, result(ble_data(1, 2, 3, True), -60), stop, result(ble_data(4, 5, 6, True), -50),
        start, result(ble_data(7, 8, 9, True), -40),
    ])
    add("stop-twice", [start, stop, stop])
    add("start-failure-logs-and-retries", [start, start])
    cases[-1]["input"]["fake"] = {"startFails": True}
    add("start-failure-then-recover", [
        start, {"op": "startFail", "on": False}, start, result(ble_data(1, 2, 3, True), -60),
    ])
    cases[-1]["input"]["fake"] = {"startFails": True}
    add("stop-scan-fail", [
        start, {"op": "stopScanFail"}, stop, result(ble_data(1, 2, 3, True), -60),
    ])
    add("stop-scan-fail-then-restart", [
        start, {"op": "stopScanFail"}, stop, start, result(ble_data(1, 2, 3, True), -60),
    ])
    add("on-scan-failed-keeps-callback", [
        start, {"op": "failed", "code": 3}, start, result(ble_data(1, 2, 3, True), -60),
    ])
    add("on-scan-failed-multiple-codes", [
        start, {"op": "failed", "code": 0}, {"op": "failed", "code": 133}, {"op": "failed", "code": 255},
    ])
    add("on-scan-failed-before-start", [{"op": "failed", "code": 1}])
    add("on-scan-failed-then-stop", [start, {"op": "failed", "code": 2}, stop])
    add("result-without-start", [result(ble_data(1, 2, 3, True), -60)])

    # seeded random scenarios
    rng = random.Random(20261221)
    for idx in range(10):
        fake = None
        if rng.random() < 0.2:
            fake = {"startFails": True}
        steps: list[dict] = []
        for _ in range(rng.randint(5, 10)):
            r = rng.random()
            if r < 0.22:
                steps.append({"op": "start"})
            elif r < 0.32:
                steps.append({"op": "stop"})
            elif r < 0.76:
                kind = rng.random()
                if kind < 0.65:
                    data = ble_data(
                        rng.randint(0, 15), rng.randint(0, 15), rng.randint(0, 15),
                        rng.random() < 0.5, rng.random() < 0.5, rng.random() < 0.5, rng.random() < 0.5,
                    )
                elif kind < 0.78:
                    data = ble_data(rng.randint(0, 15), rng.randint(0, 15), 1, size=rng.choice([8, 26, 28]))
                elif kind < 0.88:
                    data = ble_data(3, 4, 5, d0=rng.choice([0x00, 0x06, 0x08]))
                else:
                    data = None
                mid = rng.choice([0x004C, 0x004C, 0x004C, 76, 77])
                steps.append(result(data, rng.choice([-80, -76, -75, -70, -60, -50, 0]), manufacturer_id=mid))
            elif r < 0.9:
                steps.append({"op": "ageBle", "deltaMs": rng.choice([0, 1000, 5000, 10000, -1000])})
            else:
                steps.append({"op": "failed", "code": rng.randint(0, 255)})
        add(f"random-{idx:02d}", steps, fake)

    return cases


# ---------- Media (M7) ----------

def np_fields(**kw) -> dict:
    return kw


def build_media() -> list[dict]:
    cases: list[dict] = []

    def add_eval(cid: str, now_playing: dict, now: int, queries: list[dict]) -> None:
        cases.append({
            "id": f"media/eval-{cid}",
            "command": "media.eval",
            "input": {"nowPlaying": now_playing, "now": now, "queries": queries},
        })

    def add_scenario(cid: str, steps: list[dict]) -> None:
        cases.append({
            "id": f"media/scenario-{cid}",
            "command": "media.scenario",
            "input": {"steps": steps},
        })

    def pos(now: int) -> dict:
        return {"op": "positionAt", "now": now}

    has = {"op": "hasMedia"}

    add_eval("defaults", {}, 0, [has, pos(0)])
    add_eval("title-only", {"title": "Song", "playing": False, "positionMs": 123, "updatedAt": 0,
                            "speed": 1.0, "durationMs": 0, "source": "app"}, 999999, [has, pos(999999)])
    add_eval("art-only", {"title": "", "artist": "", "hasArt": True, "playing": False,
                          "positionMs": 5, "updatedAt": 0, "speed": 1.0, "durationMs": 0}, 100, [has, pos(100)])
    add_eval("artist-source-no-media", {"title": "", "artist": "Artist", "hasArt": False, "source": "com.x"},
             0, [has, pos(0)])
    add_eval("title-space", {"title": " "}, 0, [has])
    add_eval("paused-clamps", {"title": "T", "playing": False, "positionMs": -500, "durationMs": 1000},
             0, [pos(0)])
    add_eval("paused-clamps-high", {"title": "T", "playing": False, "positionMs": 1500, "durationMs": 1000},
             0, [pos(0)])
    add_eval("paused-negative-duration-negative-pos",
             {"title": "T", "playing": False, "positionMs": -500, "durationMs": -5}, 0, [pos(0)])
    add_eval("paused-duration-zero", {"title": "T", "playing": False, "positionMs": 5000, "durationMs": 0},
             0, [pos(0)])
    add_eval("playing-speed1", {"title": "T", "playing": True, "positionMs": 1000, "updatedAt": 2000,
                                "speed": 1.0, "durationMs": 10000}, 5000, [pos(5000)])
    add_eval("playing-speed0", {"title": "T", "playing": True, "positionMs": 1000, "updatedAt": 0,
                                "speed": 0.0, "durationMs": 0}, 10000, [pos(10000)])
    add_eval("playing-negative-speed-positive", {"title": "T", "playing": True, "positionMs": 5000,
                                                 "updatedAt": 0, "speed": -2.0, "durationMs": 0},
             1000, [pos(1000)])
    add_eval("playing-negative-speed-clamped-zero", {"title": "T", "playing": True, "positionMs": 1000,
                                                     "updatedAt": 0, "speed": -2.0, "durationMs": 0},
             5000, [pos(5000)])
    add_eval("elapsed-negative-coerced-zero", {"title": "T", "playing": True, "positionMs": 2000,
                                               "updatedAt": 5000, "speed": 2.0, "durationMs": 0},
             4000, [pos(4000)])
    add_eval("duration-positive-clamp", {"title": "T", "playing": True, "positionMs": 9000,
                                         "updatedAt": 0, "speed": 2.0, "durationMs": 10000},
             1000, [pos(1000)])
    add_eval("duration-negative-no-clamp", {"title": "T", "playing": True, "positionMs": 1000,
                                            "updatedAt": 0, "speed": 2.0, "durationMs": -100},
             1000, [pos(1000)])
    add_eval("position-negative-playing-clamped", {"title": "T", "playing": True, "positionMs": -1000,
                                                   "updatedAt": 0, "speed": 1.0, "durationMs": 0},
             100, [pos(100)])
    add_eval("duration-zero-playing", {"title": "T", "playing": True, "positionMs": 1000,
                                       "updatedAt": 0, "speed": 1.0, "durationMs": 0},
             2000, [pos(2000)])

    # Float32 precision and saturation edges
    big = 10_000_000_000
    add_eval("large-elapsed-speed1", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                      "speed": 1.0, "durationMs": 0}, big, [pos(big)])
    add_eval("large-elapsed-speed1.1", {"title": "T", "playing": True, "positionMs": 123, "updatedAt": 0,
                                        "speed": 1.1, "durationMs": 0}, big, [pos(big)])
    add_eval("large-elapsed-speed1.5", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                        "speed": 1.5, "durationMs": 0}, big, [pos(big)])
    add_eval("large-elapsed-speed1e-7", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                         "speed": 1e-7, "durationMs": 0}, big, [pos(big)])
    add_eval("float-mantissa-2^24+1", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                       "speed": 1.0, "durationMs": 0}, 16777217, [pos(16777217)])
    add_eval("float-mantissa-2^24+3", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                       "speed": 1.0, "durationMs": 0}, 16777219, [pos(16777219)])
    add_eval("speedbits-0.1", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                               "speed": 0.1, "durationMs": 0}, 1000, [pos(1000)])
    add_eval("speedbits-negative-zero", {"title": "T", "playing": True, "positionMs": 777, "updatedAt": 0,
                                         "speed": -0.0, "durationMs": 0}, 1000, [pos(1000)])
    add_eval("speedbits-16777217", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                    "speed": 16777217.0, "durationMs": 0}, 1, [pos(1)])
    add_eval("speedbits-1e10", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                "speed": 1e10, "durationMs": 0}, 1, [pos(1)])
    add_eval("speed-max-float-saturates", {"title": "T", "playing": True, "positionMs": 0, "updatedAt": 0,
                                           "speed": 3.4028235e38, "durationMs": 0}, big, [pos(big)])
    add_eval("overflow-with-position-wraps", {"title": "T", "playing": True, "positionMs": 1000,
                                              "updatedAt": 0, "speed": 3.4028235e38, "durationMs": 0},
             big, [pos(big)])

    add_eval("multiple-queries", {"title": "T", "playing": True, "positionMs": 5000, "updatedAt": 1000,
                                  "speed": 0.5, "durationMs": 20000},
             0, [pos(1000), pos(3000), pos(5000), has, pos(1_000_000)])
    add_eval("has-media-order", {"title": "", "hasArt": True, "artist": "X"},
             0, [has, has, {"op": "positionAt", "now": 0}])
    add_eval("seed-number", {"title": "T", "seed": 123456789}, 0, [has, pos(0)])
    add_eval("seed-negative", {"title": "", "seed": -1}, 0, [has])
    add_eval("seed-hex-string", {"title": "T", "seed": "#FF00AA"}, 0, [has])
    add_eval("seed-null", {"title": "T", "seed": None}, 0, [has])

    # scenarios
    add_scenario("empty", [])
    add_scenario("update-full", [
        {"op": "update", "fields": np_fields(title="Song", artist="Artist", hasArt=True, playing=True,
                                             positionMs=1000, updatedAt=500, speed=1.5, durationMs=10000,
                                             seed=255, source="com.app")},
        pos(1000), has,
    ])
    add_scenario("partial-update-retains", [
        {"op": "update", "fields": np_fields(title="T1", playing=True, positionMs=1000, updatedAt=0,
                                             speed=1.0, durationMs=5000)},
        {"op": "update", "fields": np_fields(artist="A", speed=2.0)},
        pos(1000), has,
    ])
    add_scenario("hasart-toggle", [
        {"op": "update", "fields": np_fields(title="", hasArt=True)},
        has,
        {"op": "update", "fields": np_fields(hasArt=False)},
        has,
        {"op": "update", "fields": np_fields(title="X")},
        has,
    ])
    add_scenario("title-clear-and-art", [
        {"op": "update", "fields": np_fields(title="x")}, has,
        {"op": "update", "fields": np_fields(title="")}, has,
        {"op": "update", "fields": np_fields(hasArt=True)}, has,
    ])
    add_scenario("clear-resets", [
        {"op": "update", "fields": np_fields(title="T", artist="A", hasArt=True, playing=True,
                                             positionMs=2000, updatedAt=100, speed=2.0, durationMs=5000,
                                             seed=7, source="s")},
        pos(200), has,
        {"op": "clear"},
        has,
    ])
    add_scenario("clear-then-update", [
        {"op": "update", "fields": np_fields(title="T", playing=True, positionMs=500, updatedAt=0,
                                             speed=3.0, durationMs=1000)},
        {"op": "clear"},
        {"op": "update", "fields": np_fields(artist="OnlyArtist")},
        has,
    ])
    add_scenario("seed-set-retain-clear", [
        {"op": "update", "fields": np_fields(seed=123)},
        {"op": "update", "fields": np_fields(title="T")},
        {"op": "update", "fields": np_fields(seed=None)},
        {"op": "update", "fields": np_fields(seed=456)},
        {"op": "clear"},
        has,
    ])
    add_scenario("position-sequence", [
        {"op": "update", "fields": np_fields(title="T", playing=True, positionMs=1000, updatedAt=0,
                                             speed=2.0, durationMs=5000)},
        pos(0), pos(1000), pos(2000), pos(3000), pos(10000),
    ])
    add_scenario("paused-vs-playing", [
        {"op": "update", "fields": np_fields(title="T", playing=False, positionMs=1000, updatedAt=0,
                                             speed=3.0, durationMs=0)},
        pos(2000),
        {"op": "update", "fields": np_fields(playing=True, updatedAt=2000)},
        pos(3000),
    ])
    add_scenario("negative-speed", [
        {"op": "update", "fields": np_fields(title="T", playing=True, positionMs=5000, updatedAt=0,
                                             speed=-1.0, durationMs=0)},
        pos(1000), pos(6000),
    ])
    add_scenario("large-elapsed", [
        {"op": "update", "fields": np_fields(title="T", playing=True, positionMs=0, updatedAt=0,
                                             speed=1.1, durationMs=0)},
        pos(big),
    ])
    add_scenario("speed-negative-zero", [
        {"op": "update", "fields": np_fields(title="T", playing=True, positionMs=777, updatedAt=0,
                                             speed=-0.0, durationMs=0)},
        pos(1000),
    ])
    add_scenario("overflow-wrap", [
        {"op": "update", "fields": np_fields(title="T", playing=True, positionMs=1000, updatedAt=0,
                                             speed=3.4028235e38, durationMs=0)},
        pos(big),
    ])
    add_scenario("update-empty-noop", [
        {"op": "update", "fields": np_fields(title="T")},
        {"op": "update", "fields": {}},
        has,
    ])
    add_scenario("null-fields-ignored-except-seed", [
        {"op": "update", "fields": np_fields(title="T", speed=2.0, seed=9)},
        {"op": "update", "fields": {"title": None, "speed": None, "seed": None}},
        has, pos(100),
    ])
    add_scenario("many-updates", [
        {"op": "update", "fields": np_fields(title="A", artist="a", playing=True, positionMs=0,
                                             updatedAt=0, speed=1.0, durationMs=10000)},
        pos(1000),
        {"op": "update", "fields": np_fields(positionMs=5000, updatedAt=1000)},
        pos(2000),
        {"op": "update", "fields": np_fields(playing=False)},
        pos(3000),
        {"op": "update", "fields": np_fields(title="")},
        has,
        {"op": "clear"},
        has,
    ])

    # seeded random scenarios
    rng = random.Random(20261222)
    speeds = [0.0, -0.0, 0.5, 1.0, 1.5, -1.0, 2.25, 1e-7, 16777217.0, 0.1]
    for idx in range(8):
        steps: list[dict] = []
        now = rng.choice([0, 100, 1000])
        for _ in range(rng.randint(5, 9)):
            r = rng.random()
            if r < 0.62:
                fields: dict = {}
                if rng.random() < 0.5:
                    fields["title"] = rng.choice(["", "Song", " ", "曲目"])
                if rng.random() < 0.4:
                    fields["artist"] = rng.choice(["", "A", "艺人"])
                if rng.random() < 0.4:
                    fields["hasArt"] = rng.random() < 0.5
                if rng.random() < 0.5:
                    fields["playing"] = rng.random() < 0.5
                if rng.random() < 0.6:
                    fields["positionMs"] = rng.randint(-500, 8000)
                if rng.random() < 0.6:
                    fields["updatedAt"] = rng.randint(-1000, 5000)
                if rng.random() < 0.5:
                    fields["speed"] = rng.choice(speeds)
                if rng.random() < 0.5:
                    fields["durationMs"] = rng.choice([-100, 0, 1000, 5000, 10000])
                if rng.random() < 0.3:
                    fields["seed"] = rng.choice([None, 0, 42, 0x7FFFFFFF])
                if rng.random() < 0.3:
                    fields["source"] = rng.choice(["", "com.music", "player"])
                steps.append({"op": "update", "fields": fields})
            elif r < 0.7:
                steps.append({"op": "clear"})
            elif r < 0.88:
                steps.append({"op": "positionAt", "now": rng.choice([now, now + 1000, now + 10**10,
                                                                     rng.randint(-2000, 20000)])})
            else:
                steps.append({"op": "hasMedia"})
            now += rng.choice([0, 100, 1000, 5000])
        add_scenario(f"random-{idx:02d}", steps)

    return cases


# ---------- harness runner / fixture writer ----------

SOURCE_LISTS = {
    "gestures": [
        "legacy/app/src/main/java/app/podsbridge/Prefs.kt",
        "legacy/app/src/main/java/app/podsbridge/PodsStore.kt",
        "legacy/app/src/main/java/app/podsbridge/Gestures.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/Aap.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/AapCtl.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/Transport.kt",
        "legacy/app/src/main/java/app/podsbridge/ble/BleBattery.kt",
    ],
    "effects": [
        "legacy/app/src/main/java/app/podsbridge/Prefs.kt",
        "legacy/app/src/main/java/app/podsbridge/PodsStore.kt",
        "legacy/app/src/main/java/app/podsbridge/audio/Effects.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/Aap.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/AapCtl.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/Transport.kt",
        "legacy/app/src/main/java/app/podsbridge/ble/BleBattery.kt",
    ],
    "ble": [
        "legacy/app/src/main/java/app/podsbridge/Prefs.kt",
        "legacy/app/src/main/java/app/podsbridge/PodsStore.kt",
        "legacy/app/src/main/java/app/podsbridge/ble/BleBattery.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/Aap.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/AapCtl.kt",
        "legacy/app/src/main/java/app/podsbridge/aap/Transport.kt",
    ],
    "media": [
        "legacy/app/src/main/java/app/podsbridge/media/MediaStore.kt",
    ],
}

DESCRIPTIONS = {
    "gestures": "M4 Gestures golden cases (learning, window/reversal matching, cooldown, cross-axis suppression) captured from legacy Kotlin via tool/legacy_harness.",
    "effects": "M5 audio/Effects golden cases (probe, presets/interpolation, band/bass/virtualizer edits, attach/release/register, fake device calls) captured from legacy Kotlin via tool/legacy_harness.",
    "ble": "M6 ble/BleBattery golden cases (packet decoding, flip/charge bits, RSSI threshold, dedup/aging, scanner lifecycle) captured from legacy Kotlin via tool/legacy_harness.",
    "media": "M7 media/MediaStore golden cases (NowPlaying.positionAt Float32 semantics, hasMedia, MediaStore update/clear) captured from legacy Kotlin via tool/legacy_harness.",
}

BUILDERS = {
    "gestures": build_gestures,
    "effects": build_effects,
    "ble": build_ble,
    "media": build_media,
}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--java", default=None)
    ap.add_argument("--module", choices=sorted(BUILDERS), default=None)
    ap.add_argument("--out-dir", default=str(OUT_DIR_DEFAULT))
    args = ap.parse_args()
    java = args.java or find_java()

    modules = [args.module] if args.module else ["gestures", "effects", "ble", "media"]
    per_module = {m: BUILDERS[m]() for m in modules}

    all_cases: list[dict] = []
    for m in modules:
        all_cases.extend(per_module[m])
    ids = [c["id"] for c in all_cases]
    if len(ids) != len(set(ids)):
        dupes = sorted({x for x in ids if ids.count(x) > 1})
        raise SystemExit(f"duplicate case ids: {dupes}")

    lib_dir = HARNESS_LIB
    if not lib_dir.exists() or not any(lib_dir.glob("*.jar")):
        raise SystemExit(f"harness not built: {lib_dir} missing (run: gradle -p tool/legacy_harness installDist)")

    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as fh:
        json.dump({"cases": all_cases}, fh, ensure_ascii=False)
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

    if len(results) != len(all_cases):
        raise SystemExit(f"result count mismatch: {len(results)} vs {len(all_cases)}")
    by_id = {r["id"]: r for r in results}

    out_dir = Path(args.out_dir)
    for m in modules:
        fixture_cases = []
        failed = 0
        for c in per_module[m]:
            r = by_id[c["id"]]
            expected = {k: v for k, v in r.items() if k != "id"}
            if not expected.get("ok", False):
                failed += 1
            item = dict(c)
            item["expected"] = expected
            fixture_cases.append(item)
        if failed:
            print(f"warning: {m}: {failed} case(s) returned ok=false (captured as expected errors)", file=sys.stderr)
        fixture = {
            "schema": 1,
            "module": m,
            "description": DESCRIPTIONS[m],
            "legacySources": SOURCE_LISTS[m],
            "cases": fixture_cases,
        }
        out_path = out_dir / m / f"{m}.json"
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(fixture, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(f"wrote {len(fixture_cases)} cases to {out_path} ({out_path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
