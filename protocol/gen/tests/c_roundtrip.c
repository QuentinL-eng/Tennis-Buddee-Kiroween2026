/* Round-trip and rejection tests for C generated from the TEST schema in test_validate.py.
 * Includes the test output in a temp dir (not protocol/generated), found via -I. */
#include "tb_proto.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); return 1; } } while (0)

static int shot(void)
{
    uint8_t buf[64];
    size_t n = 0;
    tb_shot_t a, b;
    memset(&a, 0, sizeof a);
    a.shot_id = 0xDEADBEEFu;
    a.stroke = TB_STROKE_BACKHAND;
    CHECK(tb_shot_speed_set_si(&a, 31.4f) == TB_OK);
    CHECK(a.speed == 3140);
    a.sweet.tag = TB_SHOT_SWEET_PRESENT;
    a.sweet.as.present.is_sweet = true;

    CHECK(tb_shot_encode(&a, buf, sizeof buf, &n) == TB_OK);
    const uint8_t golden[] = { 0x01, 0xEF, 0xBE, 0xAD, 0xDE, 0x01, 0x44, 0x0C, 0x01, 0x01 };
    CHECK(n == sizeof golden && n <= TB_SHOT_MAX_SIZE);
    CHECK(memcmp(buf, golden, n) == 0);
    CHECK(tb_peek_id(buf, n) == TB_MSG_SHOT);

    CHECK(tb_shot_decode(&b, buf, n) == TB_OK);
    CHECK(b.shot_id == a.shot_id && b.stroke == a.stroke && b.speed == a.speed);
    CHECK(b.sweet.tag == TB_SHOT_SWEET_PRESENT && b.sweet.as.present.is_sweet);
    CHECK(fabsf(tb_shot_speed_si(&b) - 31.4f) < 0.005f);

    /* rejections */
    CHECK(tb_shot_decode(&b, buf, n - 1) == TB_ERR_SHORT);
    CHECK(tb_shot_decode(&b, buf, 0) == TB_ERR_SHORT);
    buf[n] = 0;
    CHECK(tb_shot_decode(&b, buf, n + 1) == TB_ERR_LONG);
    uint8_t bad[sizeof golden];
    memcpy(bad, golden, sizeof bad); bad[0] = 0x02; CHECK(tb_shot_decode(&b, bad, n) == TB_ERR_ID);
    memcpy(bad, golden, sizeof bad); bad[5] = 9;    CHECK(tb_shot_decode(&b, bad, n) == TB_ERR_ENUM);
    memcpy(bad, golden, sizeof bad); bad[8] = 7;    CHECK(tb_shot_decode(&b, bad, n) == TB_ERR_TAG);
    memcpy(bad, golden, sizeof bad); bad[9] = 2;    CHECK(tb_shot_decode(&b, bad, n) == TB_ERR_BOOL);
    CHECK(tb_shot_encode(&a, buf, 5, &n) == TB_ERR_CAP);
    CHECK(tb_shot_speed_set_si(&a, 1000.0f) == TB_ERR_RANGE);
    CHECK(tb_shot_speed_set_si(&a, -1000.0f) == TB_ERR_RANGE);
    CHECK(tb_shot_speed_set_si(&a, __builtin_nanf("")) == TB_ERR_RANGE);
    a.stroke = (tb_stroke_t)7;
    CHECK(tb_shot_encode(&a, buf, sizeof buf, &n) == TB_ERR_ENUM);

    /* absent variant case carries no payload */
    a.stroke = TB_STROKE_FOREHAND;
    a.sweet.tag = TB_SHOT_SWEET_ABSENT;
    CHECK(tb_shot_encode(&a, buf, sizeof buf, &n) == TB_OK && n == 9);
    CHECK(tb_shot_decode(&b, buf, n) == TB_OK && b.sweet.tag == TB_SHOT_SWEET_ABSENT);
    return 0;
}

static int chunk(void)
{
    uint8_t buf[TB_CHUNK_MAX_SIZE + 8];
    size_t n = 0;
    tb_chunk_t a, b;
    memset(&a, 0, sizeof a);
    a.scale = 16.0f * 9.80665f / 32767.0f; /* m/s2 per count for a +-16 g range */
    a.samples_count = 2;
    CHECK(tb_vec3_x_set_si(&a.samples[0], a.scale, 9.80665f) == TB_OK);
    a.samples[0].y = -32768;
    a.samples[1].z = 32767;

    CHECK(tb_chunk_encode(&a, buf, sizeof buf, &n) == TB_OK);
    CHECK(n == 1 + 4 + 1 + 2 * 6);
    CHECK(tb_chunk_decode(&b, buf, n) == TB_OK);
    CHECK(b.scale == a.scale && b.samples_count == 2);
    CHECK(memcmp(b.samples, a.samples, sizeof b.samples) == 0);
    CHECK(fabsf(tb_vec3_x_si(&b.samples[0], b.scale) - 9.80665f) < a.scale);

    a.samples_count = 10;
    CHECK(tb_chunk_encode(&a, buf, sizeof buf, &n) == TB_ERR_COUNT);
    a.samples_count = 2;
    CHECK(tb_chunk_encode(&a, buf, sizeof buf, &n) == TB_OK);
    buf[5] = 10; /* count byte above max_count */
    CHECK(tb_chunk_decode(&b, buf, n) == TB_ERR_COUNT);
    return 0;
}

int main(void)
{
    if (shot() || chunk()) return 1;
    printf("c roundtrip ok\n");
    return 0;
}
