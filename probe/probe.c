// kindleprobe - dump the kernel/framebuffer/input/frontlight facts the QPA plugin has to work with.
// Read-only: nothing is written to /dev/fb0, so it cannot leave the panel in a dirty state.
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/fb.h>
#include <linux/input.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <unistd.h>

static void catfile(const char *path, const char *label)
{
    char buf[512];
    FILE *f = fopen(path, "r");
    if (!f) {
        printf("%-28s : <missing> (%s)\n", label, strerror(errno));
        return;
    }
    if (fgets(buf, sizeof buf, f)) {
        size_t n = strlen(buf);
        while (n && (buf[n - 1] == '\n' || buf[n - 1] == '\r'))
            buf[--n] = 0;
        printf("%-28s : %s\n", label, buf);
    } else {
        printf("%-28s : <empty>\n", label);
    }
    fclose(f);
}

static void print_dir(const char *path)
{
    DIR *d = opendir(path);
    struct dirent *e;
    if (!d) {
        printf("%-28s : <missing> (%s)\n", path, strerror(errno));
        return;
    }
    printf("%-28s :", path);
    while ((e = readdir(d))) {
        if (e->d_name[0] == '.')
            continue;
        printf(" %s", e->d_name);
    }
    printf("\n");
    closedir(d);
}

static const char *fb_bits(__u32 bpp)
{
    (void)bpp;
    return "";
}

