#include "spectrum.h"
#include <algorithm>
#include <cmath>
#include <numbers>

using cd = std::complex<float>;
static constexpr int Room = 1 << 17;       // около 2.7 с при 48 кГц

static void fft(std::vector<cd> &a) {
    const int n = int(a.size());
    for (int i = 1, j = 0; i < n; i++) {
        int bit = n >> 1;
        for (; j & bit; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) std::swap(a[i], a[j]);
    }
    for (int len = 2; len <= n; len <<= 1) {
        const cd step = std::polar(1.f, -2.f * std::numbers::pi_v<float> / float(len));
        for (int i = 0; i < n; i += len) {
            cd w = 1;
            for (int k = 0; k < len / 2; k++, w *= step) {
                const cd u = a[i + k], v = a[i + k + len / 2] * w;
                a[i + k] = u + v;
                a[i + k + len / 2] = u - v;
            }
        }
    }
}

Spectrum::Spectrum(QObject *parent) : QObject(parent) {
    for (auto &r : m_ring) r.assign(Room, 0.f);
    m_tick.setInterval(12);
    m_tick.setTimerType(Qt::PreciseTimer);
    connect(&m_tick, &QTimer::timeout, this, &Spectrum::measure);
    connect(&m_out, &QAudioBufferOutput::audioBufferReceived, this, &Spectrum::take);
}

void Spectrum::setPlayer(QObject *player) {
    auto *p = qobject_cast<QMediaPlayer *>(player);
    if (p == m_player) return;
    m_player = p;
    if (p) p->setAudioBufferOutput(&m_out);
    emit playerChanged();
}

void Spectrum::setRunning(bool on) {
    if (on == running()) return;
    on ? m_tick.start() : m_tick.stop();
    emit runningChanged();
}

void Spectrum::take(const QAudioBuffer &b) {
    const QAudioFormat f = b.format();
    if (!b.isValid() || f.channelCount() < 1) return;
    m_rate = f.sampleRate();
    const char *at = b.constData<char>();
    const int size = f.bytesPerSample(), step = f.bytesPerFrame(), right = f.channelCount() > 1 ? size : 0;
    qint64 n = b.startTime() * m_rate / 1000000;
    for (qsizetype i = 0; i < b.frameCount(); i++, n++, at += step) {
        m_ring[0][n & (Room - 1)] = f.normalizedSampleValue(at);
        m_ring[1][n & (Room - 1)] = f.normalizedSampleValue(at + right);
    }
    m_end = n;
}

void Spectrum::measure() {
    if (!m_player) return;
    // буферы приходят чуть раньше звука, поэтому берём то, что слышно сейчас
    qint64 now = m_player->position() * m_rate / 1000;
    if (now > m_end || m_end - now > Room - Long) now = m_end;
    static const auto window = [](int n) {
        std::vector<float> w(n);
        for (int i = 0; i < n; i++) w[i] = .5f - .5f * std::cos(2.f * std::numbers::pi_v<float> * float(i) / float(n));
        return w;
    };
    static const std::vector<float> wide = window(Long), brief = window(Short);
    std::array<double, Half * 2> out{};
    double top = 0;
    for (int c = 0; c < 2; c++) {
        std::vector<cd> lo(Long), hi(Short);
        for (int i = 0; i < Long; i++) lo[i] = m_ring[c][(now - Long + i) & (Room - 1)] * wide[i];
        for (int i = 0; i < Short; i++) hi[i] = m_ring[c][(now - Short + i) & (Room - 1)] * brief[i];
        fft(lo);
        fft(hi);
        std::array<double, Half> v{};
        for (int b = 0; b < Half; b++) {
            const double from = 40 * std::pow(300., double(b) / Half), to = 40 * std::pow(300., double(b + 1) / Half);
            const auto &bins = from < 600 ? lo : hi;       // басам нужна точность, верхам скорость
            const double unit = double(m_rate) / double(bins.size());
            double best = 0;
            const int first = std::max(1, int(std::floor(from / unit + .5))), last = std::max(first, int(std::ceil(to / unit - .5)));
            for (int k = first; k <= last && k < int(bins.size() / 2); k++) best = std::max(best, double(std::abs(bins[k])) / double(bins.size()) * 4);
            v[b] = best * std::sqrt((from + 60) / 400);     // верхи в музыке тише, выравниваем
        }
        std::array<double, Half> soft = v;                  // соседи подтягиваются к пику
        for (int b = 0; b < Half; b++)
            for (int k = 0; k < Half; k++) soft[b] = std::max(soft[b], v[k] / std::pow(1.6, std::abs(b - k)));
        for (int b = 0; b < Half; b++) {
            out[c ? Half + b : Half - 1 - b] = soft[b];
            top = std::max(top, soft[b]);
        }
    }
    // громкость подстраивается сама: быстро вниз, медленно вверх
    if (top > 1e-4) {
        if (m_gain == 0) m_gain = .85 / top;
        else if (top * m_gain > 1) m_gain *= .97;
        else m_gain = std::min(m_gain * 1.0015, 60.);
    }
    m_bars.clear();
    m_bars.reserve(Half * 2);
    for (double x : out) m_bars << std::min(1., x * m_gain);
    emit barsChanged();
}
