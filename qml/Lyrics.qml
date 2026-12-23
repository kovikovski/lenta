import QtQuick

// Живой текст. Строки едут не плитой, а волной: ближняя трогается первой, дальние догоняют.
Item {
    id: root
    property var app
    property real u: 1
    property bool wide: true
    readonly property bool synced: app.synced
    readonly property real anchor: height * 0.4
    readonly property real rest: 0.78
    property int line: app.line
    property int shown: -1
    signal wave(real delta, int from)

    function place(jump) {
        const it = rows.itemAt(Math.max(0, line))
        if (!synced || !it) return
        const to = anchor - it.y - it.height / 2, delta = sheet.y - to
        sheet.y = to
        if (!jump && Math.abs(delta) > 0.5) wave(delta, line)
        shown = line
    }
    onLineChanged: place(shown < 0 || Math.abs(line - shown) > 3)
    onHeightChanged: Qt.callLater(place, true)
    onWidthChanged: Qt.callLater(place, true)
    Connections {
        target: root.app
        function onLyricsChanged() { root.shown = -1; sheet.y = root.synced ? root.anchor : 0; flick.contentY = 0; Qt.callLater(root.place, true) }
    }

    Item {
        anchors.fill: parent
        clip: true
        visible: root.synced
        Column {
            id: sheet
            width: parent.width
            spacing: 14 * root.u
            Repeater {
                id: rows
                model: root.synced ? root.app.lyrics : []
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property int off: index - root.line
                    readonly property bool on: off === 0
                    readonly property bool gap: modelData[1] === ""
                    // у краёв строка гаснет целиком и никогда не режется пополам
                    readonly property real head: sheet.y + y + shift.y + height * 0.14
                    readonly property real tail: root.height - head - height * 0.72
                    readonly property real veil: Math.max(0, Math.min(1, head / (50 * root.u))) * Math.max(0, Math.min(1, tail / (60 * root.u)))
                    property real lit: on ? 1 : 0
                    width: sheet.width
                    height: gap ? 44 * root.u : words.implicitHeight
                    opacity: veil * (lit + (1 - lit) * (off < 0 ? 0.20 : Math.max(0.16, 0.50 - 0.07 * off)))
                    Behavior on lit { NumberAnimation { duration: 420; easing.bezierCurve: root.app.ease } }

                    transform: Translate { id: shift }
                    Connections {
                        target: root
                        function onWave(delta, from) {
                            slide.stop()
                            shift.y += delta
                            hold.duration = Math.max(0, Math.min(7, row.index - from + 1)) * 32
                            slide.start()
                        }
                    }
                    SequentialAnimation {
                        id: slide
                        PauseAnimation { id: hold }
                        NumberAnimation { target: shift; property: "y"; to: 0; duration: 760; easing.bezierCurve: root.app.ease }
                    }

                    Text {
                        id: words
                        visible: !row.gap
                        width: parent.width
                        text: row.modelData[1]
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        renderType: Text.CurveRendering
                        lineHeight: 1.02
                        color: hover.hovered && !row.on ? root.app.key : root.app.paper
                        font.family: root.app.voice; font.weight: Font.Bold; font.italic: true
                        font.pixelSize: (root.wide ? 40 : 34) * root.u
                        transformOrigin: Item.Left
                        scale: root.rest + (1 - root.rest) * row.lit
                    }
                    // проигрыш: три точки заполняются до следующей строки
                    Row {
                        visible: row.gap
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12 * root.u
                        Repeater {
                            model: 3
                            Rectangle {
                                required property int index
                                readonly property real part: row.on ? Math.max(0, Math.min(1, root.app.gapPart * 3 - index)) : 0
                                width: 13 * root.u; height: width; radius: width / 2
                                color: root.app.paper
                                opacity: 0.25 + 0.75 * part
                            }
                        }
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.app.seek((row.modelData[0] - root.app.offset) * 1000 + 40) }
                }
            }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        visible: !root.synced
        clip: true
        contentHeight: plain.height
        boundsBehavior: Flickable.StopAtBounds
        Text {
            id: plain
            width: parent.width
            text: root.synced ? "" : root.app.lyrics.map(l => l[1]).join("\n")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeight: 1.15
            color: root.app.paper
            opacity: 0.8
            font.family: root.app.voice; font.italic: true; font.pixelSize: 28 * root.u
        }
    }
}
