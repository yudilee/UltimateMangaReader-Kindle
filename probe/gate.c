// kindlegat - the display gate: prove that we can paint the MTK panel and read one tap.
// Uses FBInk (which knows Kindle hardware) rather than hand-rolled hwtcon ioctls.
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <time.h>
#include <unistd.h>

#include "fbink.h"

#define IMG_W 600
#define IMG_H 360

static unsigned char img[IMG_W * IMG_H];

static void put_px(int x, int y, unsigned char v)
{
    if (x < 0 || y < 0 || x >= IMG_W || y >= IMG_H)
        return;
    img[y * IMG_W + x] = v;
}

static void draw_pattern(void)
{
    memset(img, 0xFF, sizeof img);

    // border
    for (int x = 0; x < IMG_W; x++) {
        for (int t = 0; t < 6; t++) {
            put_px(x, t, 0x00);
            put_px(x, IMG_H - 1 - t, 0x00);
        }
    }
    for (int y = 0; y < IMG_H; y++) {
        for (int t = 0; t < 6; t++) {
            put_px(t, y, 0x00);
            put_px(IMG_W - 1 - t, y, 0x00);
        }
    }

    // 8 step grey ramp
    for (int y = 40; y < 140; y++) {
        for (int x = 20; x < IMG_W - 20; x++) {
            int step = (x - 20) * 8 / (IMG_W - 40);
            put_px(x, y, (unsigned char)(step * 36));
        }
    }

    // checkers, 1:1 and 4x4, they show whether dithering/refresh is honest
    for (int y = 160; y < 260; y++) {
        for (int x = 20; x < 300; x++)
            put_px(x, y, ((x + y) & 1) ? 0x00 : 0xFF);
    }
    for (int y = 160; y < 260; y++) {
        for (int x = 320; x < IMG_W - 20; x++) {
            int bx = (x - 320) / 4, by = (y - 160) / 4;
            put_px(x, y, ((bx + by) & 1) ? 0x00 : 0xFF);
        }
    }

    // "HERMES" style marker block: solid bar with a notch, easy to see at a glance
    for (int y = 280; y < 340; y++) {
        for (int x = 20; x < IMG_W - 20; x++) {
            int on = (x - 20) / 40 % 2 == 0;
            put_px(x, y, on ? 0x00 : 0xFF);
        }
    }
    // diagonal, reveals rotation
    for (int i = 0; i < 300; i++)
        put_px(20 + i, 280 + i, 0x00);
}

static void draw_mark(int x, int y)
{
    for (int dy = -22; dy <= 22; dy++)
        for (int dx = -22; dx <= 22; dx++) {
            if (abs(dx) + abs(dy) > 22)
                continue;
            put_px(x + dx - 0, y + dy - 0, 0x00);
        }
}

static long ms_since(const struct timespec *t0)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (t.tv_sec - t0->tv_sec) * 1000L + (t.tv_nsec - t0->tv_nsec) / 1000000L;
}

int main(void)
{
    struct timespec t0;
    clock_gettime(CLOCK_MONOTONIC, &t0);

    FBInkConfig cfg = {0};
    cfg.is_quiet = true;
    cfg.is_verbose = true;

    int fbfd = fbink_open();
    if (fbfd < 0) {
        printf("fbink_open failed: %d %s\n", fbfd, strerror(-fbfd));
        return 1;
    }
    printf("fbink_open: fd=%d (%ld ms)\n", fbfd, ms_since(&t0));

    int rv = fbink_init(fbfd, &cfg);
    printf("fbink_init: rv=%d (%ld ms)\n", rv, ms_since(&t0));

    FBInkState st = {0};
    fbink_get_state(&cfg, &st);
    printf("state: screen=%ux%u bpp=%u stride=%u rota=%u\n", st.screen_width, st.screen_height, st.bpp,
           st.scanline_stride, st.current_rota);

    draw_pattern();

    FBInkConfig pc = cfg;
    pc.no_refresh = true;
    int px = (st.screen_width > IMG_W) ? (st.screen_width - IMG_W) / 2 : 0;
    int py = (st.screen_height > IMG_H) ? (st.screen_height - IMG_H) / 2 : 0;
    rv = fbink_print_raw_data(fbfd, img, IMG_W, IMG_H, sizeof img, px, py, &pc);
    printf("print_raw_data: rv=%d at %d,%d (%ld ms)\n", rv, px, py, ms_since(&t0));

    FBInkConfig rc = cfg;
    rc.wfm_mode = WFM_GC16;
    rv = fbink_refresh(fbfd, 0, 0, st.screen_width, st.screen_height, &rc);
    printf("refresh GC16: rv=%d (%ld ms)\n", rv, ms_since(&t0));
    fbink_wait_for_complete(fbfd, LAST_MARKER);
    printf("refresh complete (%ld ms)\n", ms_since(&t0));

    // one tap from the MT panel
    int efd = open("/dev/input/event1", O_RDONLY | O_NONBLOCK);
    if (efd < 0) {
        printf("open event1 failed: %s\n", strerror(errno));
        return 1;
    }
    printf("waiting for a tap on the screen (10 s)...\n");
    fflush(stdout);

    int tx = -1, ty = -1, tapped = 0;
    while (ms_since(&t0) < 22000) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(efd, &fds);
        struct timeval tv = {1, 0};
        int n = select(efd + 1, &fds, NULL, NULL, &tv);
        if (n <= 0)
            continue;
        struct input_event ev;
        while (read(efd, &ev, sizeof ev) == (ssize_t)sizeof ev) {
            if (ev.type == EV_ABS) {
                if (ev.code == ABS_MT_POSITION_X)
                    tx = ev.value;
                else if (ev.code == ABS_MT_POSITION_Y)
                    ty = ev.value;
            } else if (ev.type == EV_SYN && ev.code == SYN_REPORT && tx >= 0 && ty >= 0) {
                printf("tap: raw x=%d y=%d (%ld ms)\n", tx, ty, ms_since(&t0));
                tapped = 1;
                break;
            }
        }
        if (tapped)
            break;
    }
    close(efd);

    if (!tapped) {
        printf("no tap received\n");
    } else {
        // paint a marker near the touch coordinates so the loop is visibly closed
        int mx = tx < IMG_W ? tx : IMG_W - 1;
        int my = ty < IMG_H ? ty : IMG_H - 1;
        memset(img, 0xFF, sizeof img);
        draw_mark(mx < 22 ? 22 : (mx > IMG_W - 22 ? IMG_W - 22 : mx),
                  my < 22 ? 22 : (my > IMG_H - 22 ? IMG_H - 22 : my));
        FBInkConfig mc = cfg;
        mc.no_refresh = true;
        fbink_print_raw_data(fbfd, img, IMG_W, IMG_H, sizeof img, px, py, &mc);
        FBInkConfig ac = cfg;
        ac.wfm_mode = WFM_A2;
        fbink_refresh(fbfd, px, py, IMG_W, IMG_H, &ac);
        fbink_wait_for_complete(fbfd, LAST_MARKER);
        printf("marker painted at %d,%d (%ld ms)\n", mx, my, ms_since(&t0));
        sleep(3);
    }

    fbink_cls(fbfd, &cfg, NULL, true);
    fbink_refresh(fbfd, 0, 0, st.screen_width, st.screen_height, &rc);
    fbink_wait_for_complete(fbfd, LAST_MARKER);
    fbink_close(fbfd);
    printf("gate done, exit 0 (%ld ms)\n", ms_since(&t0));
    return 0;
}
