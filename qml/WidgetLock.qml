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
    readonly property bool locked: appletKey !== "" && lockedIds.indexOf(appletKey) !== -1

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
    Component.onCompleted: ensureMenuEntry()

    Connections {
        target: widgetLock.appletObject
        function onContextualActionsAboutToShow(): void {
            widgetLock.ensureMenuEntry();
        }
    }

    PlasmaCore.Action {
        id: lockAction
        text: widgetLock.locked ? i18nc("@action:inmenu", "Unlock Position") : i18nc("@action:inmenu", "Lock Position")
        icon.name: widgetLock.locked ? "object-unlocked" : "object-locked"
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
