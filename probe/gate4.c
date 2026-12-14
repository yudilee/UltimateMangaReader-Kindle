// kindlegat v4 - self-calibrating touch mapping.
//
// v3's log showed two problems: every real tap was counted twice (tracking-id lift, then the
// no-motion fallback fired again) and that burned the 4-tap budget after 2 touches. Fixed here.
//
// Instead of asking for "physical corners" (ambiguous once duplicates confuse the order), this
// version paints four DIFFERENT SHAPES at known framebuffer coordinates and asks the user to tap
// them in a fixed order. Each tap then yields a (framebuffer, raw panel) correspondence directly,
// which is exactly what the QPA plugin's touch mapping needs - independent of how the image is
// rotated on the panel.
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/select.h>
#include <time.h>
#include <unistd.h>

#include "fbink.h"

#define MAX_SLOTS 10
#define TAPS_WANTED 4

static int W, H;
static unsigned char *img;

static void px(int x, int y, unsigned char v)
{
    if (x >= 0 && y >= 0 && x < W && y < H)
        img[y * W + x] = v;
}

static void disk(int cx, int cy, int r, unsigned char v)
{
    for (int dy = -r; dy <= r; dy++)
        for (int dx = -r; dx <= r; dx++)
            if (dx * dx + dy * dy <= r * r)
                px(cx + dx, cy + dy, v);
}

static void box(int x0, int y0, int x1, int y1, unsigned char v)
{
    for (int y = y0; y < y1; y++)
        for (int x = x0; x < x1; x++)
            px(x, y, v);
}

// shapes at the four corners of the framebuffer image: filled square, disk, X, hollow square
static void draw_shapes(void)
{
    memset(img, 0xFF, (size_t)W * H);

    // light reference grid every 100 px, plus a heavy frame, so orientation is readable
    for (int x = 0; x < W; x += 100)
        for (int y = 0; y < H; y++)
            px(x, y, 0xC0);
    for (int y = 0; y < H; y += 100)
        for (int x = 0; x < W; x++)
            px(x, y, 0xC0);
    for (int t = 0; t < 6; t++) {
        box(0, t, W, t + 1, 0);
        box(0, H - 1 - t, W, H - t, 0);
        box(t, 0, t + 1, H, 0);
        box(W - 1 - t, 0, W - t, H, 0);
    }

    const int m = 170;  // shape centre inset from the corner
    // 1: filled square, top-left of the image
    box(m - 60, m - 60, m + 60, m + 60, 0);
    // 2: disk, top-right
    disk(W - m, m, 60, 0);
    // 3: X, bottom-right
    for (int i = -60; i <= 60; i++) {
        for (int t = -5; t <= 5; t++) {
            px(W - m + i, H - m + i + t, 0);
            px(W - m + i, H - m - i + t, 0);
        }
    }
    // 4: hollow square, bottom-left
    box(m - 60, H - m - 60, m + 60, H - m - 50, 0);
    box(m - 60, H - m + 50, m + 60, H - m + 60, 0);
    box(m - 60, H - m - 60, m - 50, H - m + 60, 0);
    box(m + 50, H - m - 60, m + 60, H - m + 60, 0);
}

static long ms_since(const struct timespec *t0)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (t.tv_sec - t0->tv_sec) * 1000L + (t.tv_nsec - t0->tv_nsec) / 1000000L;
}

static void push(FBInkConfig *cfg, int fbfd, WFM_MODE_INDEX_T wf)
{
    FBInkConfig pc = *cfg;
    pc.no_refresh = true;
    fbink_print_raw_data(fbfd, img, W, H, (size_t)W * H, 0, 0, &pc);
    FBInkConfig rc = *cfg;
    rc.wfm_mode = wf;
    fbink_refresh(fbfd, 0, 0, W, H, &rc);
    fbink_wait_for_complete(fbfd, LAST_MARKER);
}

