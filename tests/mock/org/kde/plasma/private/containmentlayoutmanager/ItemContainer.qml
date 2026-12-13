import QtQuick
// Stand-in for ContainmentLayoutManager.ItemContainer / BasicAppletContainer.
Item {
    enum EditModeCondition { Locked = 0, Manual, AfterPress, AfterPressAndHold, AfterMouseOver }
    property int editModeCondition
    property var applet
    width: 200; height: 200
}
