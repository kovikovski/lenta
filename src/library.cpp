#include "library.h"
#include "sys.h"
#include <QBuffer>
#include <QCollator>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QtConcurrentRun>
#include <algorithm>
#include <fileref.h>
#include <tag.h>
#include <tvariant.h>

static const QStringList kinds = {"mp3", "m4a", "aac", "flac", "ogg", "opus", "wav", "wma"};

static QString text(const TagLib::String &s) { return QString::fromStdWString(s.toWString()).trimmed(); }

static QString saveCover(const QByteArray &blob) {
    if (blob.size() < 100) return {};
    const QString out = Sys::dataDir() + "/covers/" + QCryptographicHash::hash(blob, QCryptographicHash::Md5).toHex();
    if (QFile::exists(out)) return out;
    QBuffer buf;
    buf.setData(blob);
    buf.open(QIODevice::ReadOnly);
    return QImageReader(&buf).canRead() && Sys::write(out, blob) ? out : QString();
}

static QString folderCover(const QDir &dir) {
    static const QStringList names = {"cover", "folder", "front", "album"};
    for (const QFileInfo &f : dir.entryInfoList({"*.jpg", "*.jpeg", "*.png"}, QDir::Files))
        if (names.contains(f.completeBaseName().toLower())) return f.absoluteFilePath();
    return {};
}

static QJsonObject readTrack(const QFileInfo &info, const QString &key) {
    QJsonObject t;
    const QByteArray h = QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Md5);
    qint64 id = 0;
    for (int i = 0; i < 6; i++) id = id << 8 | uchar(h[i]);      // 48 бит: влезает в число JavaScript
    t["id"] = id;
    QString artist, title, cover;
    int seconds = 0;
#ifdef Q_OS_WIN
    TagLib::FileRef f(reinterpret_cast<const wchar_t *>(QDir::toNativeSeparators(info.absoluteFilePath()).utf16()));
#else
    TagLib::FileRef f(info.absoluteFilePath().toUtf8().constData());
#endif
    if (!f.isNull()) {
        if (f.tag()) { artist = text(f.tag()->artist()); title = text(f.tag()->title()); }
        if (f.audioProperties()) seconds = f.audioProperties()->lengthInSeconds();
        TagLib::ByteVector best;
        for (const auto &p : f.complexProperties("PICTURE")) {
            const TagLib::ByteVector data = p.value("data").toByteVector();
            if (best.isEmpty() || p.value("pictureType").toString() == "Front Cover") best = data;
        }
        cover = saveCover(QByteArray(best.data(), qsizetype(best.size())));
    }
    if (title.isEmpty()) {          // тегов нет: «Артист - Название.mp3»
        const QString name = info.completeBaseName();
        const qsizetype dash = name.indexOf(" - ");
        title = dash > 0 ? name.mid(dash + 3).trimmed() : name;
        if (artist.isEmpty() && dash > 0) artist = name.left(dash).trimmed();
    }
    if (cover.isEmpty()) cover = folderCover(info.dir());
    t["artist"] = artist.isEmpty() ? QStringLiteral("Без имени") : artist;
    t["title"] = title;
    t["duration"] = seconds;
    t["cover"] = cover;
    return t;
}

static QJsonObject scan(const QString &root, const QJsonObject &old) {
    QDir().mkpath(Sys::dataDir() + "/covers");
    QHash<QString, QJsonObject> known;
    if (old["folder"].toString() == root)
        for (const QJsonValue &v : old["tracks"].toArray()) known.insert(v["file"].toString(), v.toObject());
    const QDir base(root);
    const QString pad = Sys::padDir() + "/";
    QFileInfoList files;
    for (QDirIterator it(root, QDir::Files, QDirIterator::Subdirectories); it.hasNext();) {
        const QFileInfo f = it.nextFileInfo();
        if (kinds.contains(f.suffix().toLower()) && f.size() > 0 && !f.absoluteFilePath().startsWith(pad)) files << f;
    }
    QCollator order;
    order.setNumericMode(true);
    order.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(files.begin(), files.end(), [&](const QFileInfo &a, const QFileInfo &b) { return order.compare(a.filePath(), b.filePath()) < 0; });

    QJsonArray tracks, playlists;
    QStringList names;
    QHash<QString, QJsonArray> lists;
    for (const QFileInfo &f : files) {
        const QString path = f.absoluteFilePath(), key = base.relativeFilePath(path);
        const double stamp = double(f.lastModified().toMSecsSinceEpoch()), size = double(f.size());
        QJsonObject t = known.value(path);
        const QString cover = t["cover"].toString();
        if (t.isEmpty() || t["stamp"].toDouble() != stamp || t["size"].toDouble() != size || (!cover.isEmpty() && !QFile::exists(cover))) {
            t = readTrack(f, key);
            t["file"] = path; t["stamp"] = stamp; t["size"] = size;
        }
        tracks << t;
        const qsizetype cut = key.indexOf('/');
        if (cut > 0) {
            const QString name = key.left(cut);
            if (!lists.contains(name)) names << name;
            lists[name] << t["id"];
        }
    }
    static const QStringList taken = {QStringLiteral("Все треки"), QStringLiteral("Любимые"), QStringLiteral("Саундпад")};
    for (const QString &n : names)
        playlists << QJsonObject{{"name", taken.contains(n) ? n + QStringLiteral(" (папка)") : n}, {"ids", lists[n]}};
    return {{"folder", root}, {"tracks", tracks}, {"playlists", playlists}};
}

Library::Library(QObject *parent) : QObject(parent) {
    m_lib = QJsonDocument::fromJson(Sys::read(Sys::dataDir() + "/library.json").toUtf8()).object();
    m_later.setSingleShot(true);
    m_later.setInterval(1500);
    connect(&m_later, &QTimer::timeout, this, &Library::rescan);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_later, qOverload<>(&QTimer::start));
    connect(&m_scan, &QFutureWatcher<QJsonObject>::finished, this, [this] {
        const QJsonObject lib = m_scan.result();
        if (m_again) { m_again = false; rescan(); return; }
        if (lib != m_lib) {
            m_lib = lib;
            Sys::write(Sys::dataDir() + "/library.json", QJsonDocument(lib).toJson(QJsonDocument::Compact));
            publish(lib);
        }
        if (!m_watch.directories().isEmpty()) m_watch.removePaths(m_watch.directories());
        QStringList dirs;
        if (QDir(m_folder).exists()) dirs << m_folder;
        for (QDirIterator it(m_folder, QDir::Dirs | QDir::NoDotAndDotDot, QDirIterator::Subdirectories); it.hasNext() && dirs.size() < 500;) dirs << it.next();
        if (!dirs.isEmpty()) m_watch.addPaths(dirs);
        emit scanningChanged();
    });
}

void Library::publish(const QJsonObject &lib) {
    emit loaded(lib["tracks"].toArray().toVariantList(), lib["playlists"].toArray().toVariantList());
}

void Library::setFolder(const QString &folder) {
    const QString path = QDir::cleanPath(folder.isEmpty() ? Sys::musicDir() : folder);
    if (path == m_folder) return;
    m_folder = path;
    emit folderChanged();
    if (m_lib["folder"].toString() == path) publish(m_lib);     // сразу показать прошлый раз, проверить следом
    rescan();
}

void Library::rescan() {
    if (m_scan.isRunning()) { m_again = true; return; }
    m_scan.setFuture(QtConcurrent::run(scan, m_folder, m_lib));
    emit scanningChanged();
}
