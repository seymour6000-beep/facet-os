"""Alloy 2.7: notifications come in as a deck of cards, and you can answer from one."""
import os
import sys
import unittest

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/")


def read(f):
    with open(QS + f, encoding="utf-8") as h:
        return h.read()


N, C, P = read("Notifications.qml"), read("NoteCard.qml"), read("NotifyPics.qml")


class Deck(unittest.TestCase):
    def test_it_never_takes_the_keyboard_by_itself(self):
        """Niri gives the keyboard to a window that may have it the moment it comes up: a message
        would catch what you were typing somewhere else"""
        k = [l for l in N.splitlines() if "WlrLayershell.keyboardFocus" in l]
        self.assertEqual(len(k), 1)
        self.assertIn("root.answering && (root.typing || root.held && over.hovered) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None", k[0])
        self.assertNotIn("Exclusive", N)

    def test_nothing_leaves_or_jumps_in_while_you_answer(self):
        self.assertIn("!root.held && !root.typing", N)
        self.assertIn("if (typing && list.length > 0) list.splice(1, 0, n); else list.unshift(n);", N)
        for f in ("if (!shown) typing = false;", "if (list.length === 0) typing = false;"):
            self.assertIn(f, N)

    def test_answers_are_on_and_the_box_only_where_an_app_takes_one(self):
        self.assertIn("inlineReplySupported: true", N)
        self.assertIn("n.hasInlineReply === true", C)
        self.assertIn('a.identifier !== "inline-reply"', C)

    def test_a_phones_message_says_who_which_app_and_which_phone(self):
        for h in ("x-kde-display-appname", "x-kde-origin-name"):
            self.assertIn('"%s"' % h, N)
            self.assertIn('"%s"' % h, P)

    def test_the_height_comes_from_the_front_card(self):
        """a card that goes in second is at the front for a moment while it's being made"""
        self.assertIn("if (c && c.place === 0) return c;", N)
        self.assertNotIn("function tell()", N)

    def test_an_icon_isnt_asked_for_at_a_photos_size(self):
        self.assertIn("sourceSize.width: picture ? 0 : 120", C)
        self.assertIn("sourceSize.height: picture ? 460 : 120", C)

    def test_all_text_is_plain(self):
        for part in C.split(" Text {")[1:]:
            self.assertIn("textFormat: Text.PlainText", part.split("}\n")[0])


if __name__ == "__main__":
    unittest.main()
