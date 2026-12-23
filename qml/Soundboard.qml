import QtQuick
import QtMultimedia

// Саундпад: каждый звук играет двумя плеерами сразу - тебе в наушники и в виртуальный кабель, который друзья слышат как микрофон
Item {
    id: root
    property var app
    property MediaPlayer player      // основной плеер, чтобы отдавать музыку собеседникам

    property var sounds: []          // [{file, name}]
    readonly property bool live: wanted && mic.cable     // звуки и голос идут в кабель
    readonly property bool cable: mic.cable
    readonly property string micName: mic.name
    property string trouble: ""
    property bool music: false       // музыка из плеера тоже идёт друзьям
    property real mine: 0.7
    property real theirs: 1
    property bool wanted: true       // включать вместе с плеером
    property int fresh: 0            // растёт, когда готовы громкие копии
    property bool ready: false
    readonly property bool onAir: live
    Mic { id: mic; on: root.wanted }
    readonly property alias ears: mic.ears
    readonly property alias astray: mic.astray
    readonly property alias denied: mic.denied
    function report() { return "кабель " + cable + ", микрофон «" + micName + "», уровень " + mic.level.toFixed(4) }

    signal browse                    // открыть окно выбора файлов
    function voice(i) { return i >= 0 && i < voices.count ? voices.objectAt(i) : null }
    function play(i) { const v = voice(i); if (v) v.start() }
    function toggle(i) { const v = voice(i); if (v) v.playing ? v.stop() : v.start() }
    function stop() { for (let i = 0; i < voices.count; i++) voices.objectAt(i).stop() }
    function power(on) { wanted = on; trouble = ""; save() }
    function add(urls) {
        if (!urls.length) return
        trouble = PadFolder.add(urls) ? "" : "Это не звук: подойдут mp3, wav, ogg, opus, flac, m4a"
    }
    function rename(i, name) {
        name = name.trim()
        if (!name || name === sounds[i].name) return
        sounds = sounds.map((s, k) => k === i ? { file: s.file, name: name } : s)
        save()
    }
    function remove(i) {
        PadFolder.remove(sounds[i].file)
        sounds = sounds.filter((s, k) => k !== i)
        save()
    }
    function save() {
        if (ready) Sys.store("pad.json", JSON.stringify({ sounds: sounds, mine: mine, theirs: theirs, music: music, wanted: wanted }))
    }
    onMineChanged: later.restart()
    onTheirsChanged: later.restart()
    onMusicChanged: { save(); follow() }
    onOnAirChanged: follow()

    // музыка в микрофон: второй плеер повторяет основной
    function follow() {
        const want = onAir && music && player.playbackState === MediaPlayer.PlayingState
        if (!want) return echo.pause()
        if (String(echo.source) !== String(player.source)) echo.source = player.source
        echo.play()
        align()
    }
    function align() {
        if (echo.playbackState === MediaPlayer.PlayingState && Math.abs(echo.position - player.position) > 350) echo.position = player.position
    }

    Timer { id: later; interval: 400; onTriggered: root.save() }
    Timer { interval: 1500; repeat: true; running: root.onAir && root.music; onTriggered: root.align() }
    Connections {
        target: root.player
        function onPlaybackStateChanged() { root.follow() }
        function onSourceChanged() { root.follow() }
    }
    MediaPlayer {
        id: echo
        audioOutput: AudioOutput { device: root.live ? mic.output : mic.ears; volume: root.onAir ? root.theirs * root.theirs : 0 }
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.LoadedMedia) Qt.callLater(root.follow)
    }

    Instantiator {
        id: voices
        model: root.sounds
        QtObject {
            id: voice
            required property var modelData
            readonly property bool playing: here.playbackState === MediaPlayer.PlayingState
            readonly property real part: here.duration > 0 && playing ? here.position / here.duration : 0
            // собеседникам - громкая копия, пока её нет - сам файл
            readonly property string loud: { root.fresh; return PadFolder.loud(modelData.file) }
            readonly property int duration: here.duration
            readonly property bool broken: here.error !== MediaPlayer.NoError
            function start() {
                here.stop(); there.stop()
                here.play()
                if (root.onAir) there.play()
            }
            function stop() { here.stop(); there.stop() }
            property MediaPlayer here: MediaPlayer {
                source: root.app.url(voice.modelData.file)
                audioOutput: AudioOutput { device: mic.ears; volume: root.mine * root.mine }
            }
            property MediaPlayer there: MediaPlayer {
                source: root.app.url(voice.loud || voice.modelData.file)
                audioOutput: AudioOutput {
                    device: root.live ? mic.output : mic.ears
                    volume: root.onAir ? root.theirs * root.theirs : 0
                }
            }
        }
    }

    // что лежит в папке, то и в списке. Названия и порядок хранит pad.json
    Connections {
        target: PadFolder
        function onLouder() { root.fresh++ }
        function onListed(files) {
            const there = files.map(f => f.file)
            const next = root.sounds.filter(s => there.indexOf(s.file) >= 0), have = next.map(s => s.file)
            for (const f of files) if (have.indexOf(f.file) < 0) next.push({ file: f.file, name: f.name })
            if (JSON.stringify(next) !== JSON.stringify(root.sounds)) { root.sounds = next; root.save() }
        }
    }
    Component.onCompleted: {
        let s = {}
        try { s = JSON.parse(Sys.load("pad.json")) } catch (e) {}
        sounds = s.sounds || []
        if (s.mine !== undefined) mine = s.mine
        if (s.theirs !== undefined) theirs = s.theirs
        music = !!s.music
        wanted = s.wanted !== false
        ready = true
        PadFolder.sync()
    }
}
