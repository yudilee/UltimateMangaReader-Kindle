// kindlegat v3 - corner tap test.
// v2 taught us: the panel sends MT-B slot events and no BTN_TOUCH, and raw coordinates are not
// screen coordinates (fb is 1236x1648 with rota=3). So this version:
//   * parses per-slot ABS_MT_* (slot, tracking id, x, y) and treats a lift as a tap,
//   * paints a dot at the RAW coordinates of every tap so the user can tell us where it landed,
//   * waits for 4 taps (the four corners of the screen) and logs them in order.
// From 4 raw/screen correspondences the rotation+flip transform for the QPA plugin is derived.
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

static long ms_since(const struct timespec *t0)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (t.tv_sec - t0->tv_sec) * 1000L + (t.tv_nsec - t0->tv_nsec) / 1000000L;
}

static void draw_pattern(void)
{
    memset(img, 0xFF, (size_t)W * H);

    // ten horizontal bands: ramp, then alternating checker densities and stripes. If the picture
    // comes out sideways or upside down, the band order tells us which rotation is missing.
    for (int band = 0; band < 10; band++) {
        int y0 = band * H / 10, y1 = (band + 1) * H / 10;
        for (int y = y0; y < y1; y++)
            for (int x = 0; x < W; x++) {
                unsigned char v;
                switch (band) {
                    case 0: v = (unsigned char)((x * 8 / W) * 36); break;          // grey ramp
                    case 1: v = ((x + y) & 1) ? 0 : 0xFF; break;                    // 1:1
                    case 2: v = (((x / 2) + (y / 2)) & 1) ? 0 : 0xFF; break;        // 2x2
                    case 3: v = (((x / 6) + (y / 6)) & 1) ? 0 : 0xFF; break;        // 6x6
                    case 4: v = (x / 40 % 2) ? 0 : 0xFF; break;                     // vertical stripes
                    case 5: v = (y / 40 % 2) ? 0 : 0xFF; break;                     // horizontal stripes
                    case 6: v = (x < W / 2) ? 0 : 0xFF; break;                      // left black
                    case 7: v = (y < (y0 + y1) / 2) ? 0 : 0xFF; break;              // top black
                    default: v = 0xFF; break;
                }
                px(x, y, v);
            }
    }

    // frame with a thick corner mark in each corner: TL 40, TR 25, BR 60, BL 15 px thick,
    // so the four corners of the painted image are distinguishable even if it is rotated.
    for (int i = 0; i < W; i++) {
        for (int t = 0; t < 4; t++) {
            px(i, t, 0);
            px(i, H - 1 - t, 0);
        }
    }
    for (int i = 0; i < H; i++) {
        for (int t = 0; t < 4; t++) {
            px(t, i, 0);
            px(W - 1 - t, i, 0);
        }
    }
    for (int y = 0; y < 40; y++)
        for (int x = 0; x < 40; x++)
            px(x, y, 0);
    for (int y = 0; y < 25; y++)
        for (int x = W - 25; x < W; x++)
            px(x, y, 0);
    for (int y = H - 60; y < H; y++)
        for (int x = W - 60; x < W; x++)
            px(x, y, 0);
    for (int y = H - 15; y < H; y++)
        for (int x = 0; x < 15; x++)
            px(x, y, 0);
}

