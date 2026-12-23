#pragma once
#include <QColor>
#include <QObject>
#include <QUrl>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

// Файлы, папки и цвета обложки
class Sys : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString version READ version CONSTANT)
public:
    static QString dataDir();
    static QString padDir();
    static QString musicDir();
    static QString read(const QString &path);
    static bool write(const QString &path, const QByteArray &body);

    QString version() const { return QStringLiteral(LENTA_VERSION); }
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toUtf8().constData()); }
    Q_INVOKABLE QUrl url(const QString &path) const { return QUrl::fromLocalFile(path); }
    Q_INVOKABLE QString local(const QUrl &url) const { return url.toLocalFile(); }
    Q_INVOKABLE QString load(const QString &name) const { return read(dataDir() + "/" + name); }
    Q_INVOKABLE void store(const QString &name, const QString &text) const { write(dataDir() + "/" + name, text.toUtf8()); }
    Q_INVOKABLE QVariantList palette(const QString &image) const;
};

// Ctrl+Alt+1..9 и Ctrl+Alt+0 работают и из игры
class Hotkeys : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString missing READ missing CONSTANT)
public:
    explicit Hotkeys(QObject *parent = nullptr);
    ~Hotkeys() override;
    QString missing() const { return m_missing; }
signals:
    void pressed(int digit);
private:
    QString m_missing;
    void *m_filter = nullptr;
};
