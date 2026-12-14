TARGET = kindle

TEMPLATE = lib
CONFIG += plugin c++17

DEFINES += QT_NO_FOREACH

# Kindle (PW5, arm-kindlehf). Differences from the Kobo build:
#   * FBInk is built with KINDLE=true, and with IMAGE+DRAWING (a MINIMAL build compiles
#     fbink_print_raw_data out, which is how the first gate run painted nothing)
#   * no FBINK_FOR_KOBO: that define selects Kobo-only code paths inside FBInk
QMAKE_CXXFLAGS += -Wno-missing-field-initializers
QMAKE_CXXFLAGS += -Wno-error=implicit-function-declaration

QMAKE_RPATHDIR += ../../lib

QT += core-private gui-private fb_support-private

INCLUDEPATH += $$PWD/src

FBINK_DIR = $$PWD/FBInk
INCLUDEPATH += $$FBINK_DIR
FBINK_OUT_DIR = Release
FBINK_LIB = $$FBINK_DIR/$$FBINK_OUT_DIR/libfbink.a

FBINK_CROSS_COMPILE = $$replace(QMAKE_CC, gcc$, )

fbink.target = $$FBINK_LIB
fbink.commands = $(MAKE) -C $$FBINK_DIR CROSS_COMPILE=$$FBINK_CROSS_COMPILE IMAGE=1 DRAWING=1 INPUT=1 KINDLE=true pic
fbink.depends = FORCE
fbinkclean.commands = $(MAKE) -C $$FBINK_DIR distclean
QMAKE_EXTRA_TARGETS += fbink fbinkclean
PRE_TARGETDEPS += $$FBINK_LIB

LIBS += $$FBINK_LIB -lm

SOURCES += src/main.cpp \
    src/dither.cpp \
    src/kindledevicedescriptor.cpp \
    src/koboinputmanager.cpp \
    src/kobokeyhandler.cpp \
    src/kobotouchhandler.cpp \
    src/kobofbscreen.cpp \
    src/koboplatformadditions.cpp \
    src/koboplatformintegration.cpp \
    src/kobowifimanager.cpp

HEADERS += src/dither.h \
    src/einkenums.h \
    src/kobodevicedescriptor.h \
    src/koboinputmanager.h \
    src/kobokeyhandler.h \
    src/kobotouchhandler.h \
    src/kobofbscreen.h \
    src/koboplatformadditions.h \
    src/koboplatformfunctions.h \
    src/koboplatformintegration.h \
    src/kobowifimanager.h

RESOURCES += Resources.qrc

DESTDIR = $$OUT_PWD/plugins/platforms
