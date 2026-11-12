"""The bench client's app logic without a racket: re-assembly, de-duplication, acks and chunk requests."""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import cli  # noqa: E402
import tb_proto as P  # noqa: E402

CHUNKS, PER = 56, 8


def shot(sid: int) -> list[bytes]:
    s = P.ShotSummary(shot_id=sid, time=P.ShotSummaryTimeBootRelative(uptime_ms=1234), sample_rate=1000,
                      window_samples=CHUNKS * PER, impact_index=384, window_chunks=CHUNKS)
    out = [s.encode()]
    for i in range(CHUNKS):
        samples = [P.Sample9(ax=0.005 * i, ay=0.005 * k, az=0, gx=0, gy=0, gz=0,
                             hx=1000.0 if i * PER + k == 384 else 0.1, hy=0, hz=0)
                   for k in range(PER)]
        out.append(P.WindowChunk(shot_id=sid, index=i, first_sample=i * PER, accel_scale=0.005, gyro_scale=0.001,
                                 highg_scale=0.1, samples=samples).encode())
    return out


def feed(sess, msgs):
    sent = []
    for m in msgs:
        sent += sess.on_shots(m)
    return [P.decode_any(x) for x in sent]


def test_whole_shot_is_acked_once(capsys):
    sess = cli.Session(ack=True, out=None)
    sent = feed(sess, shot(0x00070001))
    assert [type(m) for m in sent] == [P.AckShot] and sent[0].shot_id == 0x00070001
    assert sess.done == {0x00070001} and not sess.pending
    out = capsys.readouterr().out
    assert "HIT 7.1" in out
    # samples arrive in SI: hx = 1000 m/s2 at the impact sample is 102 g (not scaled a second time)
    assert "peak 102 g" in out


def test_resent_shot_is_acked_again_but_printed_once(capsys):
    sess = cli.Session(ack=True, out=None)
    feed(sess, shot(5))
    again = feed(sess, shot(5))  # the racket missed the ack and sent it all again
    assert len(again) == 1 and isinstance(again[0], P.AckShot)
    assert sess.resends == 1
    assert capsys.readouterr().out.count("HIT") == 1


def test_missing_chunks_are_requested(monkeypatch):
    sess = cli.Session(ack=True, out=None)
    msgs = shot(9)
    feed(sess, msgs[:10] + msgs[12:])  # chunks 9 and 10 lost
    assert 9 in sess.pending
    t = [100.0]
    monkeypatch.setattr(cli.time, "monotonic", lambda: t[0])
    sess.pending[9]["last"] = 98.0
    reqs = [P.decode_any(x) for x in sess.requests()]
    assert len(reqs) == 1 and reqs[0].shot_id == 9 and list(reqs[0].chunks) == [9, 10]
    assert sess.requests() == []  # not again until another quiet second
    acks = feed(sess, msgs[10:12])
    assert isinstance(acks[0], P.AckShot) and 9 in sess.done


def test_no_ack_mode_never_acks():
    sess = cli.Session(ack=False, out=None)
    assert feed(sess, shot(3)) == []
    assert feed(sess, shot(3)) == []


def test_stray_chunk_is_ignored():
    sess = cli.Session(ack=True, out=None)
    assert feed(sess, shot(4)[5:6]) == []
    assert not sess.pending and not sess.done


def test_exactly_once_recorder_fingerprints_every_resend():
    import exactly_once

    rec = exactly_once.Recorder(ack=False)
    feed(rec, shot(0x00160000))
    feed(rec, shot(0x00160000))  # the racket re-sends an unacknowledged shot
    copies = rec.copies[0x00160000]
    assert len(copies) == 2 and len(set(copies)) == 1
    changed = shot(0x00160000)
    changed[0] = P.decode_any(changed[0]).__class__(**{**vars(P.decode_any(changed[0])), "compute_us": 7}).encode()
    feed(rec, changed)  # a re-send that differs must show up as a different fingerprint
    assert len(set(rec.copies[0x00160000])) == 2