int main(int argc, char **argv)
{
    int wait_s = (argc > 1) ? atoi(argv[1]) : 180;
    struct timespec t0;
    clock_gettime(CLOCK_MONOTONIC, &t0);

    FBInkConfig cfg = {0};
    cfg.is_quiet = true;

    int fbfd = fbink_open();
    if (fbfd < 0 || fbink_init(fbfd, &cfg) != EXIT_SUCCESS) {
        printf("fbink init failed\n");
        return 1;
    }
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
    draw_pattern();

    FBInkConfig pc = cfg;
    pc.no_refresh = true;
    printf("print_raw_data: rv=%d\n", fbink_print_raw_data(fbfd, img, W, H, (size_t)W * H, 0, 0, &pc));
    FBInkConfig rc = cfg;
    rc.wfm_mode = WFM_GC16;
    printf("refresh: rv=%d (%ld ms)\n", fbink_refresh(fbfd, 0, 0, W, H, &rc), ms_since(&t0));
    fbink_wait_for_complete(fbfd, LAST_MARKER);
    printf("pattern up, tap the 4 corners slowly, one at a time\n");
    fflush(stdout);

    int efd = open("/dev/input/event1", O_RDONLY | O_NONBLOCK);
    if (efd < 0) {
        printf("open event1 failed\n");
        return 1;
    }
    if (ioctl(efd, EVIOCGRAB, 1) < 0)
        printf("EVIOCGRAB failed: %s\n", strerror(errno));

    int cur_slot = 0, down = 0, taps = 0;
    int sx[MAX_SLOTS] = {0}, sy[MAX_SLOTS] = {0}, sid[MAX_SLOTS];
    for (int i = 0; i < MAX_SLOTS; i++)
        sid[i] = -1;
    int last_x = -1, last_y = -1;
    long last_report = 0, next_beat = 20000;

    while (ms_since(&t0) < (long)wait_s * 1000 && taps < TAPS_WANTED) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(efd, &fds);
        struct timeval tv = {0, 200000};
        if (select(efd + 1, &fds, NULL, NULL, &tv) <= 0) {
            // fallback lift detection: a contact that stopped reporting for 300 ms was lifted
            if (down && last_x >= 0 && last_y >= 0 && ms_since(&t0) - last_report > 300) {
                down = 0;
                taps++;
                printf("TAP %d: raw x=%d y=%d (lift by timeout)\n", taps, last_x, last_y);
                disk(last_x, last_y, 25, 0);
                FBInkConfig mc = cfg;
                mc.no_refresh = true;
                fbink_print_raw_data(fbfd, img, W, H, (size_t)W * H, 0, 0, &mc);
                FBInkConfig ac = cfg;
                ac.wfm_mode = WFM_A2;
                fbink_refresh(fbfd, 0, 0, W, H, &ac);
                fbink_wait_for_complete(fbfd, LAST_MARKER);
                fflush(stdout);
                last_x = last_y = -1;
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
                switch (ev.code) {
                    case ABS_MT_SLOT:
                        if (ev.value >= 0 && ev.value < MAX_SLOTS)
                            cur_slot = ev.value;
                        break;
                    case ABS_MT_TRACKING_ID:
                        if (ev.value < 0) {
                            // this slot lifted
                            if (cur_slot == 0 || sid[cur_slot] >= 0) {
                                int lx = sx[cur_slot], ly = sy[cur_slot];
                                if (lx >= 0 && ly >= 0 && sid[cur_slot] >= 0) {
                                    taps++;
                                    printf("TAP %d: raw x=%d y=%d (tracking id lift, slot %d)\n", taps, lx, ly,
                                           cur_slot);
                                    disk(lx, ly, 25, 0);
                                    FBInkConfig mc = cfg;
                                    mc.no_refresh = true;
                                    fbink_print_raw_data(fbfd, img, W, H, (size_t)W * H, 0, 0, &mc);
                                    FBInkConfig ac = cfg;
                                    ac.wfm_mode = WFM_A2;
                                    fbink_refresh(fbfd, 0, 0, W, H, &ac);
                                    fbink_wait_for_complete(fbfd, LAST_MARKER);
                                    fflush(stdout);
                                }
                                sid[cur_slot] = -1;
                            }
                        } else {
                            sid[cur_slot] = ev.value;
                            down = 1;
                        }
                        break;
                    case ABS_MT_POSITION_X:
                        sx[cur_slot] = ev.value;
                        last_x = ev.value;
                        break;
                    case ABS_MT_POSITION_Y:
                        sy[cur_slot] = ev.value;
                        last_y = ev.value;
                        break;
                    default:
                        break;
                }
            } else if (ev.type == EV_SYN && ev.code == SYN_REPORT) {
                last_report = ms_since(&t0);
                if (down)
                    last_x = sx[cur_slot] >= 0 ? sx[cur_slot] : last_x,
                    last_y = sy[cur_slot] >= 0 ? sy[cur_slot] : last_y;
            }
        }
    }

    ioctl(efd, EVIOCGRAB, 0);
    close(efd);
    printf("done: %d tap(s)\n", taps);
    sleep(2);

    fbink_cls(fbfd, &cfg, NULL, true);
    fbink_refresh(fbfd, 0, 0, W, H, &rc);
    fbink_wait_for_complete(fbfd, LAST_MARKER);
    fbink_close(fbfd);
    return 0;
}
