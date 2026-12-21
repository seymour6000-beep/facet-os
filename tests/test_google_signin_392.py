#!/usr/bin/env python3
"""3.9.2: Google sign-in in Vertex Browser (accounts.google.com sees a Firefox
user agent; nothing else changes)."""
import os
import re
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CPP = open(os.path.join(ROOT, "build_files/vertex-browser/main.cpp"), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_only_google_sign_in(self):
        self.assertIn('return u.host().toLower() == QLatin1String("accounts.google.com");', CPP)

    def test_before_the_ad_blocker_switch(self):
        body = CPP.split("void interceptRequest(QWebEngineUrlRequestInfo &info) override")[1]
        self.assertLess(body.index("googleSignIn(info.requestUrl())"), body.index("if (!enabled) return;"))
        self.assertIn('setHttpHeader(QByteArrayLiteral("User-Agent"), signInAgent())', body)

    def test_agent_is_plain_firefox(self):
        ua = re.search(r'QByteArrayLiteral\("(Mozilla/5\.0[^"]+)"\)', CPP).group(1)
        self.assertRegex(ua, r"^Mozilla/5\.0 \(X11; Linux x86_64; rv:(\d+)\.0\) Gecko/20100101 Firefox/\1\.0$")
        self.assertNotIn("QtWebEngine", ua)
        self.assertNotIn("Chrome", ua)


class PageSide(unittest.TestCase):
    """3.9.3: what the sign-in page's own scripts see matches the header."""
    QML = open(os.path.join(ROOT, "system_files/usr/share/vertex/browser/Browser.qml"), encoding="utf-8").read()

    def test_same_firefox_both_ways(self):
        ua = re.search(r'QByteArrayLiteral\("(Mozilla/5\.0[^"]+)"\)', CPP).group(1)
        self.assertIn('readonly property string googleSignInAgent: "%s"' % ua, self.QML)

    def test_only_on_google_sign_in_and_early(self):
        self.assertIn("if(location.hostname!=='accounts.google.com')return;", self.QML)
        block = self.QML.split('name: "vertex-google-sign-in"')[1].split("}")[0]
        self.assertIn("WebEngineScript.DocumentCreation", block)
        self.assertIn("WebEngineScript.MainWorld", block)


if __name__ == "__main__":
    unittest.main(verbosity=1)
