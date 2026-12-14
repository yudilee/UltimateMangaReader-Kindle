#include "koboplatformadditions.h"

#include <fcntl.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#include <QCoreApplication>
#include <QDir>
#include <QProcess>
#include <QTextStream>
#include <cmath>
#include <string>

QString str_from_file(const QString& fileName)
{
    QString result;
    QFile file(fileName);
    if (file.open(QIODevice::ReadOnly | QIODevice::Text))
    {
        QTextStream in(&file);
        result = in.readLine().trimmed();
    }
    return result;
}

int int_from_file(const QString& fileName)
{
    return str_from_file(fileName).toInt();
}

static void write_light_value(const QString& file, int value)
{
    QFile f(file);
    if (f.open(QIODevice::WriteOnly))
    {
        f.write(QString::number(value).toLatin1());
        f.flush();
        f.close();
    }
}

static void set_light_value(const QString& dir, int value)
{
    write_light_value(dir + "/bl_power", value > 0 ? 31 : 0);
    write_light_value(dir + "/brightness", value);
}

static bool ntx_io_write(int port, int value)
{
    int fd = -1, retval = -1;
    if ((fd = ::open("/dev/ntx_io", O_RDWR)) != -1)
    {
        retval = ioctl(fd, port, value);
        close(fd);
    }
    return retval != -1;
}

static int ntx_io_read(int port)
{
    int fd = -1, retval = -1, output;
    if ((fd = ::open("/dev/ntx_io", O_RDWR)) != -1)
    {
        retval = ioctl(fd, port, &output);
        close(fd);
    }

    if (retval == -1)
        return -1;

    return output;
}

// lipc is how the Amazon framework exposes device state; used only on the Kindle build
static QString lipc_get_prop(const char* service, const char* property)
{
    QProcess p;
    p.start(QStringLiteral("lipc-get-prop"), {QString::fromLatin1(service), QString::fromLatin1(property)});
    if (!p.waitForFinished(400))
        return QString();
    return QString::fromLocal8Bit(p.readAllStandardOutput()).trimmed();
}

static bool is_kindle(const KoboDeviceDescriptor& d)
{
    return d.platform == QLatin1String("kindle");
}

KoboPlatformAdditions::KoboPlatformAdditions(QObject* parent, const KoboDeviceDescriptor& device)
    : QObject(parent), device(device)
{
}

int KoboPlatformAdditions::getBatteryLevel() const
{
    if (is_kindle(device))
    {
        bool ok = false;
        const int level = lipc_get_prop("com.lab126.powerd", "battLevel").toInt(&ok);
        if (ok)
            return level;
    }
    return int_from_file(device.batterySysfs + "/capacity");
}

bool KoboPlatformAdditions::isBatteryCharging() const
{
    if (is_kindle(device))
    {
        const QString v = lipc_get_prop("com.lab126.powerd", "isCharging");
        if (!v.isEmpty())
            return v == "1" || v.compare("true", Qt::CaseInsensitive) == 0;
    }
    return str_from_file(device.batterySysfs + "/status") == "Charging";
}

bool KoboPlatformAdditions::isUsbConnected() const
{
    if (is_kindle(device))
    {
        // no ntx_io on a Kindle; charging is the closest signal the framework exposes
        const QString v = lipc_get_prop("com.lab126.powerd", "isCharging");
        return v == "1" || v.compare("true", Qt::CaseInsensitive) == 0;
    }
    return ntx_io_read(108) == 1;
}

void KoboPlatformAdditions::setStatusLedEnabled(bool enabled)
{
    if (is_kindle(device))
        return;  // no charging LED this build can drive
    ntx_io_write(101, enabled ? 1 : 0);
}

void KoboPlatformAdditions::setFrontlightLevel(int val, int temp)
{
    if (!device.frontlightSettings.hasFrontLight)
        return;

    val = qMax(device.frontlightSettings.frontlightMin, qMin(val, device.frontlightSettings.frontlightMax));
    temp = qMax(device.frontlightSettings.naturalLightMin,
                qMin(temp, device.frontlightSettings.naturalLightMax));
    if (is_kindle(device))
    {
        // fp9966-bl0 white + fp9966-bl1 amber, plain 0..max_brightness values
        setNaturalBrightness(val, temp);
    }
    else if (device.frontlightSettings.hasNaturalLight)
    {
        setNaturalBrightness(val, temp);
    }
    else
    {
        ntx_io_write(241, val);
    }
}

void KoboPlatformAdditions::setNaturalBrightness(int brig, int temp)
{
    QString fWhite = device.frontlightSettings.frontlightDevWhite,
            fRed = device.frontlightSettings.frontlightDevRed,
            fGreen = device.frontlightSettings.frontlightDevGreen,
            fMixer = device.frontlightSettings.frontlightDevMixer;

    if (is_kindle(device))
    {
        if (fWhite != "")
            write_light_value(fWhite, brig);
        if (fRed != "")
            write_light_value(fRed, temp);
        return;
    }

    if (device.frontlightSettings.hasNaturalLightMixer)
    {
        // Like KOReader: brightness through /dev/ntx_io when available, the sysfs knob otherwise
        if (!ntx_io_write(241, brig) && fWhite != "")
            write_light_value(fWhite, brig);
        if (fMixer != "")
            write_light_value(fMixer, temp);
    }
    else
    {
        static const int white_gain = 25;
        static const int red_gain = 24;
        static const int green_gain = 24;
        static const int white_offset = -25;
        static const int red_offset = 0;
        static const int green_offset = -65;
        static const double exponent = 0.25;
        double red = 0.0, green = 0.0, white = 0.0;
        if (brig > 0)
        {
            white = std::min(white_gain * pow(brig, exponent) *
                                     pow(device.frontlightSettings.naturalLightMax - temp, exponent) +
                                 white_offset,
                             255.0);
        }
        if (temp > 0)
        {
            red = std::min(red_gain * pow(brig, exponent) * pow(temp, exponent) + red_offset, 255.0);
            green = std::min(green_gain * pow(brig, exponent) * pow(temp, exponent) + green_offset, 255.0);
        }
        white = std::max(white, 0.0);
        red = std::max(red, 0.0);
        green = std::max(green, 0.0);

        if (fWhite != "")
            set_light_value(fWhite, floor(white));
        if (fRed != "")
            set_light_value(fRed, floor(red));
        if (fGreen != "")
            set_light_value(fGreen, floor(green));
    }
}