int main(void)
{
    struct utsname u;
    if (!uname(&u))
        printf("uname                        : %s %s %s %s\n", u.sysname, u.release, u.version, u.machine);

    catfile("/proc/device-tree/model", "device-tree model");
    catfile("/proc/usid", "usid");
    catfile("/etc/version.txt", "etc/version.txt");
    catfile("/system/version.txt", "system/version.txt");
    catfile("/sys/class/backlight/max77696-bl/brightness", "fl max77696-bl");

    // /proc/cpuinfo: show the interesting lines only
    {
        FILE *f = fopen("/proc/cpuinfo", "r");
        char line[512];
        if (f) {
            while (fgets(line, sizeof line, f)) {
                if (!strncmp(line, "Hardware", 8) || !strncmp(line, "Processor", 9) ||
                    !strncmp(line, "model name", 10) || !strncmp(line, "Features", 8))
                    printf("cpuinfo                      : %s", line);
            }
            fclose(f);
        } else {
            printf("cpuinfo                      : <missing>\n");
        }
    }

    // framebuffer
    int fd = open("/dev/fb0", O_RDONLY);
    if (fd < 0) {
        printf("/dev/fb0                     : open failed: %s\n", strerror(errno));
    } else {
        struct fb_var_screeninfo vi;
        struct fb_fix_screeninfo fi;
        if (!ioctl(fd, FBIOGET_VSCREENINFO, &vi)) {
            printf("fb var                       : %ux%u virtual %ux%u bpp=%u\n", vi.xres, vi.yres,
                   vi.xres_virtual, vi.yres_virtual, vi.bits_per_pixel);
            printf("fb offsets                   : xoffset=%u yoffset=%u rotate=%u grayscale=%u\n",
                   vi.xoffset, vi.yoffset, vi.rotate, vi.grayscale);
            printf("fb bitfields                 : r{%u,%u} g{%u,%u} b{%u,%u} a{%u,%u}%s\n", vi.red.offset,
                   vi.red.length, vi.green.offset, vi.green.length, vi.blue.offset, vi.blue.length,
                   vi.transp.offset, vi.transp.length, fb_bits(vi.bits_per_pixel));
        } else {
            printf("fb var                       : ioctl failed: %s\n", strerror(errno));
        }
        if (!ioctl(fd, FBIOGET_FSCREENINFO, &fi)) {
            printf("fb fix                       : id=%.16s smem_len=%u line_length=%u\n", fi.id,
                   fi.smem_len, fi.line_length);
            printf("fb fix 2                     : type=%u visual=%u accel=%u\n", fi.type, fi.visual,
                   fi.accel);
        } else {
            printf("fb fix                       : ioctl failed: %s\n", strerror(errno));
        }
        close(fd);
    }

    print_dir("/dev/graphics");
    print_dir("/sys/class/graphics");
    print_dir("/sys/class/backlight");
    print_dir("/sys/class/leds");
    print_dir("/dev/input");

    // backlight / led candidates with their values
    {
        const char *paths[] = {
            "/sys/class/backlight/bl/brightness",          "/sys/class/backlight/bl/max_brightness",
            "/sys/class/backlight/fp9967-bl0/brightness",  "/sys/class/backlight/fp9967-bl0/max_brightness",
            "/sys/class/backlight/fp9967-bl3/brightness",  "/sys/class/backlight/fp9967-bl3/max_brightness",
            "/sys/class/backlight/max77696-bl/brightness", "/sys/class/backlight/max77696-bl/max_brightness",
            "/sys/class/backlight/lm3697-bl1/brightness",  "/sys/class/backlight/lm3697-bl1/max_brightness",
            NULL
        };
        for (int i = 0; paths[i]; i++)
            catfile(paths[i], paths[i]);
    }

    // input devices: name + capabilities of the ones that look like touch/keys
    for (int i = 0; i < 8; i++) {
        char path[64], name[256] = {0};
        unsigned long absbits[(ABS_MAX / (8 * sizeof(long))) + 1] = {0};
        unsigned long keybits[(KEY_MAX / (8 * sizeof(long))) + 1] = {0};
        snprintf(path, sizeof path, "/dev/input/event%d", i);
        int efd = open(path, O_RDONLY | O_NONBLOCK);
        if (efd < 0)
            continue;
        ioctl(efd, EVIOCGNAME(sizeof name - 1), name);
        ioctl(efd, EVIOCGBIT(EV_ABS, sizeof absbits), absbits);
        ioctl(efd, EVIOCGBIT(EV_KEY, sizeof keybits), keybits);
#define HAS(bits, bit) (!!((bits)[(bit) / (8 * sizeof(long))] & (1UL << ((bit) % (8 * sizeof(long))))))
        printf("%-28s : name=\"%s\" ABS_X=%d MT_X=%d KEY_POWER=%d\n", path, name,
               HAS(absbits, ABS_X), HAS(absbits, ABS_MT_POSITION_X), HAS(keybits, KEY_POWER));
#undef HAS
        close(efd);
    }

    catfile("/sys/power/state", "power state");
    catfile("/sys/power/state-extended", "power state-extended");
    catfile("/sys/class/rtc/rtc0/wakealarm", "rtc0 wakealarm");
    catfile("/sys/class/power_supply/max77696-battery/capacity", "battery capacity");
    catfile("/sys/class/power_supply/max77696-battery/status", "battery status");
    catfile("/proc/meminfo->MemTotal", "meminfo");
    {
        FILE *f = fopen("/proc/meminfo", "r");
        char line[256];
        if (f) {
            if (fgets(line, sizeof line, f))
                printf("%-28s : %s", "MemTotal", line);
            fclose(f);
        }
    }

    // lipc usage: what a Kindle-side process sees
    printf("--- lipc:\n");
    fflush(stdout);
    system("for p in com.lab126.powerd com.lab126.wifid com.lab126.volumd; do "
           "echo \"lipc-get-prop $p battLevel/flIntensity/flWarmth:\"; "
           "lipc-get-prop $p flIntensity 2>&1 | head -1; "
           "lipc-get-prop $p flWarmth 2>&1 | head -1; done");
    printf("--- internals:\n");
    fflush(stdout);
    system("echo 'framework:'; status lab126 2>/dev/null | head -5 || echo 'no /sbin/status';");
    system("command -v lipc-get-prop lipc-set-prop fbink stop framework 2>&1 | head -8");

    printf("probe done\n");
    return 0;
}
