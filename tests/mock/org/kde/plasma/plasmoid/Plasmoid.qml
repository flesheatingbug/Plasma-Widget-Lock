pragma Singleton
import QtQuick
// Stand-in for the desktop containment's Plasmoid attached object.
QtObject {
    property QtObject configuration: QtObject { property var lockedWidgets: []; property bool lockActive: true; property string lockedPositions: "{}" }
    property var applets: []
    property QtObject containment: QtObject {
        property QtObject corona: QtObject { property bool editMode: false }
    }
}
