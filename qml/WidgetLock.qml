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

        // Pinned spots: forget removed widgets; on lock, pin where it is now.
        const pins = readPins();
        const nextPins = {};
        for (const id in pins) {
            if (id !== appletKey && existing.has(id) && next.indexOf(id) !== -1) {
                nextPins[id] = pins[id];
            }
        }
        if (lock && layoutItem && layoutItem.configKey) {
            nextPins[appletKey] = {};
            nextPins[appletKey][layoutItem.configKey] = [Math.round(container.x), Math.round(container.y)];
        }
        log((lock ? "locked and pinned at " : "unlocked at ") + where());
        writePins(nextPins);
        restoreAttempts = 0;

        Plasmoid.configuration.lockedWidgets = next;
    }

    // ---- Keeping a locked widget where it was pinned -----------------------
    //
    // Plasma re-runs its widget layout at login (and when panels or the
    // screen size settle), placing widgets one by one into free grid cells.
    // Another widget that grew a little, or a screen size that is briefly
    // wrong, can push a widget to a new spot, and Plasma then saves that spot.
    // So for each locked widget we remember its own position per screen
    // resolution ("lockedPositions", JSON: {widgetId: {layoutKey: [x, y]}})
    // and put it back once the layout has settled, nudging any unlocked
    // widget that took its place to the nearest free spot instead.

    readonly property var layoutItem: container ? container.layout : null

    // Delays (ms); properties so tests can shorten them.
    property int settleDelay: 1500     // wait for Plasma's layout passes to finish
    property int animationDelay: 400   // the desktop animates x/y moves
    property int adoptDelay: 10000     // new resolution: pin the spot once it's been stable this long
    property int retryDelay: 30000     // after giving up, try again this much later

    property int restoreAttempts: 0
    property bool restoring: false
    property var displaced: []
    property int displacedCount: 0
    property string loggedNoPinKey: ""

    // Diagnostics go to the plasmashell journal:
    //   journalctl --user -b -u plasma-plasmashell | grep WidgetLock
    function log(msg: string): void {
        const name = appletObject && appletObject.pluginName ? " (" + appletObject.pluginName + ")" : "";
        console.warn("WidgetLock: widget " + appletKey + name + ": " + msg);
    }

    function where(): string {
        return Math.round(container.x) + "," + Math.round(container.y) + " size " + Math.round(container.width) + "x" + Math.round(container.height)
            + ", layout " + (layoutItem ? (layoutItem.configKey + " " + Math.round(layoutItem.width) + "x" + Math.round(layoutItem.height)) : "none");
    }

    function readPins(): var {
        try {
            const v = JSON.parse(Plasmoid.configuration.lockedPositions || "{}");
            return (v && typeof v === "object") ? v : {};
        } catch (e) {
            return {};
        }
    }

    function writePins(pins: var): void {
        const text = JSON.stringify(pins);
        if (text !== (Plasmoid.configuration.lockedPositions || "{}")) {
            Plasmoid.configuration.lockedPositions = text;
        }
    }

    function pinnedSpot(): var {
        if (!layoutItem || !layoutItem.configKey) {
            return null;
        }
        const mine = readPins()[appletKey];
        const spot = mine ? mine[layoutItem.configKey] : null;
        return (spot && spot.length === 2) ? spot : null;
    }

    function isContainer(item: var): bool {
        return item && item !== container && item !== layoutItem.placeHolder
            && item.editModeCondition !== undefined && item.visible;
    }

    function overlaps(item: var, x: real, y: real): bool {
        return item.x < x + container.width && x < item.x + item.width
            && item.y < y + container.height && y < item.y + item.height;
    }

    function checkPosition(): void {
        if (!locked || restoring || !layoutItem || layoutItem.relayoutLock
                || layoutItem.width <= 0 || layoutItem.height <= 0 || container.dragActive) {
            return;
        }
        const spot = pinnedSpot();
        if (!spot) {
            if (loggedNoPinKey !== layoutItem.configKey) {
                loggedNoPinKey = layoutItem.configKey;
                log("no pinned spot for this resolution yet; pinning the current spot if it stays put for "
                    + Math.round(adoptDelay / 1000) + "s. Now at " + where());
            }
            adoptTimer.restart();
            return;
        }
        if (Math.abs(container.x - spot[0]) < 1 && Math.abs(container.y - spot[1]) < 1) {
            restoreAttempts = 0;
            return;
        }
        // Give up after a few tries (e.g. something we can't move is there),
        // until the next lock/unlock or resolution change.
        if (restoreAttempts >= 3) {
            if (restoreAttempts === 3) {
                restoreAttempts++;
                log("could not get back to pinned spot " + spot[0] + "," + spot[1] + " after 3 tries; trying again in "
                    + Math.round(retryDelay / 1000) + "s. Now at " + where());
                retryTimer.restart();
            }
            return;
        }
        // Spot no longer fits on this screen: leave it where Plasma put it.
        if (spot[0] < 0 || spot[1] < 0 || spot[0] + container.width > layoutItem.width
                || spot[1] + container.height > layoutItem.height) {
            log("pinned spot " + spot[0] + "," + spot[1] + " doesn't fit the layout right now; waiting. Now at " + where());
            return;
        }
        log("not on its pinned spot " + spot[0] + "," + spot[1] + "; putting it back (try " + (restoreAttempts + 1) + "). Now at " + where());

        restoreAttempts++;
        restoring = true;

        // Free our cells and those of unlocked widgets sitting on our spot.
        const kids = layoutItem.children;
        const moved = [];
        for (let i = 0; i < kids.length; ++i) {
            const item = kids[i];
            if (isContainer(item) && item.editModeCondition !== ContainmentLayoutManager.ItemContainer.Locked
                    && overlaps(item, spot[0], spot[1])) {
                layoutItem.releaseSpace(item);
                moved.push(item);
            }
        }
        displaced = moved;
        layoutItem.releaseSpace(container);

        container.x = spot[0];
        container.y = spot[1];
        finishRestoreTimer.restart();
    }

    function layoutChanged(): void {
        restoreAttempts = 0;
        settleTimer.restart();
    }

    function finishRestore(): void {
        // The x/y animation has finished: claim the spot, then let the
        // displaced widgets find the nearest free space.
        layoutItem.positionItem(container);
        for (let i = 0; i < displaced.length; ++i) {
            layoutItem.positionItem(displaced[i]);
        }
        displacedCount = displaced.length;
        displaced = [];
        layoutItem.save();
        doneRestoringTimer.restart();
    }

    Timer {
        id: settleTimer
        interval: widgetLock.settleDelay
        onTriggered: widgetLock.checkPosition()
    }
    Timer {
        id: finishRestoreTimer
        interval: widgetLock.animationDelay
        onTriggered: widgetLock.finishRestore()
    }
    Timer {
        id: doneRestoringTimer
        interval: widgetLock.animationDelay
        onTriggered: {
            const spot = widgetLock.pinnedSpot();
            if (spot && Math.abs(widgetLock.container.x - spot[0]) < 1 && Math.abs(widgetLock.container.y - spot[1]) < 1) {
                widgetLock.log("back on its pinned spot: " + widgetLock.where()
                    + (widgetLock.displacedCount ? "; moved " + widgetLock.displacedCount + " unlocked widget(s) out of the way" : ""));
            } else {
                widgetLock.log("couldn't take its pinned spot (a locked widget or the screen edge is in the way); now at " + widgetLock.where());
            }
            widgetLock.restoring = false;
            settleTimer.restart();
        }
    }
    Timer {
        id: retryTimer
        interval: widgetLock.retryDelay
        onTriggered: {
            widgetLock.restoreAttempts = 0;
            widgetLock.checkPosition();
        }
    }
    Timer {
        id: adoptTimer
        interval: widgetLock.adoptDelay
        onTriggered: {
            if (!widgetLock.locked || widgetLock.restoring || !widgetLock.layoutItem
                    || widgetLock.layoutItem.relayoutLock || widgetLock.pinnedSpot()) {
                return;
            }
            const pins = widgetLock.readPins();
            pins[widgetLock.appletKey] = pins[widgetLock.appletKey] || {};
            pins[widgetLock.appletKey][widgetLock.layoutItem.configKey] = [Math.round(widgetLock.container.x), Math.round(widgetLock.container.y)];
            widgetLock.writePins(pins);
            widgetLock.log("pinned current spot for this resolution: " + widgetLock.where());
        }
    }

    onLockedChanged: if (locked) settleTimer.restart()

    Connections {
        target: widgetLock.container
        enabled: widgetLock.locked && !widgetLock.restoring
        function onXChanged(): void { settleTimer.restart(); adoptTimer.stop(); }
        function onYChanged(): void { settleTimer.restart(); adoptTimer.stop(); }
    }
    Connections {
        target: widgetLock.layoutItem
        enabled: widgetLock.locked
        function onConfigKeyChanged(): void {
            widgetLock.restoreAttempts = 0;
            widgetLock.log("screen layout changed: " + widgetLock.where());
            settleTimer.restart();
        }
        // Screens sleeping/waking, panels moving between screens and similar
        // change the layout's size or lock it briefly: each is a fresh chance
        // to put the widget back, so reset the retry count too.
        function onRelayoutLockChanged(): void { widgetLock.layoutChanged(); }
        function onWidthChanged(): void { widgetLock.layoutChanged(); }
        function onHeightChanged(): void { widgetLock.layoutChanged(); }
    }
    Connections {
        target: Plasmoid.containment
        enabled: widgetLock.locked
        function onScreenChanged(): void {
            widgetLock.log("desktop moved to screen " + Plasmoid.containment.screen + ": " + widgetLock.where());
            widgetLock.layoutChanged();
        }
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
        // One line per widget at startup, so an empty log can be told apart
        // from "not installed".
        log("Widget Lock loaded; " + (locked ? "locked" : (active ? "not locked" : "locking switched off"))
            + (pinnedSpot() ? ", pinned at " + pinnedSpot()[0] + "," + pinnedSpot()[1] : "") + ". Now at " + where());
        ensureMenuEntry();
        kwinSwitch.refresh();
        settleTimer.restart();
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
