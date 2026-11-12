"""The symbol check catches heap use and mutable globals (requirement C-1)."""

import shutil
import subprocess

import pytest

import check_symbols as cs

pytestmark = pytest.mark.skipif(shutil.which("cc") is None or shutil.which("nm") is None, reason="no cc/nm")


def obj(tmp_path, code: str):
    src = tmp_path / "x.c"
    src.write_text(code)
    o = tmp_path / "x.o"
    subprocess.run(["cc", "-std=c11", "-O0", "-c", str(src), "-o", str(o)], check=True)
    return str(o)


def test_clean_code_passes(tmp_path):
    code = "static const int table[3] = {1, 2, 3};\nint f(int i) { return table[i]; }\n"
    assert cs.problems_in(obj(tmp_path, code)) == []


@pytest.mark.parametrize("code,expected", [
    ("#include <stdlib.h>\nvoid *f(void) { return malloc(4); }\n", "calls malloc()"),
    ("#include <stdlib.h>\nvoid f(void *p) { free(p); }\n", "calls free()"),
    ("#include <stdlib.h>\nvoid *f(void *p) { return realloc(p, 8); }\n", "calls realloc()"),
    ("int counter = 1;\nint f(void) { return counter++; }\n", "mutable global"),
    ("int pending;\nint f(void) { return pending; }\n", "mutable global"),
    ("int f(void) { static int calls = 0; return ++calls; }\n", "mutable global"),
    ("#include <math.h>\nfloat f(float x) { return sinf(x); }\n", "calls libm"),
    ("#include <math.h>\nfloat f(float x) { return atan2f(x, 1.0f); }\n", "calls libm"),
])
def test_planted_problem_is_caught(tmp_path, code, expected):
    problems = cs.problems_in(obj(tmp_path, code))
    assert any(expected in p for p in problems), problems
