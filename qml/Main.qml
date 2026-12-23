import QtQuick
import QtQuick.Dialogs
import QtMultimedia

Window {
    id: win
    readonly property var test: (Sys.env("LENTA_SIZE") || "").split("x").map(Number)
    title: "Лента"
    width: test[0] || Math.max(1000, Math.min(1600, Screen.desktopAvailableWidth * 0.92))
    height: test[1] || Math.max(640, Math.min(900, Screen.desktopAvailableHeight * 0.9))
    minimumWidth: 1000; minimumHeight: 640
    color: "#08080a"
    visible: true

Item {
    id: app
    anchors.fill: parent

    readonly property color paper: "#f4f3f1"
    readonly property color soft: "#a3a2a6"
    readonly property string face: "Lenta Sans"
    readonly property string voice: "Noto Serif Display"
    readonly property var ease: [0.16, 1, 0.3, 1, 1, 1]

    // цвета текущей обложки: key - акцент, fill - второй свет
    property color key: "#e6dccb"
    property color fill: "#5b6478"
    Behavior on key { ColorAnimation { duration: 900; easing.bezierCurve: app.ease } }
    Behavior on fill { ColorAnimation { duration: 900; easing.bezierCurve: app.ease } }

    property var tracks: []
    property var byId: ({})
    property var playlists: []
    property var liked: []
    property string list: "Все треки"
    property string query: ""
    property var view_: []          // id в ленте
    property var current: null
    property var history: []
    property bool shuffle: false
    property bool repeatOne: false
    property bool visual: true
    property real volume: 0.8
    property real offset: 0         // сдвиг текста, сек
    property var lyrics: []
    property bool synced: false
    property string lyricsNote: ""
    property int line: -1
    property alias bars: ears.bars
    property real gapPart: 0        // сколько прошло от проигрыша, 0..1
    readonly property bool bare: tracks.length === 0      // музыки нет или она ещё читается
    property string page: "player"   // player | pad
    property bool hasText: false    // раскладка: с текстом или только обложка
    property bool restored: false
    property int failures: 0
    property bool scanned: false     // папка с музыкой прочитана хотя бы раз

    function url(path) { return Sys.url(path) }
    function clock(ms) {
        const s = Math.max(0, Math.floor(ms / 1000))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    function rebuild() {
        let ids
        if (list === "Любимые") ids = liked.slice()
        else {
            const p = playlists.find(x => x.name === list)
            ids = p ? p.ids : tracks.map(t => t.id)
        }
        const q = query.trim().toLowerCase()
        if (q) ids = ids.filter(i => byId[i] && (byId[i].artist + " " + byId[i].title).toLowerCase().indexOf(q) >= 0)
        view_ = ids.filter(i => byId[i])
    }

    function play(id, remember) {
        const t = byId[id]
        if (!t) return
        if (current && remember !== false) history = history.concat([current.id]).slice(-100)
        current = t
        player.source = url(t.file)
        player.play()
        lookup()
        save()
    }

    function lookup() {
        lyrics = []; line = -1; lyricsNote = ""
        LyricsFinder.find(current.id, current.artist, current.title, current.duration)
    }

    function step(dir) {
        if (!view_.length) return
        if (dir < 0 && history.length) {
            const h = history.slice(), id = h.pop()
            history = h
            return play(id, false)
        }
        let i = current ? view_.indexOf(current.id) : -1
        if (shuffle && view_.length > 1) {
            let n
            do { n = Math.floor(Math.random() * view_.length) } while (n === i)
            i = n
        } else i = (i + dir + view_.length) % view_.length
        play(view_[i])
    }

    function toggle() {
        if (!current) return view_.length ? play(view_[0]) : undefined
        player.playbackState === MediaPlayer.PlayingState ? player.pause() : player.play()
    }

    function seek(ms) {
        player.position = Math.max(0, Math.min(player.duration - 500, ms))
        board.align()
    }

    function like() {
        if (!current) return
        const id = current.id
        liked = liked.indexOf(id) >= 0 ? liked.filter(x => x !== id) : [id].concat(liked)
        if (list === "Любимые") rebuild()
        save()
    }

    function findLine() {
        if (!synced) return
        const pos = player.position / 1000 + offset
        let i = -1
        while (i + 1 < lyrics.length && lyrics[i + 1][0] <= pos) i++
        line = i
        if (i >= 0 && lyrics[i][1] === "" && i + 1 < lyrics.length)
            gapPart = (pos - lyrics[i][0]) / (lyrics[i + 1][0] - lyrics[i][0])
    }

    // паузы длиннее 4 секунд превращаются в точки, короткие пустые строки выкидываются
    function tidy(lines) {
        const out = []
        if (lines.length && lines[0][0] > 4) out.push([0, ""])
        lines.forEach((l, i) => {
            if (l[1] !== "") return out.push(l)
            const next = lines[i + 1]
            if (next && next[0] - l[0] > 4 && out.length && out[out.length - 1][1] !== "") out.push(l)
        })
        return out
    }

    function paint(colors) {
        let best = null, second = null, top = 0, other = 0
        const list = []
        for (let i = 0; i < colors.length; i++) list.push(colors[i])
        list.forEach(c => {
            const w = c.hslSaturation * (1 - Math.abs(c.hslLightness * 2 - 1)) * (0.4 + c.hsvValue)
            if (w > top) { top = w; best = c }
        })
        if (!best || top < 0.12) {          // чёрно-белая обложка: свет остаётся нейтральным
            key = "#e6dccb"; fill = "#5b6478"
            return
        }
        list.forEach(c => {
            let gap = Math.abs(c.hslHue - best.hslHue); gap = Math.min(gap, 1 - gap)
            const w = c.hslSaturation * (1 - Math.abs(c.hslLightness * 2 - 1)) * Math.min(1, gap * 5)
            if (w > other) { other = w; second = c }
        })
        const h = best.hslHue
        // синие и фиолетовые темнее на глаз, им нужно больше светлоты
        const deep = h > 0.58 && h < 0.86 ? 0.07 : 0
        key = Qt.hsla(h, Math.max(0.5, Math.min(0.88, best.hslSaturation)), 0.62 + deep, 1)
        fill = other > 0.05 ? Qt.hsla(second.hslHue, Math.max(0.4, Math.min(0.75, second.hslSaturation)), 0.5, 1)
                            : Qt.hsla((h + 0.93) % 1, 0.45, 0.45, 1)
    }

    readonly property string art: current && current.cover ? current.cover : ""
    onArtChanged: if (art) paint(Sys.palette(art))

    function save() {
        if (!restored) return
        Sys.store("state.json", JSON.stringify({
            liked: liked, list: list, last: current ? current.id : 0, volume: volume,
            shuffle: shuffle, repeatOne: repeatOne, visual: visual, folder: chosen
        }))
    }

    onListChanged: { rebuild(); save() }
    onQueryChanged: rebuild()
    onVolumeChanged: save()
    onShuffleChanged: save()
    onRepeatOneChanged: save()
    onVisualChanged: save()
    onOffsetChanged: findLine()

    property string chosen: ""        // папка с музыкой, пусто - стандартная «Музыка»
    property var past: ({})
    function pick(url) {
        chosen = Sys.local(url)
        list = "Все треки"
        Library.folder = chosen
        save()
    }

    Component.onCompleted: {
        try { past = JSON.parse(Sys.load("state.json")) } catch (e) {}
        chosen = past.folder || ""
        liked = past.liked || []
        if (past.volume !== undefined) volume = past.volume
        shuffle = !!past.shuffle; repeatOne = !!past.repeatOne
        visual = past.visual !== false
        Library.folder = chosen
    }
    Connections {
        target: Library
        function onLoaded(tracks, playlists) {
            const m = {}
            tracks.forEach(t => m[t.id] = t)
            app.byId = m; app.tracks = tracks; app.playlists = playlists
            if (app.current && m[app.current.id]) app.current = m[app.current.id]
            if (app.list !== "Любимые" && !playlists.find(p => p.name === app.list)) app.list = "Все треки"
            app.rebuild()
            if (tracks.length) Qt.callLater(app.restore)
        }
        function onScanningChanged() { if (!Library.scanning) { app.scanned = true; app.restored = true } }
    }

    function restore() {
        if (current) return
        if (past.list && (past.list === "Любимые" || playlists.find(p => p.name === past.list))) list = past.list
        const id = past.last && byId[past.last] ? past.last : view_[0]
        if (id) {
            current = byId[id]
            player.source = url(current.file)
            lookup()
        }
        restored = true
    }

    MediaPlayer {
        id: player
        audioOutput: AudioOutput { device: board.ears; volume: app.volume * app.volume }
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.EndOfMedia) {
                if (app.repeatOne) { position = 0; play() }
                else app.step(1)
            } else if (mediaStatus === MediaPlayer.BufferedMedia) app.failures = 0
        }
        onErrorOccurred: (error, message) => {
            console.warn("не играет:", app.current ? app.current.file : "", message)
            if (++app.failures < 5) app.step(1)
        }
        onPositionChanged: app.findLine()
    }

    Connections {
        target: LyricsFinder
        function onFound(id, synced, lines, failed) {
            if (!app.current || id !== app.current.id) return
            app.synced = synced
            app.lyrics = synced ? app.tidy(lines) : lines
            app.hasText = lines.length > 0
            app.lyricsNote = failed ? "Не удалось загрузить текст: lrclib.net не отвечает" : !lines.length ? "Текста для этого трека нет" : ""
            app.findLine()
        }
    }

    Spectrum {
        id: ears
        player: player
        running: app.visual && player.playbackState === MediaPlayer.PlayingState
    }

    Soundboard { id: board; app: app; player: player }

    function test(what) {       // только для Shot.qml
        if (what === "on" || what === "off") board.power(what === "on")
        else if (what === "music") board.music = !board.music
        else if (what === "song") play(current.id)
        else if (what === "say") console.log("PAD live", board.live, "onAir", board.onAir, "звуков", board.sounds.length, "играет", board.sounds.map((x, i) => board.voice(i).playing), "ошибка:", board.trouble)
        else if (what === "quit") Qt.quit()
        else if (what === "ears") console.log("BARS", app.bars.length, "max", Math.max(...app.bars).toFixed(2), "позиция", player.position, "трек", current ? current.title : "нет", "mic", board.report())
        else board.play(Number(what) - 1)
    }

    Connections {
        target: Hotkeys
        function onPressed(digit) { digit ? board.play(digit - 1) : board.stop() }
    }
    FolderDialog {
        id: where
        title: "Папка с музыкой"
        currentFolder: Sys.url(Library.folder)
        onAccepted: app.pick(selectedFolder)
    }

        Item {
            id: root
            anchors.fill: parent
            focus: true

            readonly property bool wide: width >= 1240
            readonly property real u: Math.max(0.66, Math.min(1.5, Math.min(height / 1080, width / (wide ? 1920 : 1180))))
            readonly property real mainX: wide ? 740 * u : Math.round(width * 0.44)
            readonly property real mainW: width - mainX - (wide ? 88 : 40) * u
            readonly property real roof: 214 * u
            readonly property real floor: height - 322 * u
            // нет текста - обложка занимает всю высоту, название уходит вправо от неё
            readonly property bool solo: wide && !app.hasText

            Keys.onPressed: e => {
                if (e.key === Qt.Key_Space) app.toggle()
                else if (e.key === Qt.Key_Down) feed.move(1)
                else if (e.key === Qt.Key_Up) feed.move(-1)
                else if (e.key === Qt.Key_PageDown) feed.move(7)
                else if (e.key === Qt.Key_PageUp) feed.move(-7)
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (feed.index >= 0) app.play(app.view_[feed.index]) }
                else if (e.key === Qt.Key_Right) app.seek(player.position + 5000)
                else if (e.key === Qt.Key_Left) app.seek(player.position - 5000)
                else if (e.key === Qt.Key_N) app.step(1)
                else if (e.key === Qt.Key_P) app.step(-1)
                else if (e.key === Qt.Key_F && !(e.modifiers & Qt.ControlModifier)) app.like()
                else if (e.key === Qt.Key_L) { if (app.current) feed.locate(app.current.id) }
                else if (e.key === Qt.Key_Slash || e.key === Qt.Key_F) search.forceActiveFocus()
                else if (e.key === Qt.Key_Escape) search.text = ""
                else return
                e.accepted = true
            }

            ShaderEffect {
                anchors.fill: parent
                property real time: spectrum.clock
                property real bass: spectrum.bass
                property size size: Qt.size(width, height)
                property point lamp: Qt.point(cover.x + cover.width / 2, cover.y + cover.height / 2)
                property color key: app.key
                property color fill: app.fill
                blending: false
                fragmentShader: "qrc:/shaders/light.frag.qsb"
            }

            Visualizer {
                id: spectrum
                app: app
                u: root.u
                x: root.mainX - 40 * root.u
                width: root.width - x
                height: parent.height
                raw: app.bars
                playing: app.visual && player.playbackState === MediaPlayer.PlayingState
                opacity: app.visual ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400 } }
            }

            Feed {
                id: feed
                app: app
                ids: app.view_
                tight: !root.wide
                u: root.u
                width: root.mainX - (root.wide ? 60 : 34) * root.u
                height: parent.height
                Connections { target: app; function onCurrentChanged() { if (app.current) feed.locate(app.current.id, !app.restored) } }
            }

            // плейлисты и поиск
            Flickable {
                id: strip
                x: root.mainX; y: 124 * root.u
                width: root.wide ? root.mainW - 260 * root.u - 70 : root.mainW - 60
                height: 56
                contentWidth: tabs.width; clip: true
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                opacity: tabs.opacity
                WheelHandler { onWheel: e => strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX - (e.angleDelta.y + e.angleDelta.x) / 2)) }
            Row {
                id: tabs
                spacing: (root.wide ? 34 : 26) * root.u
                // в узком окне открытый поиск занимает место вкладок
                opacity: find.open && !root.wide ? 0 : 1
                enabled: opacity === 1
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Repeater {
                    model: ["Все треки", "Любимые", "Саундпад"].concat(app.playlists.map(p => p.name))
                    Item {
                        id: tab
                        required property string modelData
                        readonly property bool on: modelData === "Саундпад" ? app.page === "pad" : app.page === "player" && app.list === modelData
                        width: name.implicitWidth; height: 48
                        Text {
                            id: name
                            anchors.verticalCenter: parent.verticalCenter
                            text: tab.modelData
                            color: tab.on || tabHover.hovered ? app.paper : app.soft
                            font.family: app.face; font.weight: Font.Bold; font.pixelSize: Math.max(17, 23 * root.u)
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }
                        Rectangle {
                            y: name.y + name.height + 1
                            height: 3; color: app.key
                            width: tab.on ? parent.width : 0
                            Behavior on width { NumberAnimation { duration: 420; easing.bezierCurve: app.ease } }
                        }
                        HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: {
                            if (tab.modelData === "Саундпад") app.page = "pad"
                            else { app.page = "player"; app.list = tab.modelData }
                            root.forceActiveFocus()
                        } }
                    }
                }
            }
            }
            Item {
                id: find
                readonly property bool open: search.activeFocus || search.text !== ""
                height: 48
                width: root.wide ? 260 * root.u + 40 : open ? root.mainW : 48
                x: root.mainX + root.mainW - width
                y: strip.y
                Icon {
                    app: app
                    x: find.open ? 0 : parent.width - width + 12
                    path: "M10.5 4 A6.5 6.5 0 1 0 10.5 17 A6.5 6.5 0 1 0 10.5 4 M15.4 15.4 L20 20"
                    size: 22
                    onClicked: search.forceActiveFocus()
                    Behavior on x { NumberAnimation { duration: 420; easing.bezierCurve: app.ease } }
                }
                TextInput {
                    id: search
                    x: 46; width: parent.width - x; height: parent.height
                    verticalAlignment: TextInput.AlignVCenter
                    color: app.paper; selectionColor: app.key; selectedTextColor: "#08080a"
                    font.family: app.face; font.weight: Font.Bold; font.pixelSize: Math.max(17, 23 * root.u)
                    clip: true
                    onTextChanged: app.query = text
                    onAccepted: { if (feed.index >= 0) app.play(app.view_[feed.index]); root.forceActiveFocus() }
                    Keys.onEscapePressed: { text = ""; root.forceActiveFocus() }
                    Keys.onDownPressed: feed.move(1)
                    Keys.onUpPressed: feed.move(-1)
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.activeFocus && !search.text
                        text: "Трек или артист"; color: app.soft; font: search.font
                    }
                }
            }

            PadPage {
                app: app; pad: board
                u: root.u; wide: root.wide
                x: root.mainX; y: root.roof
                width: root.mainW; height: root.floor - y
                opacity: app.page === "pad" ? 1 : 0
                visible: opacity > 0; enabled: app.page === "pad"
                Behavior on opacity { NumberAnimation { duration: 300; easing.bezierCurve: app.ease } }
            }

            Cover {
                id: cover
                app: app
                opacity: app.page === "player" && !app.bare ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 300; easing.bezierCurve: app.ease } }
                readonly property real zone: root.floor - root.roof
                source: app.current && app.current.cover ? app.url(app.current.cover) : ""
                letter: app.current ? app.current.title.charAt(0).toUpperCase() : ""
                x: root.mainX; y: root.roof
                width: !root.wide ? (app.hasText ? 190 * root.u : Math.min(root.mainW, zone - 200 * root.u)) : root.solo ? zone : Math.min(zone - 142 * root.u, 430 * root.u)
                height: width
                Behavior on width { enabled: app.restored; NumberAnimation { duration: 700; easing.bezierCurve: app.ease } }
            }

            // название: под обложкой, а без текста песни крупно справа от неё
            Item {
                id: names
                opacity: cover.opacity; visible: opacity > 0
                readonly property bool side: root.wide ? root.solo : app.hasText
                x: side ? cover.x + cover.width + (root.wide ? 48 : 26) * root.u : root.mainX
                y: side ? cover.y : cover.y + cover.height + 20 * root.u
                width: side ? root.mainX + root.mainW - x : cover.width
                height: side ? cover.height : root.floor - y
                Column {
                    width: parent.width
                    y: names.side && root.wide ? parent.height - height + 6 * root.u : 0
                    spacing: 4 * root.u
                    Text {
                        id: title
                        width: parent.width
                        text: app.current ? app.current.title : "Выбери трек"
                        textFormat: Text.PlainText; wrapMode: Text.Wrap; elide: Text.ElideRight
                        maximumLineCount: root.solo ? 4 : 2
                        color: app.paper
                        lineHeight: 0.9
                        font.family: "Lenta Sans Black"; font.weight: Font.ExtraBold
                        font.letterSpacing: -0.5
                        font.pixelSize: (root.solo ? (text.length > 44 ? 48 : text.length > 22 ? 62 : 84) : text.length > 40 ? 34 : 46) * root.u
                    }
                    Text {
                        width: parent.width
                        text: app.current ? app.current.artist : "Крути колесо и жми на обложку"
                        textFormat: Text.PlainText; wrapMode: Text.Wrap; elide: Text.ElideRight
                        maximumLineCount: root.solo ? 2 : 1
                        color: app.key
                        font.family: app.face; font.weight: Font.Bold; font.pixelSize: (root.solo ? 36 : 27) * root.u
                    }
                    Text {
                        width: parent.width
                        visible: app.lyricsNote !== "" && app.current !== null
                        topPadding: 14 * root.u
                        text: app.lyricsNote; wrapMode: Text.Wrap
                        color: app.soft; font.family: app.face; font.pixelSize: Math.max(15, 21 * root.u)
                    }
                }
            }

            Lyrics {
                id: words
                app: app
                u: root.u
                wide: root.wide
                opacity: cover.opacity; visible: app.hasText && opacity > 0
                x: root.wide ? root.mainX + 430 * root.u + 84 * root.u : root.mainX
                y: root.wide ? root.roof - 20 * root.u : cover.y + cover.height + 24 * root.u
                width: root.mainX + root.mainW - x
                height: root.floor - y + 10 * root.u
                HoverHandler { id: overWords }
                // сдвиг текста нужен редко, поэтому виден только под курсором
                Row {
                    anchors.right: parent.right; anchors.top: parent.top
                    visible: opacity > 0
                    opacity: overWords.hovered && app.synced ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    Icon { app: app; size: 20; path: "M15 6 L9 12 L15 18"; hint: ""; onClicked: app.offset -= 0.5 }
                    Text {
                        height: 48; verticalAlignment: Text.AlignVCenter
                        text: app.offset === 0 ? "сдвиг текста" : (app.offset > 0 ? "раньше на " : "позже на ") + Math.abs(app.offset).toFixed(1) + " с"
                        color: app.soft; font.family: app.face; font.weight: Font.Bold; font.pixelSize: 16
                    }
                    Icon { app: app; size: 20; path: "M9 6 L15 12 L9 18"; hint: ""; onClicked: app.offset += 0.5 }
                }
            }

            // первый запуск: музыки ещё нет
            Column {
                x: root.mainX; y: root.roof
                width: Math.min(root.mainW, 900 * root.u)
                spacing: 18 * root.u
                visible: app.bare && app.page === "player"
                Text {
                    width: parent.width; wrapMode: Text.Wrap; lineHeight: 0.9
                    text: Library.scanning ? "Читаю музыку" : "Где твоя музыка?"
                    color: app.paper; font.family: "Lenta Sans Black"; font.weight: Font.ExtraBold; font.letterSpacing: -0.5
                    font.pixelSize: 84 * root.u
                }
                Text {
                    width: parent.width; wrapMode: Text.Wrap
                    text: Library.scanning ? "В первый раз это может занять минуту." : "В папке " + Library.folder.split("/").join(Qt.platform.os === "windows" ? "\\" : "/") + " песен нет. Выбери другую или положи сюда mp3, m4a, flac, ogg или wav."
                    color: app.soft; font.family: app.face; font.pixelSize: Math.max(17, 28 * root.u)
                }
                Rectangle {
                    visible: !Library.scanning
                    width: call.implicitWidth + 56; height: 56; radius: 28
                    color: callHover.hovered ? Qt.lighter(app.key, 1.12) : app.key
                    Text { id: call; anchors.centerIn: parent; text: "Выбрать папку"; color: "#0b0b0d"; font.family: app.face; font.weight: Font.Bold; font.pixelSize: 22 }
                    HoverHandler { id: callHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: where.open() }
                }
            }

            // перемотка
            Item {
                id: seek
                visible: !app.bare
                x: root.mainX; width: root.mainW
                y: root.height - 292 * root.u; height: 32
                readonly property real part: player.duration > 0 ? player.position / player.duration : 0
                readonly property bool hot: seekHover.hovered || seekArea.pressed
                Text {
                    id: t0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52 ; text: app.clock(seek.hot ? player.duration * seekArea.at : player.position)
                    color: seek.hot ? app.paper : app.soft
                    font.family: app.face; font.weight: Font.Bold; font.pixelSize: 17
                }
                Text {
                    id: t1
                    anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right
                    width: 52; horizontalAlignment: Text.AlignRight
                    text: app.clock(player.duration); color: app.soft
                    font.family: app.face; font.weight: Font.Bold; font.pixelSize: 17
                }
                Item {
                    id: rail
                    anchors.left: t0.right; anchors.right: t1.left
                    height: parent.height
                    property real thick: seek.hot ? 8 : 4
                    Behavior on thick { NumberAnimation { duration: 260; easing.bezierCurve: app.ease } }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: rail.thick; radius: height / 2; color: app.paper; opacity: 0.16 }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(height, parent.width * seek.part); height: rail.thick; radius: height / 2; color: app.key }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: rail.width * seek.part - width / 2
                        width: 18; height: 18; radius: 9; color: app.paper
                        scale: seek.hot ? 1 : 0
                        Behavior on scale { NumberAnimation { duration: 260; easing.bezierCurve: app.ease } }
                    }
                    HoverHandler { id: seekHover; cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        id: seekArea
                        anchors.fill: parent
                        hoverEnabled: true
                        readonly property real at: Math.max(0, Math.min(1, mouseX / width))
                        onPressed: app.seek(player.duration * at)
                        onPositionChanged: if (pressed) app.seek(player.duration * at)
                    }
                }
            }

            // управление
            Row {
                id: deck
                visible: !app.bare
                x: root.mainX - 12; y: seek.y + 38
                height: 64
                spacing: root.wide ? 6 : 0
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; solid: true; size: 28; path: "M19 5 V19 L8 12 Z M5 5 H7.2 V19 H5 Z"; onClicked: app.step(-1) }
                Item {
                    width: 72; height: 64
                    Rectangle {
                        anchors.centerIn: parent
                        width: 62; height: 62; radius: 31
                        color: playHover.hovered ? Qt.lighter(app.key, 1.12) : app.key
                        scale: playTap.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: 180; easing.bezierCurve: app.ease } }
                        Icon {
                            anchors.centerIn: parent
                            app: app; solid: true; size: 27; tint: "#0b0b0d"; enabled: false
                            path: player.playbackState === MediaPlayer.PlayingState ? "M6.5 5 H10 V19 H6.5 Z M14 5 H17.5 V19 H14 Z" : "M8.5 4.5 V19.5 L20 12 Z"
                        }
                    }
                    HoverHandler { id: playHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: playTap; onTapped: app.toggle() }
                }
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; solid: true; size: 28; path: "M5 5 V19 L16 12 Z M16.8 5 H19 V19 H16.8 Z"; onClicked: app.step(1) }
                Item { width: root.wide ? 26 : 4; height: 1 }
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; on: app.shuffle; hint: "вперемешку"
                    path: "M3 7 H6 C10 7 12 17 16 17 H21 M18 14 L21 17 L18 20 M3 17 H6 C7.6 17 8.8 15.6 9.9 13.8 M13 9.6 C13.9 8 14.8 7 16 7 H21 M18 4 L21 7 L18 10"
                    onClicked: app.shuffle = !app.shuffle }
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; on: app.repeatOne; hint: "повтор трека"
                    path: "M4 12 V10 A3 3 0 0 1 7 7 H20 M17 4 L20 7 L17 10 M20 12 V14 A3 3 0 0 1 17 17 H4 M7 14 L4 17 L7 20"
                    onClicked: app.repeatOne = !app.repeatOne }
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; hint: "в любимые"
                    on: app.current !== null && app.liked.indexOf(app.current.id) >= 0; solid: on
                    path: "M12 20.5 C5 15.5 2.5 12 2.5 8.6 C2.5 5.8 4.6 4 7 4 C9 4 10.9 5 12 7 C13.1 5 15 4 17 4 C19.4 4 21.5 5.8 21.5 8.6 C21.5 12 19 15.5 12 20.5 Z"
                    onClicked: app.like() }
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: root.width - root.mainX - root.mainW
                y: deck.y; height: 64
                visible: !app.bare
                spacing: root.wide ? 6 : 0
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; size: 23; on: app.visual; hint: "визуализация"
                    path: "M4 14 V20 M9.3 8 V20 M14.6 4 V20 M20 11 V20"
                    onClicked: app.visual = !app.visual }
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; size: 23; hint: "папка с музыкой"
                    path: "M3 18.5 V5.5 H9.5 L12 8.5 H21 V18.5 Z"
                    onClicked: where.open() }
                Item { width: root.wide ? 12 : 0; height: 1 }
                Icon { anchors.verticalCenter: parent.verticalCenter; app: app; size: 24
                    property real last: 0.8
                    path: app.volume > 0 ? "M4 9.5 H8 L13 5 V19 L8 14.5 H4 Z M16.5 9 C18 10.7 18 13.3 16.5 15 M19 6.5 C22 9.8 22 14.2 19 17.5" : "M4 9.5 H8 L13 5 V19 L8 14.5 H4 Z M17 9.5 L22 14.5 M22 9.5 L17 14.5"
                    onClicked: if (app.volume > 0) { last = app.volume; app.volume = 0 } else app.volume = last }
                Item {
                    id: vol
                    width: root.wide ? 120 : 44; height: 64
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: volHover.hovered ? 8 : 4; radius: height / 2; color: app.paper; opacity: 0.16 }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * app.volume; height: volHover.hovered ? 8 : 4; radius: height / 2; color: app.paper }
                    HoverHandler { id: volHover; cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        anchors.fill: parent
                        function put(x) { app.volume = Math.max(0, Math.min(1, x / width)) }
                        onPressed: e => put(e.x)
                        onPositionChanged: e => put(e.x)
                        onWheel: e => app.volume = Math.max(0, Math.min(1, app.volume + e.angleDelta.y / 2400))
                    }
                }
            }
            Loader {
                active: Sys.env("LENTA_SHOT") !== ""
                source: active ? "Shot.qml" : ""
                onLoaded: { item.app = app; item.root = root; item.feed = feed; item.visual = spectrum }
            }
        }
    }
}