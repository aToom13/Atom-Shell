"""Offscreen Qt wheel events. Run with QT_QPA_PLATFORM=offscreen python3 tests/settings_scroll.py."""
from PySide6.QtCore import Qt,QPointF,QPoint,QUrl
from PySide6.QtGui import QGuiApplication,QWheelEvent
from PySide6.QtQml import QQmlApplicationEngine
from pathlib import Path
app=QGuiApplication([])
eng=QQmlApplicationEngine()
eng.loadData(b'''import QtQuick
Window {
    visible:true; width:320;height:300
    property alias position: page.contentY
    Flickable {
        id:page
        anchors.fill: parent
        contentHeight: 1100
        topMargin: 10
        bottomMargin: 20
        boundsBehavior: Flickable.StopAtBounds
        SettingsScroll { view: page }
    }
}''',QUrl.fromLocalFile(str(Path(__file__).resolve().parents[1] / "modules/nexus/common/ScrollTest.qml")))
window=eng.rootObjects()[0]
app.processEvents()
def move(pixels,angle,phase=Qt.ScrollUpdate):
    e=QWheelEvent(QPointF(110,120),QPointF(110,120),QPoint(0,pixels),QPoint(0,angle),Qt.NoButton,Qt.NoModifier,phase,False)
    app.sendEvent(window,e)
    app.processEvents()
    return window.property("position")

window.setProperty("position",100)
assert move(-10,-20) == 130
assert move(0,-20) == 160
assert move(10,20) == 130
assert move(0,-120,Qt.NoScrollPhase) == 202
assert move(700,1400) == -10
assert move(-700,-1400) == 820
print("SETTINGS_SCROLL_PASS")
