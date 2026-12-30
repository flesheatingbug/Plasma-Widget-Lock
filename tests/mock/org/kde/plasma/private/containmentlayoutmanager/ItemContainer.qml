import QtQuick
// Stand-in for ContainmentLayoutManager.ItemContainer / BasicAppletContainer.
Item {
    enum EditModeCondition { Locked = 0, Manual, AfterPress, AfterPressAndHold, AfterMouseOver }
    property int editModeCondition
    property var applet
    property var layout: parent && parent.configKey !== undefined ? parent : null
    property bool dragActive: false
    width: 200; height: 200
}
