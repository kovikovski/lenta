#include "lyrics.h"
#include "sys.h"
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QRegularExpression>
#include <algorithm>
#include <cmath>

static QString clean(QString s) {
    static const QRegularExpression brackets(R"([\(\[][^\)\]]*(prod|feat|ft\.|remix|nightcore|speed|slowed|reverb|official|mashup)[^\)\]]*[\)\]])", QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression tail(R"(\b(prod\.? by .*|speed ?up|slowed( *\+ *reverb)?|nightcore)\b|\.mp3$)", QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression edge(R"(^[ \-+]+|[ \-+]+$)");
    return s.remove(brackets).remove(tail).simplified().remove(edge);
}

static QVariantList parse(const QString &lrc) {
    static const QRegularExpression stamp(R"(\[(\d+):(\d+(?:\.\d+)?)\])"), tag(R"(\[[^\]]*\])");
    QList<QPair<double, QString>> rows;
    for (const QString &line : lrc.split('\n')) {
        const QString words = QString(line).remove(tag).trimmed();
        for (auto it = stamp.globalMatch(line); it.hasNext();) {
            const auto m = it.next();
            rows.append({m.captured(1).toInt() * 60 + m.captured(2).toDouble(), words});
        }
    }
    std::stable_sort(rows.begin(), rows.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
    QVariantList out;
    for (const auto &r : rows) out << QVariant(QVariantList{r.first, r.second});
    return out;
}

static QString cachePath(qint64 id) { return Sys::dataDir() + "/lyrics/" + QString::number(id) + ".json"; }

void LyricsFinder::find(qint64 id, const QString &artist, const QString &title, int seconds) {
    const QJsonObject c = QJsonDocument::fromJson(Sys::read(cachePath(id)).toUtf8()).object();
    if (c.contains("lines")) {
        QMetaObject::invokeMethod(this, [=, this] { emit found(id, c["synced"].toBool(), c["lines"].toArray().toVariantList(), false); }, Qt::QueuedConnection);
        return;
    }
    const QString a = artist == QStringLiteral("Без имени") ? QString() : clean(artist), t = clean(title);
    static const QRegularExpression split(R"(,| & | x | feat\.? )", QRegularExpression::CaseInsensitiveOption);
    const QString first = a.split(split).value(0).trimmed();
    QList<QUrlQuery> queue;
    auto add = [&](const QList<QPair<QString, QString>> &items) {
        QUrlQuery q;
        // «+» в запросе означает пробел, поэтому кодируем всё сами
        for (const auto &i : items) q.addQueryItem(i.first, QString::fromLatin1(QUrl::toPercentEncoding(i.second)));
        if (!queue.contains(q)) queue << q;
    };
    if (!a.isEmpty()) {
        add({{"track_name", t}, {"artist_name", a}});
        add({{"track_name", t}, {"artist_name", first}});
    }
    add({{"q", (first + " " + t).trimmed()}});
    ask(id, t, seconds, queue, {});
}

void LyricsFinder::ask(qint64 id, const QString &title, int seconds, QList<QUrlQuery> queue, const QString &plain) {
    if (queue.isEmpty()) {
        QVariantList lines;
        if (!plain.isEmpty())
            for (const QString &l : plain.split('\n')) lines << QVariant(QVariantList{0, l.trimmed()});
        return finish(id, false, lines);
    }
    QUrl url("https://lrclib.net/api/search");
    url.setQuery(queue.takeFirst());
    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, "lenta-player/" LENTA_VERSION);
    req.setTransferTimeout(12000);
    QNetworkReply *reply = m_net.get(req);
    connect(reply, &QNetworkReply::finished, this, [=, this] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            qWarning("lrclib: %s", qPrintable(reply->errorString()));
            emit found(id, false, {}, true);
            return;
        }
        QList<QJsonObject> hits;
        for (const QJsonValue &v : QJsonDocument::fromJson(reply->readAll()).array()) hits << v.toObject();
        auto gap = [=](const QJsonObject &h) { return std::abs(h["duration"].toDouble() - seconds); };
        std::stable_sort(hits.begin(), hits.end(), [&](const auto &a, const auto &b) { return gap(a) < gap(b); });
        QString text = plain;
        for (const QJsonObject &h : hits) {
            // тайминги берём только если длительность совпала, иначе строки уедут
            const QString lrc = h["syncedLyrics"].toString();
            if (gap(h) <= 4 && !lrc.isEmpty()) return finish(id, true, parse(lrc));
            if (text.isEmpty() && !h["trackName"].toString().compare(title, Qt::CaseInsensitive)) text = h["plainLyrics"].toString();
        }
        ask(id, title, seconds, queue, text);
    });
}

void LyricsFinder::finish(qint64 id, bool synced, const QVariantList &lines) {
    QDir().mkpath(Sys::dataDir() + "/lyrics");
    Sys::write(cachePath(id), QJsonDocument(QJsonObject{{"synced", synced}, {"lines", QJsonArray::fromVariantList(lines)}}).toJson(QJsonDocument::Compact));
    emit found(id, synced, lines, false);
}
