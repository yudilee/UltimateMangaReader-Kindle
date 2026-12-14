#include "kobodevicedescriptor.h"

#include <QDebug>
#include <QFileInfo>

// Kindle build of the descriptor.
//
// The Kobo path probes /sys/... model numbers and an internal device table; none of that exists
// on a Kindle. What we do have, measured on a Paperwhite 5 (FW 5.19.2):
//   * /proc/cpuinfo "Hardware: MT8110 Bellatrix" (MediaTek), panel 1236x1648 at 8bpp grayscale
//   * touch panel /dev/input/event1 "pt_mt", MT protocol B, raw coordinates == framebuffer
//     coordinates (calibrated by tapping four painted shapes: no swap, no inversion)
//   * the only key is the power button on /dev/input/event0 "bd71828-pwrkey"
//   * frontlight /sys/class/backlight/fp9966-bl0 (white) + fp9966-bl1 (amber), no mixer
//   * battery through lipc com.lab126.powerd battLevel (no max77696-battery node here)

static QString readFirstLine(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};
    return QString::fromLatin1(f.readLine()).trimmed();
}

static int readIntOrDefault(const QString &path, int fallback)
{
    bool ok = false;
    const int v = readFirstLine(path).toInt(&ok);
    return ok ? v : fallback;
}

static QString cpuinfoHardware()
{
    QFile f(QStringLiteral("/proc/cpuinfo"));
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};
    // readAll(), not an atEnd() loop: procfs reports a size of 0, so a QFile atEnd() is true before
    // the first read and the model string never arrived (the device logged hardware: "").
    const QList<QByteArray> lines = f.readAll().split('\n');
    for (const QByteArray &raw : lines) {
        const QString line = QString::fromLatin1(raw);
        if (line.startsWith(QStringLiteral("Hardware"))) {
            const int colon = line.indexOf(QLatin1Char(':'));
            if (colon >= 0)
                return line.mid(colon + 1).trimmed();
        }
    }
    return {};
}

KoboDeviceDescriptor determineDevice(bool debug)
{
    KoboDeviceDescriptor descriptor;

    const QString hardware = cpuinfoHardware();
    const bool isBellatrix = hardware.contains(QStringLiteral("MT8110"), Qt::CaseInsensitive);

    descriptor.device = KoboUnknown;
    descriptor.modelName = isBellatrix ? QStringLiteral("Kindle Paperwhite 5") : QStringLiteral("Kindle");
    descriptor.mark = 6;
    descriptor.dpi = 300;
    // real values are filled in from FBInk once the framebuffer is open; these are the fallback
    descriptor.width = 1236;
    descriptor.height = 1648;
    descriptor.physicalWidth = 104.6;   // mm, 1236 px at 300 dpi
    descriptor.physicalHeight = 139.5;  // mm, 1648 px at 300 dpi

    descriptor.hasKeys = false;         // power button only, no page keys
    descriptor.canToggleChargingLED = false;
    descriptor.isREAGL = false;
    descriptor.hasGSensor = false;

    // identity mapping: with FBInk driving the panel, raw touch coordinates are already
    // framebuffer coordinates on this device (four-point calibration, +-20 px fingertip error)
    descriptor.touchscreenSettings.swapXY = false;
    descriptor.touchscreenSettings.invertX = false;
    descriptor.touchscreenSettings.invertY = false;
    descriptor.touchscreenSettings.hasMultitouch = true;

    descriptor.frontlightSettings.hasFrontLight = true;
    descriptor.frontlightSettings.frontlightDevWhite =
        QStringLiteral("/sys/class/backlight/fp9966-bl0/brightness");
    const int whiteMax =
        readIntOrDefault(QStringLiteral("/sys/class/backlight/fp9966-bl0/max_brightness"), 255);
    descriptor.frontlightSettings.frontlightMin = 0;
    descriptor.frontlightSettings.frontlightMax = whiteMax > 0 ? whiteMax : 255;
    descriptor.frontlightSettings.hasNaturalLight = true;
    descriptor.frontlightSettings.hasNaturalLightMixer = false;
    descriptor.frontlightSettings.naturalLightInverted = false;
    descriptor.frontlightSettings.naturalLightMin = 0;
    const int amberMax =
        readIntOrDefault(QStringLiteral("/sys/class/backlight/fp9966-bl1/max_brightness"), whiteMax);
    descriptor.frontlightSettings.naturalLightMax =
        amberMax > 0 ? amberMax : descriptor.frontlightSettings.frontlightMax;
    descriptor.frontlightSettings.frontlightDevRed =
        QStringLiteral("/sys/class/backlight/fp9966-bl1/brightness");
    descriptor.frontlightSettings.frontlightDevGreen = QString();
    descriptor.frontlightSettings.frontlightDevMixer = QString();

    descriptor.batterySysfs = QStringLiteral("/sys/class/power_supply/max77696-battery");
    descriptor.ntxDev = QStringLiteral("null");
    descriptor.touchDev = QStringLiteral("/dev/input/event1");
    descriptor.powerDev = QStringLiteral("null");

    descriptor.isMTK = true;
    descriptor.hasColorPanel = false;
    descriptor.hasStylus = false;
    descriptor.codeName = QStringLiteral("Bellatrix");
    descriptor.platform = QStringLiteral("kindle");

    if (debug) {
        qDebug() << "kindle device:" << descriptor.modelName << "hardware:" << hardware
                 << "touch:" << descriptor.touchDev
                 << "frontlight max:" << descriptor.frontlightSettings.frontlightMax
                 << "natural max:" << descriptor.frontlightSettings.naturalLightMax;
    }

    return descriptor;
}
