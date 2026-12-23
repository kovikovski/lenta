import QtQuick

// Проверка: LENTA_SHOT=папка LENTA_STEPS="track:номер wait:800 snap:имя line:5 spin:6 ..."
Item {
    id: shot
    property var app
    property var root
    property var feed
    property var visual
    property var steps: (Sys.env("LENTA_STEPS") || "").split(" ")
    property real t: 0
    property var log: []
    Component.onCompleted: next.start()
    FrameAnimation {
        running: true
        onTriggered: {
            shot.t += frameTime
            if (!shot.app) return
            if (shot.log.length < 20000) shot.log.push([frameTime, shot.feed.pos])
        }
    }
    Timer {
        id: next
        interval: 500
        onTriggered: {
            const s = shot.steps.shift()
            if (!s) return Qt.quit()
            const [cmd, arg] = s.split(":")
            interval = 30
            if (cmd === "track") shot.app.play(shot.app.view_[Number(arg)])
            else if (cmd === "line") { shot.app.gapPart = 0.5; shot.app.line = Number(arg) }
            else if (cmd === "spin") shot.feed.move(Number(arg))
            else if (cmd === "query") shot.app.query = arg
            else if (cmd === "page") shot.app.page = arg
            else if (cmd === "pad") shot.app.test(arg)
            else if (cmd === "wait") interval = Number(arg)
            else if (cmd === "log") {
                const d = shot.log.map(x => x[0]).slice(30).sort((a, b) => a - b)
                console.log("FRAMES", d.length, "median ms", (d[d.length >> 1] * 1000).toFixed(2), "p99", (d[Math.floor(d.length * 0.99)] * 1000).toFixed(2))
            } else if (cmd === "snap") {
                shot.root.grabToImage(r => { r.saveToFile(Sys.env("LENTA_SHOT") + "/" + arg + ".png"); next.start() })
                return
            }
            start()
        }
    }
}
