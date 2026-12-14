// kindlegat v2 - display + touch gate for the MT8110 panel, via FBInk (image + drawing enabled).
// Differences from v1: full-screen pattern, EVIOCGRAB on the touch panel, heartbeats so the log
// distinguishes "nobody tapped" from "no events arrived", and a marker + fast A2 refresh on tap.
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

static int W, H;
static unsigned char *img;

static void px(int x, int y, unsigned char v)
{
    if (x >= 0 && y >= 0 && x < W && y < H)
        img[y * W + x] = v;
}

static void fill(int v) { memset(img, v, (size_t)W * H); }

static void rect(int x0, int y0, int x1, int y1, unsigned char v)
{
    for (int y = y0; y < y1; y++)
        for (int x = x0; x < x1; x++)
            px(x, y, v);
}

static void pattern(void)
{
    fill(0xFF);
    int h = H;

    // four labelled bands: grey ramp, 1:1 checker, 4x4 checker, bold stripes + diagonal
    for (int y = 0; y < h / 6; y++)
        for (int x = 0; x < W; x++)
            px(x, y, (unsigned char)((x * 8 / W) * 36));

    for (int y = h / 6; y < 2 * h / 6; y++)
        for (int x = 0; x < W; x++)
            px(x, y, ((x + y) & 1) ? 0 : 0xFF);

    for (int y = 2 * h / 6; y < 3 * h / 6; y++)
        for (int x = 0; x < W; x++) {
            int bx = x / 6, by = (y - 2 * h / 6) / 6;
            px(x, y, ((bx + by) & 1) ? 0 : 0xFF);
        }

    for (int y = 3 * h / 6; y < 4 * h / 6; y++)
        for (int x = 0; x < W; x++)
            px(x, y, (x / 40 % 2) ? 0 : 0xFF);

    // frame + diagonal: frame reveals clipping, diagonal reveals rotation direction
    for (int t = 0; t < 8; t++) {
        rect(0, t, W, t + 1, 0);
        rect(0, h - 1 - t, W, h - t, 0);
        rect(t, 0, t + 1, h, 0);
        rect(W - 1 - t, 0, W - t, h, 0);
    }
    for (int i = 0; i < (W < h ? W : h) - 16; i++)
        px(8 + i, 8 + i, 0);

    // target box in the middle, where the user is asked to tap
    int cx = W / 2, cy = 5 * h / 8, r = 90;
    for (int a = 0; a < 360; a += 3) {
        double rad = a * 3.14159265 / 180.0;
        px(cx + (int)(r * 0.866 * cos(rad) * 1.0), cy + (int)(r * 0.866 * sin(rad)), 0);
        px(cx + (int)((r - 8) * 0.866 * cos(rad)), cy + (int)((r - 8) * 0.866 * sin(rad)), 0);
    }
    rect(cx - 6, cy - 6, cx + 6, cy + 6, 0);
}

static long ms_since(const struct timespec *t0)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (t.tv_sec - t0->tv_sec) * 1000L + (t.tv_nsec - t0->tv_nsec) / 1000000L;
}

