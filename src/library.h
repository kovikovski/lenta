#pragma once
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QJsonObject>
#include <QObject>
#include <QTimer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

// Читает папку с музыкой: теги, обложки. Подпапки первого уровня становятся плейлистами
class Library : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString folder READ folder WRITE setFolder NOTIFY folderChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
public:
    explicit Library(QObject *parent = nullptr);
    QString folder() const { return m_folder; }
    void setFolder(const QString &folder);
    bool scanning() const { return m_scan.isRunning() || m_again; }
    Q_INVOKABLE void rescan();
signals:
    void folderChanged();
    void scanningChanged();
    void loaded(const QVariantList &tracks, const QVariantList &playlists);
private:
    void publish(const QJsonObject &lib);
    QString m_folder;
    QJsonObject m_lib;
    bool m_again = false;
    QFutureWatcher<QJsonObject> m_scan;
    QFileSystemWatcher m_watch;
    QTimer m_later;
};
