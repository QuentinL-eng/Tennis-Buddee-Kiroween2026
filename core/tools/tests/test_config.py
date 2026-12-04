"""core/include/rk/config.h rules and seeded facts (requirements C-2, C-3)."""

import pytest

import gen_config as gc

CONSTS = {c.name: c for c in gc.parse(gc.CONFIG_H.read_text())}


def test_every_constant_has_unit_and_provenance():
    assert CONSTS
    for c in CONSTS.values():
        assert c.unit and c.provenance in gc.PROVENANCE, c.name


@pytest.mark.parametrize("name,value,prov", [
    ("RK_SAMPLE_RATE_HZ", 1000, "measured"),
    ("RK_GYRO_RANGE_DPS", 2000, "measured"),
    ("RK_WINDOW_PRE_SAMPLES", 384, "assumed"),
    ("RK_WINDOW_POST_SAMPLES", 64, "assumed"),
    ("RK_WINDOW_SAMPLES", 448, "derived"),
    ("RK_SWEET_SPOT_DISTANCE_M", 0.48, "measured"),
    ("RK_RACKET_LENGTH_M", 0.686, "measured"),
    ("RK_SWING_RADIUS_M", 1.15, "assumed"),  # assumed until the swing-radius calibration fits it: must stay labelled
    ("RK_DEFAULT_SENSOR_TO_RACKET", [0, -1, 0, -1, 0, 0, 0, 0, -1], "fitted"),
])
def test_seeded_facts(name, value, prov):
    c = CONSTS[name]
    assert c.value == pytest.approx(value) and c.provenance == prov


def test_sensitivity_tables_match_datasheet():
    # DS14623 Rev 3 Table 3; gyro code 0 reserved and code 5 (4000 dps) deliberately absent (ADR 0004)
    assert CONSTS["RK_ACCEL_SENS_MG_BY_CODE"].value == pytest.approx([0.061, 0.122, 0.244, 0.488], rel=1e-6)
    assert CONSTS["RK_HIGHG_SENS_MG_BY_CODE"].value == pytest.approx([0.976, 1.952, 3.904, 7.808, 10.417], rel=1e-6)
    assert CONSTS["RK_GYRO_SENS_MDPS_BY_CODE"].value == pytest.approx([0, 8.75, 17.5, 35, 70], rel=1e-6)
    assert CONSTS["RK_GYRO_SENS_MDPS_BY_CODE"].value[CONSTS["RK_GYRO_FS_CODE"].value] == 70


def test_expressions_use_float32_like_c():
    f32 = gc._f32
    got = gc.parse("#define G\n#define RK_A 2000 /* x | measured | a */\n"
                   "#define RK_B (RK_A * 0.017453292519943295f) /* y | derived | */\n")
    assert got[1].value == f32(f32(2000.0) * f32(0.017453292519943295))
    assert CONSTS["RK_WINDOW_SAMPLES"].value == 448 and isinstance(CONSTS["RK_WINDOW_SAMPLES"].value, int)


def test_double_literal_rejected():
    with pytest.raises(gc.ConfigError, match="needs an f suffix"):
        gc.parse("#define G\n#define RK_X 0.5 /* m | measured | a */\n")


def test_default_matrix_is_a_rotation():
    m = CONSTS["RK_DEFAULT_SENSOR_TO_RACKET"].value
    r = [m[0:3], m[3:6], m[6:9]]
    for i in range(3):
        for j in range(3):
            assert sum(r[i][k] * r[j][k] for k in range(3)) == (1 if i == j else 0)
    det = (r[0][0] * (r[1][1] * r[2][2] - r[1][2] * r[2][1]) - r[0][1] * (r[1][0] * r[2][2] - r[1][2] * r[2][0])
           + r[0][2] * (r[1][0] * r[2][1] - r[1][1] * r[2][0]))
    assert det == 1


@pytest.mark.parametrize("line,error", [
    ("#define RK_X 1", "needs a trailing comment"),
    ("#define RK_X 1 /*  | measured | src */", "no unit"),
    ("#define RK_X 1 /* m | guessed | src */", "provenance"),
    ("#define RK_X 1 /* m | measured | */", "needs a source"),
    ("#define RK_X 1 /* m | derived | */", "uses no other constant"),
    ("#define RK_X foo() /* m | measured | src */", "unsupported expression"),
])
def test_bad_entries_rejected(line, error):
    with pytest.raises(gc.ConfigError, match=error):
        gc.parse(f"#ifndef G\n#define G\n{line}\n#endif\n")


def test_duplicate_rejected():
    with pytest.raises(gc.ConfigError, match="defined twice"):
        gc.parse("#define G\n#define RK_X 1 /* m | measured | a */\n#define RK_X 2 /* m | measured | b */\n")


def test_views_are_current():
    for path, text in gc.render(gc.CONFIG_H.read_text()).items():
        assert path.read_text() == text, f"{path} stale: run `make core-config`"
