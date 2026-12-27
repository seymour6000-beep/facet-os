#!/usr/bin/env python3
"""3.8.1: pop-up notifications go away by themselves (3.10.1: after 5 seconds (Alloy 1.0.1; it was 15),
urgent ones too; 3.11.0: paused while the pointer is on the beam's strip or tabs)."""
import os
import unittest

QML = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "system_files/usr/share/vertex/quickshell/facet/Notifications.qml")


class T(unittest.TestCase):
    def test_goes_by_itself(self):
        q = open(QML).read()
        self.assertIn("readonly property int life: 5000", q)
        self.assertIn("!root.held", q)
        self.assertIn("list[j].expire();", q)


if __name__ == "__main__":
    unittest.main(verbosity=1)
