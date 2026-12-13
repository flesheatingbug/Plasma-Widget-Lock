/*
    Plasma Widget Lock: on/off switch in System Settings > Window Management > KWin Scripts.
    SPDX-License-Identifier: GPL-2.0-or-later

    Widgets live in plasmashell, not KWin, so this script does no locking
    itself. When KWin loads it (enabled) or unloads it (disabled) it tells
    plasmashell over D-Bus to set the desktop's "lockActive" setting, which
    WidgetLock.qml follows live. The enabled state that KWin saves in kwinrc
    ([Plugins] widgetlockEnabled) is also read by plasmashell at startup, so
    the switch is respected after a reboot even if plasmashell starts after
    this script.
*/
import QtQuick
import org.kde.kwin

Item {
    id: root

    function setLockActive(active: bool): void {
        const js = "desktops().forEach(function (d) {"
            + " d.currentConfigGroup = ['General'];"
            + " d.writeConfig('lockActive', " + (active ? "true" : "false") + ");"
            + " });";
        shell.arguments = [js];
        shell.call();
    }

    DBusCall {
        id: shell
        service: "org.kde.plasmashell"
        path: "/PlasmaShell"
        dbusInterface: "org.kde.PlasmaShell"
        method: "evaluateScript"
    }

    Component.onCompleted: setLockActive(true)
    Component.onDestruction: setLockActive(false)
}
