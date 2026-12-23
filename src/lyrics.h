#pragma once
#include <QNetworkAccessManager>
#include <QObject>
#include <QUrlQuery>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <functional>

// Текст песни с lrclib.net. Туда уходят только артист и название
class LyricsFinder : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    explicit LyricsFinder(QObject *parent = nullptr) : QObject(parent) {}
    Q_INVOKABLE void find(qint64 id, const QString &artist, const QString &title, int seconds);
signals:
    void found(qint64 id, bool synced, const QVariantList &lines, bool failed);
private:
    void ask(qint64 id, const QString &title, int seconds, QList<QUrlQuery> queue, const QString &plain);
    void finish(qint64 id, bool synced, const QVariantList &lines);
    QNetworkAccessManager m_net;
};
