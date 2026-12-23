import QtQuick
import QtQuick.Shapes

// Кнопка с контурной или залитой иконкой 24x24
Item {
    id: root
    property var app
    property string path
    property bool solid: false
    property bool on: false
    property real size: 24
    property color tint: on ? app.key : hover.hovered ? app.paper : app.soft
    property string hint
    signal clicked

    implicitWidth: size + 24
    implicitHeight: 48
    Behavior on tint { ColorAnimation { duration: 200 } }

    Shape {
        width: 24; height: 24
        anchors.centerIn: parent
        anchors.verticalCenterOffset: hover.hovered && !tap.pressed ? -1.5 : 0
        scale: root.size / 24
        preferredRendererType: Shape.CurveRenderer
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 260; easing.bezierCurve: root.app.ease } }
        ShapePath {
            strokeColor: root.solid ? "transparent" : root.tint
            fillColor: root.solid ? root.tint : "transparent"
            strokeWidth: root.solid ? -1 : 1.9
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.path }
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: -height + 2
        text: root.hint
        visible: opacity > 0
        opacity: hover.hovered && root.hint ? 1 : 0
        color: root.app.soft
        font.family: root.app.face; font.pixelSize: 15; font.weight: Font.Bold
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; onTapped: root.clicked() }
}