int main(int argc, char **argv)
{
    int wait_s = (argc > 1) ? atoi(argv[1]) : 300;
    struct timespec t0;
    clock_gettime(CLOCK_MONOTONIC, &t0);

    FBInkConfig cfg = {0};
    cfg.is_quiet = true;

    int fbfd = fbink_open();
    if (fbfd < 0 || fbink_init(fbfd, &cfg) != EXIT_SUCCESS)
        return 1;
    FBInkState st = {0};
    fbink_get_state(&cfg, &st);
    W = st.screen_width;
    H = st.screen_height;
    printf("state: %dx%d bpp=%u stride=%u rota=%u\n", W, H, st.bpp, st.scanline_stride, st.current_rota);
    if (st.bpp != 8)
        return 1;

    img = malloc((size_t)W * H);
    if (!img)
        return 1;
    draw_shapes();
    push(&cfg, fbfd, WFM_GC16);
    printf("shapes up: 1=square 2=disk 3=X 4=hollow square (fb corners TL,TR,BR,BL)\n");
    printf("expected fb coords: 1=(%d,%d) 2=(%d,%d) 3=(%d,%d) 4=(%d,%d)\n", 170, 170, W - 170, 170,
           W - 170, H - 170, 170, H - 170);
    fflush(stdout);

    int efd = open("/dev/input/event1", O_RDONLY | O_NONBLOCK);
    if (efd < 0)
        return 1;
    if (ioctl(efd, EVIOCGRAB, 1) < 0)
        printf("EVIOCGRAB failed: %s\n", strerror(errno));

    int cur_slot = 0, taps = 0, saw_tracking = 0;
    int sx[MAX_SLOTS], sy[MAX_SLOTS], sid[MAX_SLOTS];
    for (int i = 0; i < MAX_SLOTS; i++) {
        sx[i] = sy[i] = -1;
        sid[i] = -1;
    }
    int down = 0, last_x = -1, last_y = -1;
    long last_report = 0, next_beat = 30000;

    while (ms_since(&t0) < (long)wait_s * 1000 && taps < TAPS_WANTED) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(efd, &fds);
        struct timeval tv = {0, 200000};
        if (select(efd + 1, &fds, NULL, NULL, &tv) <= 0) {
            if (!saw_tracking && down && last_x >= 0 && last_y >= 0 && ms_since(&t0) - last_report > 350) {
                taps++;
                printf("TAP %d: raw x=%d y=%d (timeout lift)\n", taps, last_x, last_y);
                disk(last_x, last_y, 18, 0);
                push(&cfg, fbfd, WFM_A2);
                down = 0;
                last_x = last_y = -1;
                fflush(stdout);
            }
            if (ms_since(&t0) > next_beat) {
                printf("... waiting, %ld ms, taps=%d\n", ms_since(&t0), taps);
                fflush(stdout);
                next_beat += 30000;
            }
            continue;
        }
        struct input_event ev;
        while (read(efd, &ev, sizeof ev) == (ssize_t)sizeof ev) {
            if (ev.type == EV_ABS) {
                if (ev.code == ABS_MT_SLOT) {
                    if (ev.value >= 0 && ev.value < MAX_SLOTS)
                        cur_slot = ev.value;
                } else if (ev.code == ABS_MT_TRACKING_ID) {
                    saw_tracking = 1;
                    if (ev.value < 0) {
                        if (sid[cur_slot] >= 0 && sx[cur_slot] >= 0 && sy[cur_slot] >= 0) {
                            taps++;
                            printf("TAP %d: raw x=%d y=%d (slot %d)\n", taps, sx[cur_slot], sy[cur_slot],
                                   cur_slot);
                            disk(sx[cur_slot], sy[cur_slot], 18, 0);
                            push(&cfg, fbfd, WFM_A2);
                            fflush(stdout);
                        }
                        sid[cur_slot] = -1;
                        sx[cur_slot] = sy[cur_slot] = -1;
                        down = 0;
                        last_x = last_y = -1;  // <- stops the timeout path counting the same tap again
                    } else {
                        sid[cur_slot] = ev.value;
                        down = 1;
                    }
                } else if (ev.code == ABS_MT_POSITION_X) {
                    sx[cur_slot] = ev.value;
                    last_x = ev.value;
                } else if (ev.code == ABS_MT_POSITION_Y) {
                    sy[cur_slot] = ev.value;
                    last_y = ev.value;
                }
            } else if (ev.type == EV_SYN && ev.code == SYN_REPORT) {
                last_report = ms_since(&t0);
            }
        }
    }

    ioctl(efd, EVIOCGRAB, 0);
    close(efd);
    printf("done: %d tap(s), tracking id events: %s\n", taps, saw_tracking ? "yes" : "no");
    sleep(2);
    fbink_cls(fbfd, &cfg, NULL, true);
    FBInkConfig rc = cfg;
    rc.wfm_mode = WFM_GC16;
    fbink_refresh(fbfd, 0, 0, W, H, &rc);
    fbink_wait_for_complete(fbfd, LAST_MARKER);
    fbink_close(fbfd);
    return 0;
}
