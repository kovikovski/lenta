import QtQuick

// Лента-колесо. Всё положение ряда считается из одного числа pos: ни у чего нет своей анимации,
// поэтому дуга всегда одна и та же окружность, как бы быстро её ни крутили.
Item {
    id: root
    property var app
    property var ids: []
    property real u: 1
    property bool tight: false

    property real pos: 0
    property real target: 0
    property real vel: 0
    readonly property int count: ids.length
    readonly property int slots: 17
    readonly property bool ring: count >= slots
    readonly property int index: count ? wrap(Math.round(target)) : -1

    readonly property real sag: (tight ? 96 : 150) * u
    readonly property real half: Math.max(1, height / 2)
    readonly property real radius: (half * half + sag * sag) / (2 * sag)
    readonly property real cx: (tight ? 74 : 136) * u     // левый край обложки в середине дуги
    readonly property real big: (tight ? 118 : 152) * u

    function wrap(n) { return ring ? ((n % count) + count) % count : n }
    function limit(t) { return ring ? t : Math.max(0, Math.min(count - 1, t)) }
    function move(n) { target = limit(Math.round(target) + n); drive.running = true }
    function locate(id, jump) {
        const i = ids.indexOf(id)
        if (i < 0) return
        let d = i - wrap(Math.round(target))
        if (ring && Math.abs(d) > count / 2) d -= Math.sign(d) * count
        const to = Math.round(target) + d
        // далёкий прыжок не мотает сотни обложек, а подъезжает с последних рядов
        if (jump) pos = to
        else if (Math.abs(to - pos) > 9) pos = to - Math.sign(d) * 9
        target = to
        drive.running = true
    }
    onIdsChanged: {
        vel = 0; target = 0; pos = 0
        if (app.current) locate(app.current.id, true)
    }

    // пружина с критическим затуханием, решена точно, от частоты кадров не зависит
    FrameAnimation {
        id: drive
        onTriggered: {
            const dt = Math.min(0.05, frameTime), w = 11.5
            const x = root.pos - root.target, a = root.vel + w * x, e = Math.exp(-w * dt)
            root.vel = (root.vel - w * a * dt) * e
            root.pos = root.target + (x + a * dt) * e
            if (Math.abs(root.vel) < 0.002 && Math.abs(root.pos - root.target) < 0.0005) {
                root.pos = root.target; root.vel = 0; running = false
            }
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => {
            root.target = root.limit(root.target - e.angleDelta.y / 120)
            drive.running = true
            settle.restart()
        }
    }
    DragHandler {
        target: null
        property real from
        onActiveChanged: if (active) from = root.target; else settle.restart()
        onActiveTranslationChanged: if (active) { root.target = root.limit(from - activeTranslation.y / (112 * root.u)); drive.running = true }
    }
    Timer { id: settle; interval: 130; onTriggered: { root.target = Math.round(root.target); drive.running = true } }

    Repeater {
        model: root.slots
        Item {
            id: row
            required property int index
            // ряд держит свой трек, пока не уедет за край, и только там берёт следующий
            readonly property int n: index + root.slots * Math.round((root.pos - index) / root.slots)
            readonly property int at: root.wrap(n)
            readonly property var t: at >= 0 && at < root.count ? root.app.byId[root.ids[at]] || null : null
            readonly property real d: n - root.pos
            readonly property real near: Math.exp(-d * d * 1.5)
            readonly property real dy: d * 112 * root.u + Math.tanh(d * 1.5) * 40 * root.u
            readonly property real edge: Math.min(1, Math.abs(dy) / root.half)
            readonly property bool now: t !== null && root.app.current !== null && root.app.current.id === t.id
            readonly property real k: 0.64 + 0.36 * near

            visible: t !== null && Math.abs(dy) < root.half + root.big
            x: root.cx - (root.radius - Math.sqrt(Math.max(0, root.radius * root.radius - dy * dy)))
            y: root.half + dy - root.big / 2 * k
            width: (root.width - x) / k
            height: root.big
            scale: k
            transformOrigin: Item.TopLeft
            opacity: (1 - 0.65 * edge * edge) * (0.72 + 0.28 * Math.max(near, hover.hovered ? 0.8 : 0))

            Image {
                id: art
                width: root.big; height: root.big
                source: row.t && row.t.cover ? root.app.url(row.t.cover) : ""
                sourceSize: Qt.size(320, 320)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true; mipmap: true
            }
            Rectangle {
                anchors.fill: art
                visible: art.status !== Image.Ready
                color: "#17181c"
                Text {
                    anchors.centerIn: parent
                    text: row.t ? row.t.title.charAt(0).toUpperCase() : ""
                    color: root.app.soft; font.family: root.app.face; font.weight: Font.ExtraBold; font.pixelSize: root.big * 0.45
                }
            }
            Column {
                x: root.big + (root.tight ? 20 : 30) * root.u
                width: parent.width - x
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    width: parent.width
                    text: row.t ? row.t.title : ""
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    renderType: Text.CurveRendering
                    lineHeight: 0.92
                    color: row.now ? root.app.key : root.app.paper
                    font.family: root.app.face; font.weight: Font.Bold; font.pixelSize: (root.tight ? 31 : 35) * root.u
                }
                Text {
                    width: parent.width
                    text: row.t ? row.t.artist : ""
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    renderType: Text.CurveRendering
                    color: root.app.soft
                    font.family: root.app.face; font.pixelSize: (root.tight ? 25 : 26) * root.u
                }
            }
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    root.target = row.n; drive.running = true
                    root.app.play(row.t.id)
                }
            }
        }
    }
    Text {
        x: 80 * root.u; anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x; wrapMode: Text.Wrap
        visible: !root.count && root.app.tracks.length > 0
        text: root.app.query ? "Ничего не нашлось" : root.app.list === "Любимые" ? "Сюда попадут треки с сердечком" : "В этом плейлисте нет треков"
        color: root.app.soft; font.family: root.app.face; font.pixelSize: 26 * root.u
    }
}
