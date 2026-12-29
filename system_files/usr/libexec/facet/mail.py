#!/usr/bin/python3 -I
"""Facet Mail backend (1.5.0). Gmail first; Outlook later.

Every command prints one JSON object. Passwords are read from stdin, kept only in
the system keyring (secret-tool / Secret Service), and never printed or logged.

  mail.py accounts                          your mail accounts
  mail.py add-gmail EMAIL      (stdin: app password)   check it works, then save it
  mail.py remove EMAIL                      forget the account and its password
  mail.py folders EMAIL                     the account's folders
  mail.py list EMAIL FOLDER [N]             newest N messages (default 60)
  mail.py search EMAIL FOLDER TEXT          messages matching TEXT
  mail.py read EMAIL FOLDER UID             one message as text (marks it read)
  mail.py attachment EMAIL FOLDER UID N     save attachment N to ~/Downloads
  mail.py send EMAIL       (stdin: JSON {to, cc, subject, body, reply_to_uid, folder})
  mail.py check                             new unread mail since last check (for pop-ups)
  mail.py watch                             6.0: stay connected and pop up new mail as it comes (Alloy Core)
"""
import email
import email.errors
import email.header
import email.policy
import email.utils
import html
import imaplib
import json
import os
import re
import select
import smtplib
import ssl
import subprocess
import sys
import threading
import time
from email.message import EmailMessage

GMAIL = {"imap": ("imap.gmail.com", 993), "smtp": ("smtp.gmail.com", 465),
         "folders": [("INBOX", "Inbox"), ("[Gmail]/Starred", "Starred"), ("[Gmail]/Sent Mail", "Sent"),
                     ("[Gmail]/Drafts", "Drafts"), ("[Gmail]/All Mail", "All mail"),
                     ("[Gmail]/Spam", "Spam"), ("[Gmail]/Trash", "Trash")]}
EMAIL_RE = re.compile(r"^[A-Za-z0-9._%+'!#$&*/=?^`{|}~-]{1,64}@[A-Za-z0-9.-]{1,190}\.[A-Za-z]{2,24}$")
TIMEOUT = 25
imaplib._MAXLINE = max(imaplib._MAXLINE, 20000000)      # "All mail" can list a very long line of numbers


def cfg_dir():
    d = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "facet")
    os.makedirs(d, exist_ok=True)
    return d


def state_file():
    return os.path.join(cfg_dir(), "mail.json")


def load_state():
    try:
        with open(state_file(), encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def save_state(data):
    tmp = state_file() + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f)
    os.chmod(tmp, 0o600)
    os.replace(tmp, state_file())


def out(obj, code=0):
    print(json.dumps(obj))
    return code


def fail(msg):
    return out({"ok": False, "message": msg}, 1)


