#pragma once
#include <QAudioDecoder>
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <vector>

// Папка саундпада и громкие копии звуков для собеседников
class PadFolder : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString path READ path CONSTANT)
public:
    explicit PadFolder(QObject *parent = nullptr);
    QString path() const;
    Q_INVOKABLE void sync();
    Q_INVOKABLE int add(const QList<QUrl> &urls);
    Q_INVOKABLE void remove(const QString &file);
    Q_INVOKABLE QString loud(const QString &file) const;    // путь копии или пустая строка, пока её нет
signals:
    void listed(const QVariantList &files);
    void louder();
private:
    void check();
    void boost();
    void next();
    QFileSystemWatcher m_watch;
    QTimer m_poll;
    QHash<QString, qint64> m_sizes;
    QStringList m_files, m_queue;
    QString m_now;
    QAudioDecoder *m_decoder = nullptr;
    std::vector<float> m_samples;
    int m_rate = 0, m_channels = 0;
    QFutureWatcher<void> m_write;
};
