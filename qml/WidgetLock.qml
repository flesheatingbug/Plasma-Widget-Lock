/*
    Plasma Widget Lock
    SPDX-License-Identifier: GPL-2.0-or-later

    Adds a "Lock Position" / "Unlock Position" entry to the right-click menu
    of every widget on the desktop. A locked widget can't be dragged or
    resized (not by press-and-hold, not in Edit Mode); other widgets are not
    affected. Everything else about the widget keeps working.

    This file is dropped into a user-local copy of the stock
    org.kde.desktopcontainment package and instantiated once per widget
    from main.qml, inside the BasicAppletContainer delegate:

        WidgetLock { container: appletContainer }
*/
import QtQuick

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.containmentlayoutmanager as ContainmentLayoutManager
import org.kde.plasma.plasma5support as P5Support

Item {
    id: widgetLock

    // The BasicAppletContainer that wraps one widget on the desktop.
    required property Item container

    // Plasma.Applet of the widget inside the container (null while loading).
    readonly property var appletObject: container && container.applet ? container.applet.plasmoid : null
    readonly property string appletKey: appletObject ? String(appletObject.id) : ""

    // Lock state lives in the desktop containment's own config
    // (key "lockedWidgets", a list of widget ids), so it survives restarts.
    readonly property var lockedIds: Plasmoid.configuration.lockedWidgets || []

    // Master switch: the "Widget Lock" entry in System Settings > KWin Scripts.
    // The KWin script sets "lockActive" live over D-Bus when it is enabled or
    // disabled; we also read KWin's saved state ourselves at startup and on
    // every right-click, so it is right even when plasmashell starts late.
    readonly property bool active: Plasmoid.configuration.lockActive !== false

    readonly property bool locked: active && appletKey !== "" && lockedIds.indexOf(appletKey) !== -1

    // Only used for the visual badge.
    parent: container
    anchors.fill: parent
    z: 1000

    function setLocked(lock: bool): void {
        if (appletKey === "") {
            return;
        }
        // Keep ids of widgets that still exist in this containment, so the
        // list doesn't collect ids of removed widgets.
        const existing = new Set();
        const applets = Plasmoid.applets || [];
        for (let i = 0; i < applets.length; ++i) {
            if (applets[i]) {
                existing.add(String(applets[i].id));
            }
        }
        const next = [];
        for (let i = 0; i < lockedIds.length; ++i) {
            const id = String(lockedIds[i]);
            if (id !== appletKey && existing.has(id) && next.indexOf(id) === -1) {
                next.push(id);
            }
        }
        if (lock) {
            next.push(appletKey);
        }
        Plasmoid.configuration.lockedWidgets = next;
    }

    // Put our action into the widget's own right-click actions. The widget
    // may rebuild its action list at any time, so check again right before
    // every menu is shown (the signal is emitted synchronously before the
    // menu is built).
    function ensureMenuEntry(): void {
        if (!appletObject) {
            return;
        }
        const actions = appletObject.contextualActions;
        for (let i = 0; i < actions.length; ++i) {
            if (actions[i] === lockAction) {
                return;
            }
        }
        actions.push(lockAction);
    }

    onAppletObjectChanged: ensureMenuEntry()
    Component.onCompleted: {
        ensureMenuEntry();
        kwinSwitch.refresh();
    }

    Connections {
        target: widgetLock.appletObject
        function onContextualActionsAboutToShow(): void {
            widgetLock.ensureMenuEntry();
            kwinSwitch.refresh();
        }
    }

    // Reads [Plugins] widgetlockEnabled from kwinrc (missing = enabled, the
    // script's default). If kreadconfig6 isn't there, nothing changes.
    P5Support.DataSource {
        id: kwinSwitch
        engine: "executable"
        readonly property string command: "kreadconfig6 --file kwinrc --group Plugins --key widgetlockEnabled --default true"

        function refresh(): void {
            if (connectedSources.indexOf(command) === -1) {
                connectSource(command);
            }
        }

        onNewData: (source, data) => {
            disconnectSource(source);
            if (data["exit code"] !== 0) {
                return;
            }
            const enabled = String(data["stdout"]).trim().toLowerCase() !== "false";
            if ((Plasmoid.configuration.lockActive !== false) !== enabled) {
                Plasmoid.configuration.lockActive = enabled;
            }
        }
    }

    PlasmaCore.Action {
        id: lockAction
        text: widgetLock.locked ? i18nc("@action:inmenu", "Unlock Position") : i18nc("@action:inmenu", "Lock Position")
        icon.name: widgetLock.locked ? "object-unlocked" : "object-locked"
        visible: widgetLock.active
        onTriggered: widgetLock.setLocked(!widgetLock.locked)
    }

    // While locked, the container refuses to enter its per-widget edit mode,
    // which is what drag-to-move and the resize handles hang off. When
    // unlocked, the stock binding (immutable ? Locked : AfterPressAndHold)
    // comes back untouched.
    Binding {
        target: widgetLock.container
        property: "editModeCondition"
        value: ContainmentLayoutManager.ItemContainer.Locked
        when: widgetLock.locked
        restoreMode: Binding.RestoreBindingOrValue
    }

    // Small lock badge on locked widgets while the desktop is in Edit Mode,
    // so it is clear why they don't pick up.
    Rectangle {
        visible: widgetLock.locked && Plasmoid.containment.corona.editMode
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Kirigami.Units.smallSpacing
        width: Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.smallSpacing * 2
        height: width
        radius: width / 2
        color: Kirigami.Theme.backgroundColor
        opacity: 0.9

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.small
            height: width
            source: "object-locked"
        }
    }
}
