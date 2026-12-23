#!/usr/bin/env python3
"""3.11.0: "Light beam" notifications (Greg's pick of five mock-ups)."""
import os
import unittest

QML = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                        "system_files/usr/share/vertex/quickshell/facet/Notifications.qml"), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_across_the_top_without_taking_it(self):
        win = QML.split("PanelWindow {")[1]
        for must in ("top: true", "left: true", "right: true", "exclusionMode: ExclusionMode.Ignore",
                     "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None"):
            self.assertIn(must, win)
        # only the strip and the tabs take clicks
        self.assertIn("mask: Region {\n            item: strip\n            Region { item: tabs }", win)

    def test_beam_strip_tabs(self):
        for must in ("id: beam", "id: comet", "id: strip", "id: tabs", "model: root.cards.slice(1, 4)",
                     "root.bringForward(tab.modelData)", "PathLine { x: strip.width - strip.slope; y: strip.height }"):
            self.assertIn(must, QML)

    def test_countdown_bar_and_pause(self):
        self.assertIn("root.leftOf(win.front)) / root.life", QML)
        self.assertIn("root.held = hovered || tabsHover.hovered", QML)
        self.assertIn("root.held = hovered || stripHover.hovered", QML)

    def test_still_quiet_in_games_and_dnd(self):
        self.assertIn("visible: root.cards.length > 0 && !root.quiet && Ui.splashDone", QML)

    def test_motion_respects_reduce_motion(self):
        self.assertIn("running: win.visible && !Theme.reduceMotion", QML)


if __name__ == "__main__":
    unittest.main(verbosity=1)
