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

    CLM.AppletsLayout {
        id: theLayout

        CLM.ItemContainer {
            id: containerA
            x: 0; y: 0
            editModeCondition: root.containmentImmutable ? CLM.ItemContainer.Locked : CLM.ItemContainer.AfterPressAndHold
            applet: QtObject { property QtObject plasmoid: appletA }
            WidgetLock { id: lockA; container: containerA; settleDelay: 40; animationDelay: 20; adoptDelay: 150; retryDelay: 600 }
        }
        CLM.ItemContainer {
            id: containerB
            x: 300; y: 0
            editModeCondition: root.containmentImmutable ? CLM.ItemContainer.Locked : CLM.ItemContainer.AfterPressAndHold
            applet: QtObject { property QtObject plasmoid: appletB }
            WidgetLock { id: lockB; container: containerB; settleDelay: 40; animationDelay: 20; adoptDelay: 150; retryDelay: 600 }
        }
        // A widget without a lock (e.g. one that grew at login).
        CLM.ItemContainer {
            id: containerC
            x: 900; y: 0
            editModeCondition: CLM.ItemContainer.AfterPressAndHold
        }
    }

    function later(ms, fn) {
        const t = Qt.createQmlObject('import QtQuick; Timer { }', root);
        t.interval = ms;
        t.triggered.connect(() => {
            t.destroy();
            try { fn(); } catch (e) { console.log("FAIL exception:", e, e.stack); failures++; finish(); }
        });
        t.start();
    }

    function finish() {
        console.log(failures === 0 ? "ALL PASSED" : failures + " FAILED");
        Qt.exit(failures === 0 ? 0 : 1);
    }

    function pins() { return JSON.parse(Plasmoid.configuration.lockedPositions); }

    // Portrait screen (1080x1920) that briefly comes up landscape at login:
    // Plasma moves the widget to fit the wrong size and keeps it there.
    function runPortraitTest() {
        theLayout.configKey = "ItemGeometries-1080x1920";
        theLayout.width = 1080; theLayout.height = 1920;
        containerA.x = 48; containerA.y = 1824; containerA.width = 992; containerA.height = 64;
        findLock(appletA.contextualActions).trigger();
        check(lockA.locked && JSON.stringify(pins()["5"]) === '{"ItemGeometries-1080x1920":[48,1824]}', "clock pinned on the portrait screen");

        // Login: screen briefly landscape, Plasma squeezes the clock up.
        theLayout.configKey = "ItemGeometries-1920x1080";
        theLayout.width = 1920; theLayout.height = 1080;
        containerA.y = 1000;
        later(80, () => {
            // Screen is portrait again, but the clock stays where Plasma put it.
            theLayout.configKey = "ItemGeometries-1080x1920";
            theLayout.width = 1080; theLayout.height = 1920;
            later(500, () => {
                check(containerA.x === 48 && containerA.y === 1824, "clock back at 48,1824 after the screen settles (y=" + containerA.y + ")");
                check(pins()["5"]["ItemGeometries-1920x1080"] === undefined, "brief wrong resolution doesn't get a pin");
                runScreenSleepTest();
            });
        });
    }

    // Screens time out and wake while plasmashell keeps running: the screen
    // keeps its resolution key but the desktop area shrinks for a while.
    function runScreenSleepTest() {
        theLayout.height = 1000;
        containerA.y = 900;
        later(300, () => {
            check(containerA.y === 900, "screen asleep: spot doesn't fit, so wait instead of fighting Plasma");
            theLayout.height = 1920;
            later(400, () => {
                check(containerA.x === 48 && containerA.y === 1824, "screens awake: clock back at 48,1824 (y=" + containerA.y + ")");
                runGiveUpRetryTest();
            });
        });
    }

    // Another locked widget sits on the spot: give up after 3 tries, then
    // try again later and succeed once the spot is free.
    function runGiveUpRetryTest() {
        containerB.x = 48; containerB.y = 1824; containerB.width = 200; containerB.height = 64;
        findLock(appletB.contextualActions).trigger();
        check(lockB.locked, "B locked on A's spot");
        containerA.y = 1500;
        later(500, () => {
            check(!(containerA.x === 48 && containerA.y === 1824), "spot taken by a locked widget: A not forced onto it");
            check(lockA.restoreAttempts > 3, "gave up after 3 tries");
            findLock(appletB.contextualActions).trigger();
            containerB.x = 1000; containerB.y = 0;
            later(900, () => {
                check(containerA.x === 48 && containerA.y === 1824, "retry later puts A back once the spot is free (" + containerA.x + "," + containerA.y + ")");
                finish();
            });
        });
    }

    // Locked widget B gets pushed away at "login"; it must come back.
    function runPositionTests() {
        check(lockB.locked, "B locked before position tests");
        check(JSON.stringify(pins()["7"]) === '{"ItemGeometries-1920x1080":[300,0]}', "locking pins B's spot for this resolution");

        // Plasma's relayout: C grows into B's spot, B is pushed to the right.
        containerC.x = 300;
        containerB.x = 700;
        const savesBefore = theLayout.saveCount;
        later(400, () => {
            check(containerB.x === 300 && containerB.y === 0, "B put back on its pinned spot");
            check(containerC.x >= 500, "unlocked C moved out of B's spot (x=" + containerC.x + ")");
            check(theLayout.saveCount > savesBefore, "layout saved after restoring");
            check(lockB.restoring === false, "restore finished");

            // Unlocked A is never pulled back.
            containerA.x = 50;
            later(200, () => {
                check(containerA.x === 50, "unlocked A stays where it was moved");

                // While relayout is locked (screen still settling), wait.
                theLayout.relayoutLock = true;
                containerB.x = 650;
                later(200, () => {
                    check(containerB.x === 650, "no restore while Plasma's relayout lock is on");
                    theLayout.relayoutLock = false;
                    later(400, () => {
                        check(containerB.x === 300, "restored once the relayout lock is released");

                        // New resolution with no pin yet: adopt the spot once stable.
                        theLayout.configKey = "ItemGeometries-2560x1440";
                        containerB.x = 800;
                        later(600, () => {
                            check(JSON.stringify(pins()["7"]["ItemGeometries-2560x1440"]) === "[800,0]", "new resolution: stable spot gets pinned");
                            check(JSON.stringify(pins()["7"]["ItemGeometries-1920x1080"]) === "[300,0]", "old resolution's pin kept");

                            // Unlock drops B's pins.
                            findLock(appletB.contextualActions).trigger();
                            check(pins()["7"] === undefined, "unlock forgets B's pinned spots");
                            containerB.x = 1000;
                            later(200, () => {
                                check(containerB.x === 1000, "unlocked B is free to move");
                                runPortraitTest();
                            });
                        });
                    });
                });
            });
        });
    }

    Timer { running: true; interval: 0; onTriggered: root.runAll() }

    function runAll() {
        try {
            runTests();
        } catch (e) {
            console.log("FAIL exception:", e, e.stack);
            failures++;
            finish();
            return;
        }
        runPositionTests();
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
