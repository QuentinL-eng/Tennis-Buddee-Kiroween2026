"""Build the test-only firmware extension once per session; shared Hypothesis profiles."""

import importlib
import os
import sys
from pathlib import Path

import pytest
from hypothesis import settings

HERE = Path(__file__).resolve().parent
settings.register_profile("ci", max_examples=150, deadline=None, derandomize=True)
settings.register_profile("explore", max_examples=3000, deadline=None)
settings.load_profile(os.environ.get("HYPOTHESIS_PROFILE", "ci"))


@pytest.fixture(scope="session")
def fw():
    sys.path.insert(0, str(HERE))
    import _build
    _build.build()
    mod = importlib.import_module("_fwpbt")
    return mod.ffi, mod.lib
