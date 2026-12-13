import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.private.containmentlayoutmanager as CLM
import Fake
import "../qml"

// Exercises WidgetLock.qml against stand-ins for the Plasma types it uses.
Item {
    id: root
    property bool containmentImmutable: false
    property int failures: 0

    function check(cond, msg) {
        if (cond) { console.log("PASS", msg) } else { console.log("FAIL", msg); failures++ }
    }
    function findLock(actions) {
        for (let i = 0; i < actions.length; ++i) if (actions[i].text.indexOf("Position") !== -1) return actions[i];
        return null;
    }
    function countLock(actions) {
        let n = 0;
        for (let i = 0; i < actions.length; ++i) if (actions[i].text.indexOf("Position") !== -1) n++;
        return n;
    }

    component OwnAction: QtObject { property string text: "Widget's own action" }

    FakeApplet { id: appletA; contextualActions: [ OwnAction {} ] }
    FakeApplet { id: appletB }

    CLM.ItemContainer {
        id: containerA
        editModeCondition: root.containmentImmutable ? CLM.ItemContainer.Locked : CLM.ItemContainer.AfterPressAndHold
        applet: QtObject { property QtObject plasmoid: appletA }
        WidgetLock { id: lockA; container: containerA }
    }
    CLM.ItemContainer {
        id: containerB
        editModeCondition: root.containmentImmutable ? CLM.ItemContainer.Locked : CLM.ItemContainer.AfterPressAndHold
        applet: QtObject { property QtObject plasmoid: appletB }
        WidgetLock { id: lockB; container: containerB }
    }

    Component.onCompleted: {
        appletA.id = 5;
        appletB.id = 7;
        Plasmoid.applets = [appletA, appletB];
        Plasmoid.configuration.lockedWidgets = ["5", "42"]; // 42: a widget that no longer exists

        // Menu entry is added once, after the widget's own actions.
        check(appletA.contextualActions.length === 2, "lock entry appended to widget A's actions");
        check(appletA.contextualActions[0].text === "Widget's own action", "widget's own action kept first");
        check(countLock(appletB.contextualActions) === 1, "lock entry added to widget B");

        // Saved state is picked up.
        check(lockA.locked && !lockB.locked, "saved lock state read per widget");
        check(containerA.editModeCondition === CLM.ItemContainer.Locked, "locked widget A cannot enter edit mode");
        check(containerB.editModeCondition === CLM.ItemContainer.AfterPressAndHold, "widget B untouched");
        check(findLock(appletA.contextualActions).text === "Unlock Position", "menu says Unlock on a locked widget");
        check(findLock(appletB.contextualActions).text === "Lock Position", "menu says Lock on an unlocked widget");

        // Unlock A from the menu: stock binding comes back.
        findLock(appletA.contextualActions).trigger();
        check(!lockA.locked, "unlock from menu");
        check(containerA.editModeCondition === CLM.ItemContainer.AfterPressAndHold, "stock edit-mode rule restored after unlock");
        check(JSON.stringify(Plasmoid.configuration.lockedWidgets) === "[]", "stale id 42 pruned on change");
        root.containmentImmutable = true;
        check(containerA.editModeCondition === CLM.ItemContainer.Locked, "stock binding still live (containment lock works)");
        root.containmentImmutable = false;

        // Lock B: only B changes.
        findLock(appletB.contextualActions).trigger();
        check(lockB.locked && !lockA.locked, "locking B does not affect A");
        check(JSON.stringify(Plasmoid.configuration.lockedWidgets) === '["7"]', "config holds B only");
        check(containerB.editModeCondition === CLM.ItemContainer.Locked, "B locked in place");

        // Widget rebuilds its own action list: entry comes back before the next menu.
        appletA.contextualActions = [ ownAction2 ];
        check(countLock(appletA.contextualActions) === 0, "(widget dropped our entry)");
        appletA.contextualActionsAboutToShow();
        check(countLock(appletA.contextualActions) === 1, "entry re-added right before the menu opens");
        appletA.contextualActionsAboutToShow();
        check(countLock(appletA.contextualActions) === 1, "entry not duplicated");

        console.log(failures === 0 ? "ALL PASSED" : failures + " FAILED");
        Qt.exit(failures === 0 ? 0 : 1);
    }
    OwnAction { id: ownAction2; text: "Rebuilt own action" }
}
