"""The extension bench's analysis without a racket: where a shot sits in the raw stream and how far its data reaches."""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import extension_span as E  # noqa: E402


def sample(i: int) -> tuple:
    return (float(i), float(i % 7), 0.0, 0.0, 0.0, 0.0, float(i * 3), 0.0, 1.0)


def window(i0: int) -> tuple[int, list]:
    return E.PRE, [sample(i) for i in range(i0 - E.PRE, i0 + E.POST)]


def raw(lo: int, hi: int) -> dict:
    return {i: sample(i) for i in range(lo, hi + 1)}


def test_a_shot_is_found_in_the_stream_by_content():
    assert E.locate(raw(0, 3000), window(1500)) == 1500


def test_a_shot_that_is_not_in_the_stream_is_not_located():
    assert E.locate(raw(0, 1000), window(1500)) is None
    assert E.locate({}, window(1500)) is None


def test_span_with_no_raw_data_is_the_acked_window():
    assert E.span({}, 1500) == (E.PRE, E.POST)


def test_span_grows_to_where_the_raw_samples_reach_without_a_hole():
    r = raw(1100, 2000)
    assert E.span(r, 1500) == (400, 501)  # 1500 - 1100 below, 1500..2000 above


def test_a_hole_ends_the_span_even_when_more_data_lies_beyond_it():
    r = raw(1000, 1200)
    r.update(raw(1300, 1900))
    r.update(raw(1700, 1710))          # nothing is missing here, just more data
    del r[1620]                        # a hole after the impact
    b, a = E.span(r, 1500)
    assert (b, a) == (500, 120)        # data from 1000, up to 1619


def test_report_flags_a_missing_shot_id_and_a_silent_raw_stream():
    c = E.Collector()
    c.windows[(1 << 16) | 0] = window(1500)
    c.windows[(1 << 16) | 2] = window(2500)   # shot 1.1 never arrived
    problems = E.report(c)
    assert any("never arrived" in p for p in problems)
    assert any("no raw block" in p for p in problems)