int main(int argc, char **argv)
{
    int wait_s = (argc > 1) ? atoi(argv[1]) : 90;
    struct timespec t0;
    clock_gettime(CLOCK_MONOTONIC, &t0);

    FBInkConfig cfg = {0};
    cfg.is_quiet = true;

    int fbfd = fbink_open();
    if (fbfd < 0) {
        printf("fbink_open failed: %d\n", fbfd);
        return 1;
    }
    if (fbink_init(fbfd, &cfg) != EXIT_SUCCESS) {
        printf("fbink_init failed\n");
        return 1;
    }
    FBInkState st = {0};
    fbink_get_state(&cfg, &st);
    W = st.screen_width;
    H = st.screen_height;
    printf("state: %dx%d bpp=%u stride=%u rota=%u (%ld ms)\n", W, H, st.bpp, st.scanline_stride,
           st.current_rota, ms_since(&t0));
    if (st.bpp != 8) {
        printf("unexpected bpp %u, aborting\n", st.bpp);
        return 1;
    }

    img = malloc((size_t)W * H);
    if (!img) {
        printf("oom\n");
        return 1;
    }
    pattern();

    FBInkConfig pc = cfg;
    pc.no_refresh = true;
    int rv = fbink_print_raw_data(fbfd, img, W, H, (size_t)W * H, 0, 0, &pc);
    printf("print_raw_data: rv=%d (%ld ms)\n", rv, ms_since(&t0));
    FBInkConfig rc = cfg;
    rc.wfm_mode = WFM_GC16;
    rv = fbink_refresh(fbfd, 0, 0, W, H, &rc);
    printf("refresh GC16: rv=%d (%ld ms)\n", rv, ms_since(&t0));
    fbink_wait_for_complete(fbfd, LAST_MARKER);
    printf("pattern on screen, tap the circle (%ld ms)\n", ms_since(&t0));
    fflush(stdout);

    int efd = open("/dev/input/event1", O_RDONLY | O_NONBLOCK);
    if (efd < 0) {
        printf("open event1 failed: %s\n", strerror(errno));
        return 1;
    }
    if (ioctl(efd, EVIOCGRAB, 1) < 0)
        printf("EVIOCGRAB failed: %s (events may go to the framework)\n", strerror(errno));
    else
        printf("touch device grabbed\n");
    fflush(stdout);

    int tx = -1, ty = -1, tapped = 0, events = 0;
    long next_beat = 5000;
    while (ms_since(&t0) < (long)wait_s * 1000) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(efd, &fds);
        struct timeval tv = {1, 0};
        if (select(efd + 1, &fds, NULL, NULL, &tv) <= 0) {
            if (ms_since(&t0) > next_beat) {
                printf("... waiting, %ld ms, events so far: %d\n", ms_since(&t0), events);
                fflush(stdout);
                next_beat += 15000;
            }
            continue;
        }
        struct input_event ev;
        ssize_t n;
        while ((n = read(efd, &ev, sizeof ev)) == (ssize_t)sizeof ev) {
            events++;
            if (ev.type == EV_ABS) {
                if (ev.code == ABS_MT_POSITION_X)
                    tx = ev.value;
                else if (ev.code == ABS_MT_POSITION_Y)
                    ty = ev.value;
            } else if (ev.type == EV_KEY && ev.code == BTN_TOUCH && ev.value == 0 && tx >= 0 && ty >= 0) {
                tapped = 1;
                break;
            } else if (ev.type == EV_SYN && ev.code == SYN_REPORT && tx >= 0 && ty >= 0) {
                printf("touch report: raw x=%d y=%d (%ld ms)\n", tx, ty, ms_since(&t0));
                fflush(stdout);
            }
        }
        if (tapped)
            break;
    }

    ioctl(efd, EVIOCGRAB, 0);
    close(efd);

    if (!tapped) {
        printf("no touch lift detected in %d s (events seen: %d)\n", wait_s, events);
    } else {
        printf("TAP: raw x=%d y=%d\n", tx, ty);
        fill(0xFF);
        int mx = tx < W ? tx : W - 1, my = ty < H ? ty : H - 1;
        for (int dy = -30; dy <= 30; dy++)
            for (int dx = -30; dx <= 30; dx++)
                if (dx * dx + dy * dy <= 900)
                    px(mx + dx, my + dy, 0);
        FBInkConfig mc = cfg;
        mc.no_refresh = true;
        fbink_print_raw_data(fbfd, img, W, H, (size_t)W * H, 0, 0, &mc);
        FBInkConfig ac = cfg;
        ac.wfm_mode = WFM_A2;
        fbink_refresh(fbfd, 0, 0, W, H, &ac);
        fbink_wait_for_complete(fbfd, LAST_MARKER);
        printf("marker painted at %d,%d (%ld ms)\n", mx, my, ms_since(&t0));
        sleep(4);
    }

    fbink_cls(fbfd, &cfg, NULL, true);
    fbink_refresh(fbfd, 0, 0, W, H, &rc);
    fbink_wait_for_complete(fbfd, LAST_MARKER);
    fbink_close(fbfd);
    printf("gate v2 done (%ld ms)\n", ms_since(&t0));
    return tapped ? 0 : 2;
}
