#!/usr/bin/env python3
"""5.4.0: "Rise" notifications and the "Glass" taskbar (Greg's picks of four mock-ups each)."""
import os
import unittest

QS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                  "system_files/usr/share/vertex/quickshell/facet")


def read(f):
    return open(os.path.join(QS, f), encoding="utf-8").read()


QML = read("Notifications.qml")
CARD = read("NoteCard.qml")


class Rise(unittest.TestCase):
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_from_the_bottom_without_taking_the_screen(self):
        win = QML.split("PanelWindow {")[1]
        for must in ("bottom: true", "exclusionMode: ExclusionMode.Ignore",
                     "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None", "mask: Region { item: card }", "LiftCard {"):
            self.assertIn(must, win)
        self.assertNotIn("            top: true", win)

    def test_front_one_and_the_ones_waiting(self):
        for must in ("ScriptModel { values: root.cards }", "onPicked: root.bringForward(modelData)", "onShut: root.leave(modelData)"):
            self.assertIn(must, QML)

    def test_countdown_and_pause(self):
        self.assertIn("root.leftOf(modelData)) / root.life", QML)
        self.assertIn("root.held = true; left.restart();", QML)
        # hidden while the pointer was on it: it must not stay paused for ever
        self.assertIn("if (!shown) held = false;", QML)

    def test_quiet_in_games_and_behind_panels(self):
        self.assertIn("readonly property bool shown: cards.length > 0 && !quiet && !waiting", QML)
        self.assertIn("visible: root.shown", QML)
        self.assertIn("readonly property bool waiting: Ui.liftOpen", QML)
        self.assertNotIn("notifyOpen", read("Ui.qml").split("bool liftOpen:")[1].split("property bool")[0])
        self.assertIn("onQuietChanged", QML)         # the ones showing don't come back, old, afterwards

    def test_button_never_closes_the_next_one(self):
        self.assertIn("if (n && cards.indexOf(n) >= 0) n.dismiss();", QML)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_sits_on_the_line(self):
        self.assertIn("(root.full ? 0 : Theme.barHeight + Theme.gap) + gap", QML)

    def test_all_text_is_plain(self):
        for part in QML.split("PanelWindow {")[1].split(" Text {")[1:]:
            self.assertIn("textFormat: Text.PlainText", part.split("}\n")[0])

    def test_hidden_taskbar_comes_back_for_it(self):
        self.assertIn("Ui.notifyOpen = shown", QML)
        self.assertIn("Ui.notifyOpen", read("Taskbar.qml"))
        self.assertIn("property bool notifyOpen", read("Ui.qml"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_fullscreen_video_gets_a_separate_card(self):
        self.assertIn("liftable: !root.full", QML)

    def test_motion_respects_reduce_motion(self):
        self.assertIn("!Theme.reduceMotion && !going) arrive.restart()", CARD)


class Glass(unittest.TestCase):
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_halo_taskbar_is_glass(self):
        self.assertIn("BarGlass { anchors.fill: parent; beamX: haloBar.px; beam: haloBar.rise }", read("Taskbar.qml"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_solid_and_cheap(self):
        g = read("BarGlass.qml")
        self.assertIn("color: glass.base }", g)
        for no in ("Timer", "running: true", "ShaderEffect", "MultiEffect", "layer.enabled"):
            self.assertNotIn(no, g)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_panels_and_peak_join_on(self):
        self.assertIn("Theme.glassTop(", read("LiftCard.qml"))
        self.assertIn("fillColor: Theme.glassTop(", read("Taskbar.qml"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
