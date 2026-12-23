#include "mic.h"
#include <QAudioSink>
#include <QAudioSource>
#include <QIODevice>
#include <QMutex>
#include <algorithm>
#include <cmath>
#include <deque>
#include <memory>
#ifdef Q_OS_WIN
#include <objbase.h>
#endif

// Очередь между микрофоном и кабелем. Часы у них разные, поэтому запас держится около 40 мс
class Pipe : public QIODevice {
public:
    Pipe(int inRate, const QAudioFormat &out) : m_step(double(inRate) / out.sampleRate()), m_rate(inRate), m_out(out) { open(QIODevice::ReadOnly); }
    bool isSequential() const override { return true; }
    qint64 bytesAvailable() const override { return m_out.bytesForDuration(1000000); }
    void push(const std::vector<float> &mono) {
        const QMutexLocker lock(&m_lock);
        m_q.insert(m_q.end(), mono.begin(), mono.end());
        if (m_q.size() > size_t(m_rate * .16)) m_q.erase(m_q.begin(), m_q.end() - qint64(m_rate * .04));
    }
protected:
    qint64 readData(char *to, qint64 max) override {
        const QMutexLocker lock(&m_lock);
        const int frame = m_out.bytesPerFrame(), sample = m_out.bytesPerSample();
        const qint64 frames = max / frame;
        std::fill(to, to + frames * frame, m_out.sampleFormat() == QAudioFormat::UInt8 ? char(0x80) : char(0));
        if (!m_flow && m_q.size() < size_t(m_rate * .03)) return frames * frame;
        m_flow = true;
        for (qint64 i = 0; i < frames; i++) {
            while (m_pos >= 1 && !m_q.empty()) { m_q.pop_front(); m_pos -= 1; }
            if (m_q.size() < 2) { m_flow = false; break; }      // запас кончился: тишина, пока не наберётся снова
            const float v = float(m_q[0] + (m_q[1] - m_q[0]) * m_pos);
            m_pos += m_step;
            for (int c = 0; c < std::min(2, m_out.channelCount()); c++) put(to + i * frame + c * sample, std::clamp(v, -1.f, 1.f));
        }
        return frames * frame;
    }
    qint64 writeData(const char *, qint64) override { return -1; }
private:
    void put(char *at, float v) const {
        switch (m_out.sampleFormat()) {
        case QAudioFormat::Float: memcpy(at, &v, 4); break;
        case QAudioFormat::Int32: { const qint32 x = qint32(v * 2147483000.f); memcpy(at, &x, 4); break; }
        case QAudioFormat::Int16: { const qint16 x = qint16(v * 32767.f); memcpy(at, &x, 2); break; }
        case QAudioFormat::UInt8: *at = char(quint8(128 + v * 127)); break;
        default: break;
        }
    }
    QMutex m_lock;
    std::deque<float> m_q;
    double m_step, m_pos = 0;
    int m_rate;
    bool m_flow = false;
    QAudioFormat m_out;
};

static QAudioFormat pick(const QAudioDevice &d) {
    QAudioFormat f = d.preferredFormat();
    QAudioFormat best = f;
    best.setSampleFormat(QAudioFormat::Float);
    return d.isFormatSupported(best) ? best : f;
}

class MicWorker : public QObject {
public:
    explicit MicWorker(Mic *mic) : m_mic(mic) {}
    void stop() {
        if (m_source) m_source->stop();
        if (m_sink) m_sink->stop();
        m_source.reset();
        m_sink.reset();
        m_pipe.reset();
        m_mic->m_level = 0;
    }
    void start(const QAudioDevice &in, const QAudioDevice &out) {
        stop();
        const QAudioFormat from = pick(in), to = pick(out);
        m_pipe = std::make_unique<Pipe>(from.sampleRate(), to);
        m_source = std::make_unique<QAudioSource>(in, from);
        m_sink = std::make_unique<QAudioSink>(out, to);
        m_source->setBufferSize(from.bytesForDuration(40000));
        m_sink->setBufferSize(to.bytesForDuration(60000));
        QIODevice *io = m_source->start();
        const bool denied = !io || m_source->error() != QAudio::NoError;
        QMetaObject::invokeMethod(m_mic, [m = m_mic, denied] { if (m->m_denied != denied) { m->m_denied = denied; emit m->changed(); } }, Qt::QueuedConnection);
        if (denied) { qWarning("микрофон не открылся: %d", int(m_source->error())); return stop(); }
        connect(io, &QIODevice::readyRead, this, [=, this] {
            const QByteArray raw = io->readAll();
            const int frame = from.bytesPerFrame(), sample = from.bytesPerSample(), channels = std::min(2, from.channelCount());
            std::vector<float> mono(size_t(raw.size() / frame));
            double sum = 0;
            for (size_t i = 0; i < mono.size(); i++) {
                float v = 0;
                for (int c = 0; c < channels; c++) v += from.normalizedSampleValue(raw.constData() + qsizetype(i) * frame + c * sample);
                mono[i] = v / float(channels);
                sum += double(mono[i]) * mono[i];
            }
            if (!mono.empty()) m_mic->m_level = std::sqrt(sum / double(mono.size()));
            m_pipe->push(mono);
        });
        m_sink->start(m_pipe.get());
        if (m_sink->error() != QAudio::NoError) qWarning("кабель не открылся: %d", int(m_sink->error()));
    }
private:
    Mic *m_mic;
    std::unique_ptr<Pipe> m_pipe;
    std::unique_ptr<QAudioSource> m_source;
    std::unique_ptr<QAudioSink> m_sink;
};

