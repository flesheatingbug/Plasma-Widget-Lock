import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.private.containmentlayoutmanager as CLM
import Fake
import org.kde.plasma.plasma5support as P5Support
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

    Timer { running: true; interval: 0; onTriggered: root.runAll() }

    function runAll() {
        try {
            runTests();
        } catch (e) {
            console.log("FAIL exception:", e, e.stack);
            failures++;
        }
        console.log(failures === 0 ? "ALL PASSED" : failures + " FAILED");
        Qt.exit(failures === 0 ? 0 : 1);
    }

    function runTests() {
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

        // On/off switch (KWin Scripts > Widget Lock).
        check(P5Support.Registry.sources.length === 2, "each widget asks KWin's saved switch state at startup");
        check(P5Support.Registry.sources[0].connectedSources[0].indexOf("widgetlockEnabled") !== -1, "reads kwinrc widgetlockEnabled");
        P5Support.Registry.sources[0].finish("true\n", 0);
        check(Plasmoid.configuration.lockActive === true, "switch on: stays on");
        P5Support.Registry.sources[0].finish("", 0); // nothing pending: no-op
        P5Support.Registry.sources[1].finish("false\n", 0);
        check(Plasmoid.configuration.lockActive === false, "switch off in kwinrc: lock turned off");
        check(!lockB.locked, "switched off: B no longer locked");
        check(containerB.editModeCondition === CLM.ItemContainer.AfterPressAndHold, "switched off: B movable again");
        check(findLock(appletB.contextualActions).visible === false, "switched off: menu entry hidden");
        check(JSON.stringify(Plasmoid.configuration.lockedWidgets) === '["7"]', "switched off: saved locks kept");
        Plasmoid.configuration.lockActive = true; // what the KWin script pushes when re-enabled
        check(lockB.locked && containerB.editModeCondition === CLM.ItemContainer.Locked, "switched back on: B locked again");
        check(findLock(appletB.contextualActions).visible === true, "switched back on: menu entry back");
        appletB.contextualActionsAboutToShow();
        const pending = P5Support.Registry.sources.filter(d => d.connectedSources.length === 1);
        check(pending.length === 1, "right-click re-checks the switch");
        pending[0].finish("oops", 1);
        check(Plasmoid.configuration.lockActive === true, "failed read changes nothing");
    }
    OwnAction { id: ownAction2; text: "Rebuilt own action" }
}
