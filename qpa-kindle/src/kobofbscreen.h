#ifndef QKOBOFBSCREEN_H
#define QKOBOFBSCREEN_H

#include <QtFbSupport/private/qfbscreen_p.h>

#include "dither.h"
#include "einkenums.h"
#include "fbink.h"
#include "kobodevicedescriptor.h"

class QPainter;

class KoboFbScreen : public QFbScreen
{
    Q_OBJECT
public:
    KoboFbScreen(const QStringList &args, KoboDeviceDescriptor *koboDevice);
    ~KoboFbScreen();

    bool initialize() override;

    QDpi logicalDpi() const override;
    QDpi logicalBaseDpi() const override;

    void setFullScreenRefreshMode(WaveForm waveform);
    // 1 would flash on every page sized update, 4 is the default (the e-reader convention).
    void setFlashCadence(int updates) { mFlashCadence = qMax(1, updates); }

    void clearScreen(bool waitForCompleted);

    void enableDithering(bool softwareDithering, bool hardwareDithering);

    void doManualRefresh(const QRect &region);

    bool setScreenRotation(ScreenRotation r, int bpp = 8);

    ScreenRotation getScreenRotation();

    FBInkConfig *getFBInkConfig();
    FBInkState *getFBInkState();

    QRegion doRedraw() override;

private:
    void ditherRegionToFramebuffer(const QRect &region);
    bool canSoftwareDither() const;
    bool drawFromWindow(const QRect &region, bool dither);

    KoboDeviceDescriptor *koboDevice;

    QStringList mArgs;
    int mFbFd;
    bool debug;
    bool profile;

    QImage mFbScreenImage;
    int mBytesPerLine;

    QPainter *mBlitter;

    FBInkState fbink_state;

    struct
    {
        unsigned char *bufferPtr;
        size_t bufferSize;
    } memmapInfo;

    FBInkConfig fbink_cfg;

    bool mFirstFrame = true;
    // Ghosting: page sized partial updates leave the previous page behind, so every few of them get a
    // flashing GC16 pass, and a drag (A2/DU) is followed by one full flashing pass.
    int mContentUpdates = 0;
    // How many page sized partial updates go by before one flashing pass (settable from the app).
    int mFlashCadence = 4;
    bool mClearAfterFast = false;
    bool waitForRefresh;
    bool useHardwareDithering;
    bool useSoftwareDithering;

    WFM_MODE_INDEX_T waveFormFullscreen;
    WFM_MODE_INDEX_T waveFormPartial;
    WFM_MODE_INDEX_T waveFormFast;

    int requestedBpp;
    int logicalDpiTarget;

    uint32_t originalRotation;
    uint32_t originalBpp;
};

#endif  // QKOBOFBSCREEN_H
