#!/usr/bin/env python3
"""3.8.1: pop-up notifications go away after 7 seconds."""
import os
import re
import unittest

QML = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "system_files/usr/share/vertex/quickshell/facet/Notifications.qml")


class T(unittest.TestCase):
    def test_seven_seconds(self):
        q = open(QML).read()
        timers = re.findall(r"interval: (\d+)", q)
        self.assertIn("7000", timers)
        self.assertNotIn("6000", q)
        self.assertNotIn("10000", q)
        # still waits while you point at it, and urgent ones still stay
        self.assertIn("running: !card.urgent && !hover.hovered", q)
        self.assertIn("onTriggered: if (card.n) card.n.expire()", q)


if __name__ == "__main__":
    unittest.main(verbosity=1)
