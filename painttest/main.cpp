#include <QApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QFont>
#include <QFontDatabase>
#include <QImage>
#include <QLabel>
#include <QPainter>
#include <QScreen>
#include <QTimer>
#include <QVBoxLayout>
#include <QWidget>
#include <QDebug>

// Minimal paint test for the kindle QPA plugin: no stylesheets, no resources, no fonts fetched
// from anywhere unusual - just shapes, solid fills and a string. If this shows up correctly the
// plugin, FBInk refresh path and input mapping are all fine and the problem is inside the app.
class PaintTest : public QWidget
{
public:
    PaintTest()
    {
        setWindowTitle(QStringLiteral("kindle paint test"));
        setStyleSheet(QStringLiteral("background: white;"));
        if (QScreen *s = screen())
            qDebug() << "screen:" << s->geometry() << "dpr:" << devicePixelRatio()
                     << "depth:" << s->depth();
        qDebug() << "font families:" << QFontDatabase::families();
        QTimer::singleShot(200, this, [this] { update(); });
        QTimer::singleShot(60000, qApp, &QApplication::quit);
    }

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        const QRect r = rect();
        qDebug() << "paintEvent on" << r;

        p.fillRect(r, Qt::white);
        p.setRenderHint(QPainter::Antialiasing, false);

        // frame: 10 px black border, so clipping errors are obvious
        p.setPen(QPen(Qt::black, 10));
        p.drawRect(r.adjusted(5, 5, -5, -5));

        // four corner markers of different size, reveals rotation and flip mistakes
        p.fillRect(20, 20, 120, 120, Qt::black);
        p.fillRect(r.width() - 80, 20, 60, 60, Qt::black);
        p.fillRect(r.width() - 160, r.height() - 160, 140, 140, Qt::black);

        // grey ramp in 8 steps: shows whether we get 8bpp depth or just 1-bit dithering
        for (int i = 0; i < 8; i++) {
            const int v = i * 255 / 7;
            p.fillRect(20 + i * (r.width() - 40) / 8, r.height() / 2, (r.width() - 40) / 8, 120,
                       QColor(v, v, v));
        }

        // text: if the font database is empty this stays blank, which is itself the diagnosis
        QFont f = p.font();
        f.setPointSize(64);
        f.setBold(true);
        p.setFont(f);
        p.setPen(Qt::black);
        p.drawText(QRect(0, r.height() / 3, r.width(), 200), Qt::AlignCenter,
                   QStringLiteral("KINDLE 12345"));

        f.setPointSize(28);
        p.setFont(f);
        p.drawText(QRect(0, r.height() - 220, r.width(), 120), Qt::AlignCenter,
                   QStringLiteral("tap the screen, dots should appear"));

        for (const QPoint &pt : m_taps)
            p.fillRect(pt.x() - 25, pt.y() - 25, 50, 50, Qt::black);
    }

    void mousePressEvent(QMouseEvent *e) override
    {
        m_taps.append(e->position().toPoint());
        qDebug() << "tap at" << e->position().toPoint();
        update();
    }

    void keyPressEvent(QKeyEvent *e) override
    {
        qDebug() << "key" << e->key();
        qApp->quit();
    }

private:
    QList<QPoint> m_taps;
};

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    qDebug() << "platform:" << QApplication::platformName();
    PaintTest w;
    w.showFullScreen();
    return app.exec();
}
