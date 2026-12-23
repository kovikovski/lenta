import QtQuick
import QtQuick.Dialogs
import QtCore

// Раздел саундпада: слева микрофон и громкости, справа звуки. Название звука само служит полосой проигрывания.
Item {
    id: root
    property var app
    property var pad
    property real u: 1
    property bool wide: true
    property int editing: -1
    readonly property string site: "https://vb-audio.com/Cable/"
    readonly property real side: wide ? 330 * u : width
    readonly property real small: Math.max(15, 21 * u)

    component Note: Text {
        color: root.app.soft
        textFormat: Text.PlainText; wrapMode: Text.Wrap
        font.family: root.app.face; font.pixelSize: root.small
    }
    component Act: Text {
        id: act
        signal hit
        height: 48; verticalAlignment: Text.AlignVCenter
        color: over.hovered ? root.app.key : root.app.paper
        font.family: root.app.face; font.weight: Font.Bold; font.pixelSize: Math.max(17, 23 * root.u)
        Behavior on color { ColorAnimation { duration: 200 } }
        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: act.hit() }
    }
    component Slider: Item {
        id: slider
        property string label
        property real value
        signal moved(real v)
        width: parent.width; height: 52
        Note { text: slider.label; font.weight: Font.Bold; color: root.app.paper }
        Note { anchors.right: parent.right; text: Math.round(slider.value * 100) + "%" }
        Item {
            y: 28; width: parent.width; height: 24
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: grip.hovered ? 8 : 4; radius: height / 2; color: root.app.paper; opacity: 0.16 }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * slider.value; height: grip.hovered ? 8 : 4; radius: height / 2; color: root.app.paper }
            HoverHandler { id: grip; cursorShape: Qt.PointingHandCursor }
            MouseArea {
                anchors.fill: parent
                onPressed: e => slider.moved(Math.max(0, Math.min(1, e.x / width)))
                onPositionChanged: e => slider.moved(Math.max(0, Math.min(1, e.x / width)))
                onWheel: e => slider.moved(Math.max(0, Math.min(1, slider.value + e.angleDelta.y / 2400)))
            }
        }
    }
    component Switch: Item {
        id: sw
        property string label
        property bool on
        signal flipped
        width: parent.width; height: 48
        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: 50; height: 28; radius: 14
            color: sw.on ? root.app.key : "#33343a"
            Behavior on color { ColorAnimation { duration: 260 } }
            Rectangle {
                y: 4; width: 20; height: 20; radius: 10
                x: sw.on ? parent.width - width - 4 : 4
                color: sw.on ? "#0b0b0d" : root.app.soft
                Behavior on x { NumberAnimation { duration: 320; easing.bezierCurve: root.app.ease } }
            }
        }
        Note {
            anchors.left: track.right; anchors.leftMargin: 14; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: sw.label; font.weight: Font.Bold; color: root.app.paper
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: sw.flipped() }
    }

    // широко - две колонки, узко - одна лента: сначала звуки, под ними настройки
    Flickable {
        id: roll
        width: root.width
        height: root.wide ? root.height : root.height - foot.height - 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        NumberAnimation on contentY { id: slide; running: false; duration: 500; easing.bezierCurve: root.app.ease }
        contentHeight: root.wide ? Math.max(height, desk.height) : desk.y + desk.height
    Column {
        id: desk
        y: root.wide ? 0 : (root.pad.sounds.length ? list.contentHeight : hollow.height) + 30 * root.u
        width: root.side
        spacing: 10 * root.u
        Text {
            width: parent.width
            text: root.pad.onAir ? "Звуки идут друзьям" : "Звуки слышишь только ты"
            wrapMode: Text.Wrap; lineHeight: 0.92
            color: root.app.paper
            font.family: "Lenta Sans Black"; font.weight: Font.ExtraBold; font.letterSpacing: -0.5
            font.pixelSize: 40 * root.u
        }
        Switch {
            label: "Отдавать звуки друзьям"
            on: root.pad.live
            onFlipped: root.pad.cable ? root.pad.power(!root.pad.live) : Qt.openUrlExternally(root.site)
        }
        Note {
            width: parent.width; topPadding: 6 * root.u
            text: root.pad.trouble || (!root.pad.cable ? "Чтобы звуки слышали в Discord, нужен бесплатный VB-CABLE. Поставь его и перезагрузи компьютер."
                : root.pad.astray ? "Windows выводит звук в кабель вместо наушников. Открой параметры звука и выбери для вывода свои наушники или колонки."
                : !root.pad.live ? "Включи, чтобы звуки слышали в Discord и играх."
                : root.pad.denied ? "Микрофон не открылся. Разреши его: Параметры - Конфиденциальность - Микрофон."
                : !root.pad.micName ? "Обычный микрофон не найден: друзья услышат звуки, но не голос."
                : "В Discord выбери микрофон «CABLE Output» и профиль Studio. Голос идёт туда же с «" + root.pad.micName + "».")
            color: root.pad.trouble ? root.app.key : root.app.soft
        }
        Act { visible: !root.pad.cable; text: "Скачать VB-CABLE"; onHit: Qt.openUrlExternally(root.site) }
        Switch {
            visible: root.pad.cable
            label: "Музыка из плеера тоже"
            on: root.pad.music
            onFlipped: root.pad.music = !root.pad.music
        }
        Item { width: 1; height: 4 * root.u }
        Slider { label: "Громкость тебе"; value: root.pad.mine; onMoved: v => root.pad.mine = v }
        Slider { visible: root.pad.cable; label: "Громкость собеседникам"; value: root.pad.theirs; onMoved: v => root.pad.theirs = v }
    }

        ListView {
            id: list
            x: root.wide ? root.side + 90 * root.u : 0
            width: root.width - x
            height: root.wide ? root.height - foot.height - 8 : contentHeight
            interactive: root.wide
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.pad.sounds
            spacing: 6 * root.u
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property var voice: { root.pad.sounds; return root.pad.voice(index) }
                readonly property bool playing: voice !== null && voice.playing
                readonly property bool edit: root.editing === index
                width: list.width; height: Math.max(56, 74 * root.u)

                Text {
                    id: digit
                    anchors.verticalCenter: parent.verticalCenter
                    width: 46 * root.u
                    text: row.index < 9 ? row.index + 1 : ""
                    color: row.playing ? root.app.key : root.app.soft
                    font.family: root.app.face; font.weight: Font.Bold; font.pixelSize: 34 * root.u
                }
                Item {
                    id: label
                    anchors.left: digit.right; anchors.right: tools.left; anchors.rightMargin: 12
                    height: parent.height
                    visible: !row.edit
                    Text {
                        id: name
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        text: row.modelData.name
                        textFormat: Text.PlainText; elide: Text.ElideRight
                        color: row.playing ? Qt.darker(root.app.paper, 1.9) : root.app.paper
                        font.family: "Lenta Sans Black"; font.weight: Font.ExtraBold; font.pixelSize: (root.wide ? 40 : 31) * root.u
                        x: hover.hovered && !row.playing ? 6 : 0
                        Behavior on x { NumberAnimation { duration: 320; easing.bezierCurve: root.app.ease } }
                    }
                    Item {
                        height: parent.height; clip: true
                        width: row.playing ? name.contentWidth * row.voice.part : 0
                        Behavior on width { enabled: row.playing; NumberAnimation { duration: 120 } }
                        Text { y: name.y; width: name.width; text: name.text; textFormat: Text.PlainText; elide: Text.ElideRight; color: root.app.key; font: name.font }
                    }
                    TapHandler { onTapped: root.pad.toggle(row.index) }
                }
                TextInput {
                    anchors.left: digit.right; anchors.right: tools.left
                    height: parent.height; verticalAlignment: TextInput.AlignVCenter
                    visible: row.edit; clip: true
                    color: root.app.key; selectionColor: root.app.key; selectedTextColor: "#0b0b0d"
                    font: name.font
                    onVisibleChanged: if (visible) { text = row.modelData.name; forceActiveFocus(); selectAll() }
                    onAccepted: { root.editing = -1; root.pad.rename(row.index, text) }
                    onActiveFocusChanged: if (!activeFocus && row.edit) root.editing = -1
                    Keys.onEscapePressed: root.editing = -1
                }
                Row {
                    id: tools
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    Row {
                        opacity: hover.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        Icon { app: root.app; size: 20; path: "M5 19 L6 15 L16.5 4.5 L19.5 7.5 L9 18 Z"; onClicked: root.editing = row.index }
                        Icon { app: root.app; size: 20; path: "M6 6 L18 18 M18 6 L6 18"; onClicked: root.pad.remove(row.index) }
                    }
                    Text {
                        width: 52; height: 48
                        horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter
                        text: !row.voice ? "" : row.voice.broken ? "сбой" : root.app.clock(row.voice.duration)
                        color: root.app.soft; font.family: root.app.face; font.weight: Font.Bold; font.pixelSize: root.small
                    }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            }
        }
        Note {
            id: hollow
            visible: !root.pad.sounds.length
            x: list.x; width: list.width
            text: "Положи звуки в папку «Саундпад» внутри «Музыки», они появятся здесь сами"
            font.pixelSize: 30 * root.u
        }
    }
        Row {
            id: foot
            x: list.x
            anchors.bottom: parent.bottom
            height: 48; spacing: 34 * root.u
            Act { text: "Добавить звук"; onHit: files.open() }
            Act { text: "Открыть папку"; onHit: Qt.openUrlExternally(Sys.url(PadFolder.path)) }
            Act {
                readonly property bool low: roll.contentY > 20
                visible: !root.wide
                text: low ? "К звукам" : "Настройки"
                onHit: slide.to = low ? 0 : Math.max(0, Math.min(desk.y, roll.contentHeight - roll.height)), slide.restart()
            }
            Act { text: "Остановить всё"; onHit: root.pad.stop() }
            Note { height: 48; verticalAlignment: Text.AlignVCenter; visible: root.wide && list.width > 540; text: "Ctrl+Alt+номер, 0 - стоп" }
        }

    Connections { target: root.pad; function onBrowse() { files.open() } }
    DropArea {
        id: drop
        anchors.fill: parent
        onDropped: e => { if (e.hasUrls) { root.pad.add(e.urls); e.accept() } }
        Rectangle { anchors.fill: parent; anchors.margins: -20; color: root.app.key; opacity: drop.containsDrag ? 0.14 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } }
    }
    FileDialog {
        id: files
        title: "Выбери звуки"
        currentFolder: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Звуки (*.mp3 *.wav *.ogg *.opus *.flac *.m4a *.aac *.mp4 *.webm)"]
        onAccepted: root.pad.add(Array.from(selectedFiles))
    }
}
