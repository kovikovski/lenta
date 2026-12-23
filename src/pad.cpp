#include "pad.h"
#include "sys.h"
#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QRegularExpression>
#include <QSaveFile>
#include <QtConcurrentRun>
#include <QtEndian>
#include <algorithm>
#include <cmath>

static const QStringList kinds = {"mp3", "wav", "ogg", "opus", "flac", "m4a", "aac", "mp4", "webm", "wma"};

static QString freeName(const QDir &dir, const QFileInfo &src) {
    QString out = dir.filePath(src.fileName());
    for (int n = 2; QFile::exists(out); n++) out = dir.filePath(src.completeBaseName() + "-" + QString::number(n) + "." + src.suffix());
    return out;
}

// Поднимает громкие места до -11 дБ, пики мягко прижимает
static void writeLoud(std::vector<float> a, int rate, int channels, const QString &path) {
    const size_t step = std::max<size_t>(1, std::min(a.size(), size_t(rate * channels / 4)));
    std::vector<double> levels;
    for (size_t k = 0; k + step <= a.size(); k += step) {
        double sum = 0;
        for (size_t i = k; i < k + step; i++) sum += double(a[i]) * a[i];
        levels.push_back(std::sqrt(sum / double(step)));
    }
    std::sort(levels.begin(), levels.end());
    const double level = levels.empty() ? 0 : levels[size_t(double(levels.size()) * .9)];
    if (level < 1e-5) return;
    const float gain = float(std::min(std::pow(10., 24. / 20), std::pow(10., -11. / 20) / level));
    QByteArray pcm(qsizetype(a.size() * 2), Qt::Uninitialized);
    for (size_t i = 0; i < a.size(); i++) {
        const float x = a[i] * gain, m = std::abs(x);
        const float y = m > .7f ? .7f + .28f * std::tanh((m - .7f) / .28f) : m;
        qToLittleEndian<qint16>(qint16((x < 0 ? -y : y) * 32767), pcm.data() + i * 2);
    }
    QByteArray head("RIFF....WAVEfmt ................data....", 44);
    head.resize(44);
    auto u32 = [&](int at, quint32 v) { qToLittleEndian(v, head.data() + at); };
    auto u16 = [&](int at, quint16 v) { qToLittleEndian(v, head.data() + at); };
    memcpy(head.data() + 36, "data", 4);
    u32(4, quint32(36 + pcm.size())); u32(16, 16); u16(20, 1); u16(22, quint16(channels));
    u32(24, quint32(rate)); u32(28, quint32(rate * channels * 2)); u16(32, quint16(channels * 2)); u16(34, 16); u32(40, quint32(pcm.size()));
    QDir().mkpath(QFileInfo(path).path());
    Sys::write(path, head + pcm);
}

static QString loudPath(const QString &file) { return Sys::dataDir() + "/loud/" + QFileInfo(file).fileName() + ".wav"; }

PadFolder::PadFolder(QObject *parent) : QObject(parent) {
    m_poll.setInterval(400);
    connect(&m_poll, &QTimer::timeout, this, &PadFolder::check);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, &PadFolder::sync);
    m_watch.addPath(path());

    connect(&m_write, &QFutureWatcher<void>::finished, this, [this] { m_now.clear(); emit louder(); next(); });
}

QString PadFolder::path() const { return Sys::padDir(); }

QString PadFolder::loud(const QString &file) const {
    const QString p = loudPath(file);
    return QFile::exists(p) ? p : QString();
}

void PadFolder::sync() { m_sizes.clear(); m_poll.start(); }

