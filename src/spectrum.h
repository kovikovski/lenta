#pragma once
#include <QAudioBuffer>
#include <QAudioBufferOutput>
#include <QMediaPlayer>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <array>
#include <complex>
#include <vector>

// 64 столбика из звука самого плеера: левый канал развёрнут, басы в середине
class Spectrum : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QObject *player READ player WRITE setPlayer NOTIFY playerChanged)
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged)
    Q_PROPERTY(QVariantList bars READ bars NOTIFY barsChanged)
public:
    explicit Spectrum(QObject *parent = nullptr);
    QObject *player() const { return m_player; }
    void setPlayer(QObject *player);
    bool running() const { return m_tick.isActive(); }
    void setRunning(bool on);
    QVariantList bars() const { return m_bars; }
signals:
    void playerChanged();
    void runningChanged();
    void barsChanged();
private:
    void take(const QAudioBuffer &buffer);
    void measure();
    static constexpr int Half = 32, Long = 4096, Short = 1024;
    QPointer<QMediaPlayer> m_player;
    QAudioBufferOutput m_out;
    QTimer m_tick;
    QVariantList m_bars;
    std::array<std::vector<float>, 2> m_ring;
    qint64 m_end = 0;       // номер отсчёта, следующего за последним записанным
    int m_rate = 48000;
    double m_gain = 0;
};
