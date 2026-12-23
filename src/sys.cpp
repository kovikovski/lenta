#include "sys.h"
#include <QDir>
#include <QFile>
#include <QHash>
#include <QImageReader>
#include <QSaveFile>
#include <QStandardPaths>
#include <algorithm>
#ifdef Q_OS_WIN
#include <QAbstractNativeEventFilter>
#include <QCoreApplication>
#include <windows.h>
#endif

static QString ready(QString path) { QDir().mkpath(path); return QDir::cleanPath(path); }

QString Sys::dataDir() {
    static const QString dir = ready(qEnvironmentVariable("LENTA_DATA", QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation)));
    return dir;
}
QString Sys::musicDir() {
    return QDir::cleanPath(qEnvironmentVariable("LENTA_MUSIC", QStandardPaths::writableLocation(QStandardPaths::MusicLocation)));
}
QString Sys::padDir() {
    static const QString dir = ready(qEnvironmentVariable("LENTA_PAD", QStandardPaths::writableLocation(QStandardPaths::MusicLocation) + QStringLiteral("/Саундпад")));
    return dir;
}
QString Sys::read(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
bool Sys::write(const QString &path, const QByteArray &body) {
    QSaveFile f(path);
    return f.open(QIODevice::WriteOnly) && f.write(body) == body.size() && f.commit();
}

// 16 самых частых цветов обложки
QVariantList Sys::palette(const QString &image) const {
    QImageReader reader(image);
    reader.setDecideFormatFromContent(true);
    const QImage img = reader.read().scaled(64, 64, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    struct Sum { int n = 0; qint64 r = 0, g = 0, b = 0; };
    QHash<int, Sum> box;
    for (int y = 0; y < img.height(); y++)
        for (int x = 0; x < img.width(); x++) {
            const QRgb c = img.pixel(x, y);
            Sum &s = box[(qRed(c) >> 5) << 6 | (qGreen(c) >> 5) << 3 | qBlue(c) >> 5];
            s.n++; s.r += qRed(c); s.g += qGreen(c); s.b += qBlue(c);
        }
    QList<Sum> top = box.values();
    std::sort(top.begin(), top.end(), [](const Sum &a, const Sum &b) { return a.n > b.n; });
    QVariantList out;
    for (const Sum &s : top.first(std::min<qsizetype>(16, top.size())))
        out << QColor(int(s.r / s.n), int(s.g / s.n), int(s.b / s.n));
    return out;
}

#ifdef Q_OS_WIN
struct KeyFilter : QAbstractNativeEventFilter {
    Hotkeys *keys;
    bool nativeEventFilter(const QByteArray &, void *message, qintptr *) override {
        const MSG *m = static_cast<MSG *>(message);
        if (m->message != WM_HOTKEY || m->wParam < 0x4C00 || m->wParam > 0x4C09) return false;
        emit keys->pressed(int(m->wParam - 0x4C00));
        return true;
    }
};
Hotkeys::Hotkeys(QObject *parent) : QObject(parent) {
    auto *f = new KeyFilter;
    f->keys = this;
    m_filter = f;
    qApp->installNativeEventFilter(f);
    QStringList busy;
    for (int i = 0; i < 10; i++)
        if (!RegisterHotKey(nullptr, 0x4C00 + i, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, '0' + i)) busy << QString::number(i);
    m_missing = busy.join(", ");
}
Hotkeys::~Hotkeys() {
    for (int i = 0; i < 10; i++) UnregisterHotKey(nullptr, 0x4C00 + i);
    delete static_cast<KeyFilter *>(m_filter);
}
#else
Hotkeys::Hotkeys(QObject *parent) : QObject(parent) {}
Hotkeys::~Hotkeys() = default;
#endif
