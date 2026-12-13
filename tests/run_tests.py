#!/usr/bin/env python3
"""Run WidgetLock.qml against mock Plasma modules (needs PySide6)."""
import os, sys
from PySide6.QtCore import QObject, Slot, QUrl, QCoreApplication
from PySide6.QtGui import QGuiApplication
from PySide6.QtCore import Signal, Property
from PySide6.QtQml import QQmlEngine, QQmlComponent, ListProperty, qmlRegisterType


class FakeApplet(QObject):
    """Stand-in for Plasma::Applet: an int id, a QQmlListProperty of actions
    (same append/count/at/clear/replace/removeLast shape as libplasma), and
    the contextualActionsAboutToShow signal."""
    contextualActionsAboutToShow = Signal()
    contextualActionsChanged = Signal()
    idChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._id = 0
        self._actions = []

    def _get_id(self):
        return self._id

    def _set_id(self, v):
        self._id = v
        self.idChanged.emit()

    id = Property(int, _get_id, _set_id, notify=idChanged)

    def _append(self, a):
        self._actions.append(a)
        self.contextualActionsChanged.emit()

    def _count(self):
        return len(self._actions)

    def _at(self, i):
        return self._actions[i]

    def _clear(self):
        self._actions.clear()
        self.contextualActionsChanged.emit()

    def _replace(self, i, a):
        self._actions[i] = a
        self.contextualActionsChanged.emit()

    def _remove_last(self):
        self._actions.pop()
        self.contextualActionsChanged.emit()

    contextualActions = ListProperty(QObject, append=_append, count=_count, at=_at, clear=_clear,
                                     replace=_replace, removeLast=_remove_last,
                                     notify=contextualActionsChanged)

class Localized(QObject):
    @Slot(str, str, result=str)
    def i18nc(self, ctx, text):
        return text

def main():
    os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
    here = os.path.dirname(os.path.abspath(__file__))
    app = QGuiApplication(sys.argv)
    qmlRegisterType(FakeApplet, "Fake", 1, 0, "FakeApplet")
    engine = QQmlEngine()
    engine.addImportPath(os.path.join(here, "mock"))
    loc = Localized()
    engine.rootContext().setContextObject(loc)
    engine.quit.connect(app.quit)
    code = {"v": None}
    engine.exit.connect(lambda c: (code.__setitem__("v", c), app.exit(c)))
    comp = QQmlComponent(engine, QUrl.fromLocalFile(os.path.join(here, "WidgetLockTest.qml")))
    obj = comp.create()
    if obj is None:
        for e in comp.errors():
            print(e.toString())
        return 1
    if code["v"] is None:
        app.exec()
    return code["v"] if code["v"] is not None else 1

if __name__ == "__main__":
    sys.exit(main())