// Файл может ещё копироваться: ждём, пока размеры замрут, 3 секунды никто не пишет и файл открывается
void PadFolder::check() {
    if (!QDir(path()).exists()) QDir().mkpath(path());
    if (m_watch.directories().isEmpty()) m_watch.addPath(path());
    QHash<QString, qint64> now;
    QStringList files;
    bool calm = true;
    for (const QFileInfo &f : QDir(path()).entryInfoList(QDir::Files)) {
        if (!kinds.contains(f.suffix().toLower()) || !f.size()) continue;
        const qint64 age = f.lastModified().msecsTo(QDateTime::currentDateTime());
        QFile probe(f.absoluteFilePath());
        if ((age >= 0 && age < 3000) || !probe.open(QIODevice::ReadOnly)) calm = false;
        now.insert(f.absoluteFilePath(), f.size());
        files << f.absoluteFilePath();
    }
    const bool same = now == m_sizes;
    m_sizes = now;
    if (!calm || (!same && !now.isEmpty())) return;
    m_poll.stop();
    QCollator order;
    order.setNumericMode(true);
    std::sort(files.begin(), files.end(), order);
    for (const QString &old : m_files) if (!files.contains(old)) QFile::remove(loudPath(old));
    m_files = files;
    QVariantList out;
    static const QRegularExpression dashes("[-_]+");
    for (const QString &f : files) {
        QString name = QFileInfo(f).completeBaseName().replace(dashes, " ").simplified();
        if (!name.isEmpty()) name[0] = name[0].toUpper();
        out << QVariantMap{{"file", f}, {"name", name}};
    }
    emit listed(out);
    boost();
}

int PadFolder::add(const QList<QUrl> &urls) {
    int n = 0;
    for (const QUrl &u : urls) {
        const QFileInfo src(u.toLocalFile());
        if (!src.isFile() || !kinds.contains(src.suffix().toLower())) continue;
        n++;
        if (QDir::cleanPath(src.absolutePath()) != path()) QFile::copy(src.absoluteFilePath(), freeName(QDir(path()), src));
    }
    if (n) sync();
    return n;
}

void PadFolder::remove(const QString &file) {
    if (QDir::cleanPath(QFileInfo(file).absolutePath()) != path()) return;
    if (!QFile::moveToTrash(file)) qWarning("не получилось убрать в корзину: %s", qPrintable(file));
    sync();
}

void PadFolder::boost() {
    m_queue.clear();
    for (const QString &f : m_files) {
        const QFileInfo src(f), copy(loudPath(f));
        const QDateTime born = std::max(src.lastModified(), src.metadataChangeTime());
        if (f != m_now && (!copy.exists() || copy.lastModified() < born)) m_queue << f;
    }
    next();
}

void PadFolder::next() {
    if (!m_now.isEmpty() || m_queue.isEmpty()) return;
    m_now = m_queue.takeFirst();
    m_samples = {};
    m_rate = m_channels = 0;
    // каждому звуку свой декодер: запущенный второй раз молчит
    auto *d = m_decoder = new QAudioDecoder(this);
    auto done = [this, d] {
        if (d != m_decoder) return false;
        m_decoder = nullptr;
        d->deleteLater();
        return true;
    };
    auto skip = [this, done] {
        if (!done()) return;
        m_now.clear();
        QMetaObject::invokeMethod(this, &PadFolder::next, Qt::QueuedConnection);
    };
    connect(d, &QAudioDecoder::bufferReady, this, [this, d, skip] {
        if (d != m_decoder) return;
        const QAudioBuffer b = d->read();
        const QAudioFormat f = b.format();
        if (!b.isValid()) return;
        if (!m_rate) { m_rate = f.sampleRate(); m_channels = f.channelCount(); }
        const char *at = b.constData<char>();
        for (qsizetype i = 0; i < b.sampleCount(); i++, at += f.bytesPerSample()) m_samples.push_back(f.normalizedSampleValue(at));
        // длинное не трогаем: саундпад для коротких звуков
        if (m_samples.size() > size_t(m_rate) * m_channels * 300) skip();
    });
    connect(d, &QAudioDecoder::finished, this, [this, done] {
        if (done()) m_write.setFuture(QtConcurrent::run(writeLoud, std::move(m_samples), m_rate, m_channels, loudPath(m_now)));
    });
    connect(d, qOverload<QAudioDecoder::Error>(&QAudioDecoder::error), this, [d, skip] {
        qWarning("громкая копия не вышла: %s", qPrintable(d->errorString()));
        skip();
    });
    d->setSource(QUrl::fromLocalFile(m_now));
    d->start();
}
