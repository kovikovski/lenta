#pragma once
#include <QAudioDevice>
#include <QMediaDevices>
#include <QObject>
#include <QThread>
#include <QTimer>
#include <QtQml/qqmlregistration.h>
#include <atomic>

class MicWorker;

// Живой микрофон переливается в вход виртуального кабеля, где его ждут звуки саундпада
class Mic : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool on READ on WRITE setOn NOTIFY onChanged)
    Q_PROPERTY(bool cable READ cable NOTIFY changed)            // виртуальный кабель установлен
    Q_PROPERTY(QString name READ name NOTIFY changed)           // какой микрофон слушаем
    Q_PROPERTY(QAudioDevice output READ output NOTIFY changed)  // вход кабеля
    Q_PROPERTY(double level READ level)
public:
    explicit Mic(QObject *parent = nullptr);
    ~Mic() override;
    bool on() const { return m_on; }
    void setOn(bool on);
    bool cable() const { return !m_out.isNull(); }
    QString name() const { return m_in.description(); }
    QAudioDevice output() const { return m_out; }
    double level() const { return m_level; }
signals:
    void onChanged();
    void changed();
private:
    void look();
    void restart();
    QMediaDevices m_devices;
    QAudioDevice m_in, m_out;
    QThread m_thread;
    MicWorker *m_worker;
    QTimer m_soon;
    bool m_on = false;
    std::atomic<double> m_level = 0;
    friend class MicWorker;
};