# ---------------------------------------------------------------- keyring
def secret_store(account, password):
    try:
        p = subprocess.run(["secret-tool", "store", "--label", "Alloy Mail " + account,
                            "service", "facet-mail", "account", account],
                           input=password, text=True, capture_output=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return False
    return p.returncode == 0


def secret_lookup(account):
    try:
        p = subprocess.run(["secret-tool", "lookup", "service", "facet-mail", "account", account],
                           capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    return p.stdout.rstrip("\n") if p.returncode == 0 and p.stdout else None


def secret_clear(account):
    try:
        subprocess.run(["secret-tool", "clear", "service", "facet-mail", "account", account],
                       capture_output=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        pass


# ---------------------------------------------------------------- IMAP
def imap_connect(account, password=None):
    password = password if password is not None else secret_lookup(account)
    if not password:
        raise PermissionError("Alloy Mail lost this account's password. Remove it and add it again.")
    host, port = GMAIL["imap"]
    m = imaplib.IMAP4_SSL(host, port, ssl_context=ssl.create_default_context(), timeout=TIMEOUT)
    try:
        m.login(account, password)
    except imaplib.IMAP4.error:
        raise PermissionError("Gmail didn't accept that app password.")
    return m


def quote_folder(folder):
    return '"' + folder.replace("\\", "\\\\").replace('"', '\\"') + '"'


def decode(value):
    if not value:
        return ""
    try:
        text = str(email.header.make_header(email.header.decode_header(value)))
    except (ValueError, LookupError, email.errors.MessageError):
        text = str(value)
    return re.sub(r"\s*[\r\n]+\s*", " ", text)


def who(value):
    # split name and address first: a decoded name can hold a comma ("Smith, John")
    name, addr = email.utils.parseaddr(str(value or ""))
    return {"name": decode(name) or addr, "address": addr}


def people(*values):
    """Address headers -> [{"name", "address"}]."""
    return [{"name": decode(n), "address": a} for n, a in email.utils.getaddresses([str(v) for v in values if v]) if "@" in a]


def when(msg):
    try:
        return email.utils.parsedate_to_datetime(str(msg.get("Date"))).isoformat()
    except (TypeError, ValueError, IndexError):
        return ""


def filename(part):
    try:
        return decode(part.get_filename())
    except (ValueError, LookupError, TypeError, AttributeError):
        return "attachment"


def disposition(part):
    return str(part.get("Content-Disposition") or "").lower()


def summary(uid, flags, header_bytes):
    msg = email.message_from_bytes(header_bytes, policy=email.policy.compat32)
    return {"uid": uid, "from": who(msg.get("From")), "to": decode(msg.get("To", ""))[:300],
            "subject": decode(msg.get("Subject", "")) or "(no subject)", "date": when(msg),
            "unread": b"\\Seen" not in flags, "starred": b"\\Flagged" in flags}


def fetch_summaries(m, uids):
    if not uids:
        return []
    rows = []
    typ, data = m.uid("FETCH", ",".join(uids), "(FLAGS BODY.PEEK[HEADER.FIELDS (FROM TO SUBJECT DATE)])")
    if typ != "OK":
        return []
    for part in data:
        if not isinstance(part, tuple):
            continue
        meta = part[0]
        u = re.search(rb"UID (\d+)", meta)
        fl = re.search(rb"FLAGS \(([^)]*)\)", meta)
        if u:
            rows.append(summary(u.group(1).decode(), fl.group(1) if fl else b"", part[1]))
    rows.sort(key=lambda r: int(r["uid"]), reverse=True)
    return rows


def cmd_list(account, folder, n=60, query=None):
    m = imap_connect(account)
    try:
        typ, _ = m.select(quote_folder(folder), readonly=True)
        if typ != "OK":
            return fail("That folder isn't available.")
        if query:
            q = query.replace("\\", " ").replace('"', " ")[:200]
            for how in ("X-GM-RAW", "TEXT"):
                if q.isascii():
                    typ, data = m.uid("SEARCH", None, how, '"' + q + '"')
                else:                                       # é and friends go as a UTF-8 literal
                    m.literal = q.encode("utf-8")
                    typ, data = m.uid("SEARCH", "CHARSET", "UTF-8", how)
                if typ == "OK":
                    break
        else:
            typ, data = m.uid("SEARCH", None, "ALL")
        uids = data[0].split() if typ == "OK" and data and data[0] else []
        uids = [u.decode() for u in uids[-n:]]
        return out({"ok": True, "folder": folder, "messages": fetch_summaries(m, uids)})
    finally:
        try:
            m.logout()
        except Exception:
            pass


class _Strip:
    """HTML to plain text. Nothing from the mail is ever loaded or run:
    no images, no scripts, no styles, links shown as text."""
    BLOCK = re.compile(r"</?(p|div|br|tr|li|h[1-6]|table|blockquote)\b[^<>]*>", re.I)

    @classmethod
    def text(cls, src):
        src = re.sub(r"(?s)<!--.*?(?:-->|\Z)", " ", src)
        head = re.search(r"(?i)<head\b", src)
        end = re.search(r"(?i)</head\s*>", src)
        if head and end and head.start() < end.start():
            src = src[:head.start()] + " " + src[end.end():]
        src = re.sub(r"(?is)<(script|style)\b.*?(?:</\1\s*>|\Z)", " ", src)
        src = re.sub(r'(?is)<a\b[^<>]*href="(https?://[^"<>]+)"[^<>]*>((?:(?!<a\b).)*?)</a>', r"\2 (\1)", src)
        src = cls.BLOCK.sub("\n", src)
        src = re.sub(r"(?s)<(?=[/!?A-Za-z])[^>]*(?:>|\Z)", "", src)
        src = html.unescape(src)
        src = re.sub(r"[ \t\r\f\v]+", " ", src)
        return re.sub(r"\n\s*\n\s*\n+", "\n\n", src).strip()


def part_text(part):
    raw = part.get_payload(decode=True) or b""
    try:
        return raw.decode(part.get_content_charset() or "utf-8", "replace")
    except (LookupError, ValueError):            # a charset Python doesn't know
        return raw.decode("utf-8", "replace")


def body_and_attachments(msg):
    plain, htm, atts = None, None, []
    for part in msg.walk():
        if part.is_multipart():
            continue
        ctype = part.get_content_type()
        fname = filename(part)
        if fname or disposition(part).startswith("attachment"):
            payload = part.get_payload(decode=True) or b""
            atts.append({"name": fname or "attachment", "size": len(payload), "type": ctype})
            continue
        if ctype == "text/plain" and plain is None:
            plain = part_text(part)
        elif ctype == "text/html" and htm is None:
            htm = part_text(part)
    # some senders put in an empty plain-text part next to the real HTML one
    text = plain if plain and plain.strip() else (_Strip.text(htm) if htm else "")
    return text, atts


def fetch_message(m, folder, uid, mark_read=True):
    typ, _ = m.select(quote_folder(folder), readonly=not mark_read)
    if typ != "OK":
        raise LookupError("That folder isn't available.")
    typ, data = m.uid("FETCH", uid, "(FLAGS BODY[])" if mark_read else "(FLAGS BODY.PEEK[])")
    raw = next((p[1] for p in data if isinstance(p, tuple)), None) if typ == "OK" else None
    if raw is None:
        raise LookupError("That message is gone.")
    return email.message_from_bytes(raw, policy=email.policy.compat32)


def cmd_read(account, folder, uid):
    if not uid.isdigit():
        return fail("Bad message number.")
    m = imap_connect(account)
    try:
        msg = fetch_message(m, folder, uid)
        text, atts = body_and_attachments(msg)
        return out({"ok": True, "uid": uid, "from": who(msg.get("From")), "to": decode(msg.get("To", "")),
                    "cc": decode(msg.get("Cc", "")), "subject": decode(msg.get("Subject", "")) or "(no subject)",
                    "reply_to": (people(msg.get("Reply-To")) or [who(msg.get("From"))])[0]["address"],
                    "others": [p["address"] for p in people(*(msg.get_all("To", []) + msg.get_all("Cc", [])))],
                    "date": when(msg), "message_id": str(msg.get("Message-ID", "")).strip(), "body": text[:200000],
                    "attachments": atts})
    finally:
        try:
            m.logout()
        except Exception:
            pass


def safe_name(name):
    name = os.path.basename(name.replace("\\", "/")).strip().lstrip(".") or "attachment"
    name = re.sub(r"[\x00-\x1f/]", "_", name)
    stem, ext = os.path.splitext(name)
    ext = ext.encode("utf-8", "replace")[:40].decode("utf-8", "ignore")
    return stem.encode("utf-8", "replace")[:180].decode("utf-8", "ignore") + ext       # room for " (2)"; 255 bytes is the limit


def cmd_attachment(account, folder, uid, idx):
    if not uid.isdigit() or not idx.isdigit():
        return fail("Bad request.")
    m = imap_connect(account)
    try:
        msg = fetch_message(m, folder, uid, mark_read=False)
        n = 0
        for part in msg.walk():
            if part.is_multipart():
                continue
            if not (filename(part) or disposition(part).startswith("attachment")):
                continue
            if n == int(idx):
                dl = os.path.expanduser("~/Downloads")
                os.makedirs(dl, exist_ok=True)
                base = safe_name(filename(part) or "attachment")
                path, k = os.path.join(dl, base), 1
                while os.path.exists(path):
                    stem, ext = os.path.splitext(base)
                    path = os.path.join(dl, f"{stem} ({k}){ext}")
                    k += 1
                with open(path, "wb") as f:
                    f.write(part.get_payload(decode=True) or b"")
                return out({"ok": True, "path": path})
            n += 1
        return fail("That attachment isn't there.")
    finally:
        try:
            m.logout()
        except Exception:
            pass


def cmd_send(account, payload):
    try:
        req = json.loads(payload)
    except ValueError:
        return fail("Bad message.")
    def split(text):         # on , and ; but not inside "Smith, John" <…>
        return [a.strip() for a in re.findall(r'(?:"[^"]*"|[^",;])+', str(text)) if a.strip()]
    to, cc = split(req.get("to", "")), split(req.get("cc", ""))
    bad = [a for a in to + cc if not EMAIL_RE.match(email.utils.parseaddr(a)[1] or "")]
    if not to or bad:
        return fail("Check the address: " + (", ".join(bad) if bad else "nobody to send to") + ".")
    msg = EmailMessage()
    msg["From"] = account
    msg["To"] = ", ".join(to)
    if cc:
        msg["Cc"] = ", ".join(cc)
    msg["Subject"] = str(req.get("subject", ""))[:500].replace("\r", " ").replace("\n", " ")
    msg["Date"] = email.utils.formatdate(localtime=True)
    msg["Message-ID"] = email.utils.make_msgid(domain=account.split("@")[1])
    ref = str(req.get("in_reply_to", ""))[:500].replace("\r", "").replace("\n", "")
    if ref:
        msg["In-Reply-To"] = ref
        msg["References"] = ref
    msg.set_content(str(req.get("body", ""))[:1000000])
    password = secret_lookup(account)
    if not password:
        return fail("Alloy Mail lost this account's password. Remove it and add it again.")
    host, port = GMAIL["smtp"]
    try:
        with smtplib.SMTP_SSL(host, port, context=ssl.create_default_context(), timeout=TIMEOUT) as s:
            s.login(account, password)
            s.send_message(msg)          # Gmail keeps a copy in Sent by itself
    except smtplib.SMTPAuthenticationError:
        return fail("Gmail didn't accept the app password.")
    except (smtplib.SMTPException, OSError):
        return fail("Couldn't send right now. Check your internet connection and try again.")
    return out({"ok": True, "message": "Sent"})


def cmd_add_gmail(account, password):
    account = account.strip().lower()
    if not EMAIL_RE.match(account):
        return fail("That doesn't look like an email address.")
    password = re.sub(r"\s+", "", password)          # Google shows it as 4 groups of 4
    if not re.fullmatch(r"[A-Za-z]{16}", password):
        return fail("A Google app password is 16 letters. Make one on the Google page, then paste it here.")
    try:
        m = imap_connect(account, password)
        m.logout()
    except PermissionError:
        return fail("Gmail didn't accept that. Check the address and make a new app password.")
    except (OSError, imaplib.IMAP4.error):
        return fail("Couldn't reach Gmail. Check your internet connection and try again.")
    if not secret_store(account, password):
        return fail("Couldn't save the password in your keyring.")
    st = load_state()
    accts = st.setdefault("accounts", [])
    if not any(a.get("email") == account for a in accts):
        accts.append({"email": account, "kind": "gmail"})
    save_state(st)
    return out({"ok": True, "message": account + " added"})


def cmd_check():
    """For the new-mail pop-up: unread messages in each Inbox that we haven't told you about."""
    st = load_state()
    seen = dict(st.get("notified") or {})
    new = []
    for a in st.get("accounts", []):
        acct = a.get("email", "")
        try:
            m = imap_connect(acct)
        except Exception:
            continue
        try:
            m.select("INBOX", readonly=True)
            typ, data = m.uid("SEARCH", None, "UNSEEN")
            uids = [u.decode() for u in (data[0].split() if typ == "OK" and data and data[0] else [])]
            last = int(seen.get(acct, 0))
            fresh = [u for u in uids if int(u) > last]
            if last == 0:
                fresh = []                   # first run: don't announce old mail
            for row in fetch_summaries(m, fresh[-5:]):
                new.append({"account": acct, "from": row["from"]["name"], "subject": row["subject"]})
            if uids:
                seen[acct] = max(last, max(int(u) for u in uids))
            elif last == 0:
                typ, data = m.uid("SEARCH", None, "ALL")
                ids = data[0].split() if typ == "OK" and data and data[0] else []
                seen[acct] = int(ids[-1]) if ids else 0
        except (OSError, imaplib.IMAP4.error):
            continue                         # the other accounts still get their pop-ups
        finally:
            try:
                m.logout()
            except Exception:
                pass
    st = load_state()        # again: an account may have been added or removed while Gmail was answering
    known = {a.get("email") for a in st.get("accounts", [])}
    st["notified"] = {k: v for k, v in seen.items() if k in known}
    save_state(st)
    return out({"ok": True, "new": new})


# ---------------------------------------------------------------- 6.0: new mail as it comes
IDLE_FOR = 9 * 60          # start over this often: mail servers and routers drop quiet connections
CHECK = "/usr/libexec/facet/mail-check"


def idle_once(m, seconds):
    """Wait on the server until it says something is new, or the time is up. True if new."""
    tag = m._new_tag()
    m.send(tag + b" IDLE\r\n")
    if not m.readline().startswith(b"+"):
        raise imaplib.IMAP4.abort("the server doesn't wait for mail")
    new, end = False, time.monotonic() + seconds
    while not new:
        left = end - time.monotonic()
        if left <= 0:
            break
        # part of a line may have been read ahead already
        if not (m.sock.pending() if hasattr(m.sock, "pending") else 0) and not select.select([m.sock], [], [], left)[0]:
            break
        line = m.readline()
        if not line or b"BYE" in line[:6]:
            raise imaplib.IMAP4.abort("the server closed the connection")
        new = b"EXISTS" in line
    m.send(b"DONE\r\n")
    while True:
        line = m.readline()
        if not line:
            raise imaplib.IMAP4.abort("the server closed the connection")
        if line.startswith(tag):
            return new
        new = new or b"EXISTS" in line


def watch_account(account, wake, stop):
    wait = 5
    while not stop.is_set():
        try:
            m = imap_connect(account)
            try:
                typ, _ = m.select("INBOX", readonly=True)
                if typ != "OK":
                    raise imaplib.IMAP4.abort("no inbox")
                if "IDLE" not in m.capabilities:
                    raise imaplib.IMAP4.abort("the server doesn't wait for mail")
                wake.set()                 # anything that came while we weren't connected
                wait = 5
                while not stop.is_set():
                    if idle_once(m, IDLE_FOR):
                        wake.set()
            finally:
                try:
                    m.shutdown()
                except (OSError, imaplib.IMAP4.error):
                    pass
        except SystemExit:                 # fail(): signed out, or the password changed
            wait = 300
        except (OSError, imaplib.IMAP4.error, ssl.SSLError):
            pass
        stop.wait(wait)
        wait = min(wait * 2, 300)


def cmd_watch():
    """Ends by itself (code 0) when there are no accounts; Core starts it again when you add one."""
    def names():
        return sorted(a["email"] for a in load_state().get("accounts", []) if EMAIL_RE.match(a.get("email", "")))
    have = names()
    if not have:
        return 0
    wake, stop = threading.Event(), threading.Event()
    # fail() prints its message; nobody reads it here
    sys.stdout = open(os.devnull, "w")
    for a in have:
        threading.Thread(target=watch_account, args=(a, wake, stop), daemon=True).start()
    last = 0.0
    while names() == have:
        # every 15 minutes anyway, in case a connection died without a word
        if wake.wait(30) or time.monotonic() - last > 900:
            wake.clear()
            last = time.monotonic()
            subprocess.run([os.environ.get("FACET_MAIL_CHECK", CHECK)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, timeout=300, check=False)
    return 3                               # accounts changed: start over with the new list


def main(argv):
    a = argv[1:]
    try:
        if a == ["accounts"]:
            return out({"ok": True, "accounts": load_state().get("accounts", [])})
        if len(a) == 2 and a[0] == "add-gmail":
            return cmd_add_gmail(a[1], sys.stdin.read(4096))
        if a == ["check"]:
            return cmd_check()
        if a == ["watch"]:
            return cmd_watch()
        if len(a) >= 2 and a[0] != "add-gmail":
            acct = a[1].strip().lower()
            if not any(x.get("email") == acct for x in load_state().get("accounts", [])):
                return fail("Unknown account.")
            if a[0] == "remove" and len(a) == 2:
                secret_clear(acct)
                st = load_state()
                st["accounts"] = [x for x in st.get("accounts", []) if x.get("email") != acct]
                st.get("notified", {}).pop(acct, None)
                save_state(st)
                return out({"ok": True, "message": acct + " removed"})
            if a[0] == "folders" and len(a) == 2:
                return out({"ok": True, "folders": [{"id": i, "name": n} for i, n in GMAIL["folders"]]})
            if a[0] == "list" and len(a) in (3, 4):
                n = int(a[3]) if len(a) == 4 and a[3].isdigit() else 60
                return cmd_list(acct, a[2], max(1, min(n, 200)))
            if a[0] == "search" and len(a) == 4:
                return cmd_list(acct, a[2], 100, a[3])
            if a[0] == "read" and len(a) == 4:
                return cmd_read(acct, a[2], a[3])
            if a[0] == "attachment" and len(a) == 5:
                return cmd_attachment(acct, a[2], a[3], a[4])
            if a[0] == "send" and len(a) == 2:
                return cmd_send(acct, sys.stdin.read(2000000))
    except PermissionError as e:
        return fail(str(e))
    except LookupError as e:
        return fail(str(e))
    except (OSError, imaplib.IMAP4.error, ssl.SSLError):
        return fail("Couldn't reach Gmail. Check your internet connection and try again.")
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
