import QtQuick

// Большая обложка с мягкой сменой: новая проявляется поверх старой, когда уже загружена
Item {
    id: root
    property var app
    property url source
    property string letter
    property bool flip: false

    onSourceChanged: { flip = !flip; (flip ? b : a).source = source }

    Rectangle {
        anchors.fill: parent
        color: Qt.darker(root.app.fill, 3.2)
        Text {
            anchors.centerIn: parent
            text: root.letter
            color: root.app.key
            font.family: root.app.face; font.weight: Font.ExtraBold
            font.pixelSize: Math.max(1, root.height * 0.5)
        }
    }
    component Face: Image {
        property bool front
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize: Qt.size(1000, 1000)
        smooth: true; mipmap: true
        z: front ? 1 : 0
        opacity: front ? (status === Image.Ready ? 1 : 0) : (source == "" ? 0 : 1)
        Behavior on opacity { enabled: front; NumberAnimation { duration: 700; easing.bezierCurve: root.app.ease } }
    }
    Face { id: a; front: !root.flip }
    Face { id: b; front: root.flip }
}