static bool isCable(const QAudioDevice &d) {
    const QString n = d.description();
    return n.contains("CABLE", Qt::CaseInsensitive) || n.contains("LentaPad") || n.contains("Virtual Cable", Qt::CaseInsensitive);
}

Mic::Mic(QObject *parent) : QObject(parent), m_worker(new MicWorker(this)) {
    m_worker->moveToThread(&m_thread);
    m_thread.start(QThread::TimeCriticalPriority);
#ifdef Q_OS_WIN
    QMetaObject::invokeMethod(m_worker, [] { CoInitializeEx(nullptr, COINIT_MULTITHREADED); });
#endif
    m_soon.setSingleShot(true);
    m_soon.setInterval(300);
    connect(&m_soon, &QTimer::timeout, this, &Mic::look);
    connect(&m_devices, &QMediaDevices::audioInputsChanged, &m_soon, qOverload<>(&QTimer::start));
    connect(&m_devices, &QMediaDevices::audioOutputsChanged, &m_soon, qOverload<>(&QTimer::start));
    look();
}

Mic::~Mic() {
    QMetaObject::invokeMethod(m_worker, [w = m_worker] { w->stop(); }, Qt::BlockingQueuedConnection);
    m_thread.quit();
    m_thread.wait();
    delete m_worker;
}

void Mic::look() {
    QAudioDevice in, out;
    // вход кабеля Windows называет по-разному: «CABLE Input» или «Speakers (VB-Audio Virtual Cable)»
    const QList<QAudioDevice> outs = QMediaDevices::audioOutputs();
    for (const QAudioDevice &d : outs) {
        const QString n = d.description();
        if (!isCable(d) || n.contains("16 Ch", Qt::CaseInsensitive)) continue;
        if (out.isNull() || n.startsWith("CABLE Input", Qt::CaseInsensitive)) out = d;
    }
    QAudioDevice ears = QMediaDevices::defaultAudioOutput();
    const bool astray = !ears.isNull() && isCable(ears);
    if (astray)
        for (const QAudioDevice &d : outs) if (!isCable(d)) { ears = d; break; }
    // выход кабеля микрофоном не берём никогда: получилось бы кольцо
    const QString forced = qEnvironmentVariable("LENTA_TEST_MIC");
    const QAudioDevice usual = QMediaDevices::defaultAudioInput();
    if (!forced.isEmpty()) {
        for (const QAudioDevice &d : QMediaDevices::audioInputs()) if (d.description().startsWith(forced)) in = d;
    } else if (!usual.isNull() && !isCable(usual)) in = usual;
    else for (const QAudioDevice &d : QMediaDevices::audioInputs()) if (!isCable(d) && d.mode() == QAudioDevice::Input) { in = d; break; }
    const bool moved = in != m_in || out != m_out;
    if (!moved && ears == m_ears && astray == m_astray) return;
    m_in = in;
    m_out = out;
    m_ears = ears;
    m_astray = astray;
    emit changed();
    if (moved) restart();
}

void Mic::setOn(bool on) {
    if (on == m_on) return;
    m_on = on;
    emit onChanged();
    restart();
}

void Mic::restart() {
    const bool go = m_on && !m_in.isNull() && !m_out.isNull();
    QMetaObject::invokeMethod(m_worker, [w = m_worker, go, in = m_in, out = m_out] { go ? w->start(in, out) : w->stop(); });
}
