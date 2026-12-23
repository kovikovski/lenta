import QtQuick

// Считает сглаживание столбиков каждый кадр и отдаёт их двум шейдерам
Item {
    id: root
    property var app
    property var raw: []            // 64 числа 0..1 от Spectrum
    property bool playing: false
    property real u: 1
    property real bass: 0
    property real clock: 0
    property var v: new Array(64).fill(0)
    property var p: new Array(64).fill(0)
    property var hold: new Array(64).fill(0)
    property var fall: new Array(64).fill(0)
    property var mv: [Qt.matrix4x4(), Qt.matrix4x4(), Qt.matrix4x4(), Qt.matrix4x4()]
    property var mp: mv
    property alias running: tick.running

    function pack(a) {
        const out = []
        for (let i = 0; i < 64; i += 16) out.push(Qt.matrix4x4(...a.slice(i, i + 16)))
        return out
    }
    function advance(dt) {
        clock += dt
        let sum = 0, live = playing
        const rise = 1 - Math.exp(-dt * 34), drop = 1 - Math.exp(-dt * 9)
        for (let i = 0; i < 64; i++) {
            const to = playing ? Math.min(1, raw[i] || 0) : 0
            v[i] += (to - v[i]) * (to > v[i] ? rise : drop)
            if (v[i] >= p[i]) { p[i] = v[i]; hold[i] = 0.28; fall[i] = 0 }
            else if ((hold[i] -= dt) < 0) { fall[i] += dt * 1.9; p[i] = Math.max(v[i], p[i] - fall[i] * dt) }
            if (i >= 27 && i < 37) sum += v[i]
            if (p[i] > 0.002) live = true
        }
        bass += (sum / 10 - bass) * (1 - Math.exp(-dt * 7))
        mv = pack(v); mp = pack(p)
        return live
    }
    onPlayingChanged: if (playing) tick.running = true
    FrameAnimation {
        id: tick
        running: true
        onTriggered: if (!root.advance(Math.min(0.05, frameTime))) running = false
    }

    component Bars: ShaderEffect {
        property real flip: 0
        property real gain: 1
        property size size: Qt.size(width, height)
        property color key: root.app.key
        property color fill: root.app.fill
        property var v0: root.mv[0]
        property var v1: root.mv[1]
        property var v2: root.mv[2]
        property var v3: root.mv[3]
        property var p0: root.mp[0]
        property var p1: root.mp[1]
        property var p2: root.mp[2]
        property var p3: root.mp[3]
        width: root.width
        blending: true
        fragmentShader: "qrc:/shaders/bars.frag.qsb"
    }
    Bars { flip: 1; gain: 0.62; height: 104 * root.u }
    Bars { height: 172 * root.u; anchors.bottom: parent.bottom }
}
