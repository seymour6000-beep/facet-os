#!/usr/bin/env python3
"""3.8.1: pop-up notifications go away by themselves (3.10.1: after 15 seconds,
urgent ones too; still waits while you point at it)."""
import os
import re
import unittest

QML = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "system_files/usr/share/vertex/quickshell/facet/Notifications.qml")


class T(unittest.TestCase):
    def test_goes_by_itself(self):
        q = open(QML).read()
        timers = re.findall(r"interval: (\d+)", q)
        self.assertEqual(timers, ["15000"])
        self.assertIn("running: !hover.hovered", q)
        self.assertIn("gone.expire();", q)


if __name__ == "__main__":
    unittest.main(verbosity=1)
