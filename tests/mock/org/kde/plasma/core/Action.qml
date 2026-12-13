import QtQuick
// Stand-in for PlasmaCore.Action (a QAction in the real thing).
QtObject {
    property string text
    property IconGroup icon: IconGroup {}
    signal triggered()
    function trigger() { triggered() }
}
