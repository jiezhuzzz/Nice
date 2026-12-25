#!/usr/bin/env python3
"""Sign in to a Cisco AnyConnect gateway through its SSO page and print the session cookie."""

import sys
import urllib.request
import xml.etree.ElementTree as ET


def element(tag, *children, text=None, **attributes):
    node = ET.Element(tag, attributes)
    node.text = text
    node.extend(children)
    return node


def post(gateway, kind, *children):
    # The gateway cannot parse a request that names no device.
    body = element(
        "config-auth",
        element("version", text="5.0", who="vpn"),
        element("device-id", text="linux-64"),
        *children,
    )
    body.attrib = {"client": "vpn", "type": kind, "aggregate-auth-version": "2"}
    request = urllib.request.Request(
        f"https://{gateway}/",
        data=ET.tostring(body, encoding="UTF-8", xml_declaration=True),
        headers={
            "Content-Type": "application/xml",
            "User-Agent": "AnyConnect",
            "X-Aggregate-Auth": "1",
            "X-Transcend-Version": "1",
        },
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return ET.fromstring(response.read())


def require(reply, path):
    value = reply.findtext(path)
    if not value:
        sys.exit(reply.findtext(".//error") or f"The gateway's reply has no {path}")
    return value


def browse_webkit(gateway, url, cookie_name):
    import AppKit
    import WebKit
    from Foundation import NSURL, NSDate, NSDefaultRunLoopMode, NSMakeRect, NSURLRequest

    app = AppKit.NSApplication.sharedApplication()
    app.setActivationPolicy_(AppKit.NSApplicationActivationPolicyRegular)

    # AppKit delivers the editing shortcuts only through a menu.
    edit = AppKit.NSMenu.alloc().initWithTitle_("Edit")
    for title, action, key in [
        ("Cut", "cut:", "x"),
        ("Copy", "copy:", "c"),
        ("Paste", "paste:", "v"),
        ("Select All", "selectAll:", "a"),
        ("Close", "performClose:", "w"),
    ]:
        edit.addItemWithTitle_action_keyEquivalent_(title, action, key)
    menu = AppKit.NSMenu.alloc().init()
    menu.addItemWithTitle_action_keyEquivalent_("Edit", None, "").setSubmenu_(edit)
    app.setMainMenu_(menu)

    frame = NSMakeRect(0, 0, 520, 760)
    window = AppKit.NSWindow.alloc().initWithContentRect_styleMask_backing_defer_(
        frame,
        AppKit.NSWindowStyleMaskTitled
        | AppKit.NSWindowStyleMaskClosable
        | AppKit.NSWindowStyleMaskResizable,
        AppKit.NSBackingStoreBuffered,
        False,
    )
    window.setReleasedWhenClosed_(False)
    window.setTitle_(gateway)
    view = WebKit.WKWebView.alloc().initWithFrame_configuration_(
        frame, WebKit.WKWebViewConfiguration.alloc().init()
    )
    window.setContentView_(view)
    window.center()
    view.loadRequest_(NSURLRequest.requestWithURL_(NSURL.URLWithString_(url)))
    app.finishLaunching()
    window.makeKeyAndOrderFront_(None)
    app.activateIgnoringOtherApps_(True)

    tokens = []

    def check(cookies):
        tokens.extend(
            cookie.value()
            for cookie in cookies
            if cookie.name() == cookie_name and cookie.value()
        )

    store = view.configuration().websiteDataStore().httpCookieStore()
    while window.isVisible() and not tokens:
        store.getAllCookies_(check)
        event = app.nextEventMatchingMask_untilDate_inMode_dequeue_(
            AppKit.NSEventMaskAny,
            NSDate.dateWithTimeIntervalSinceNow_(0.2),
            NSDefaultRunLoopMode,
            True,
        )
        if event:
            app.sendEvent_(event)
    window.close()
    return tokens


def browse_qt(gateway, url, cookie_name):
    from PyQt6.QtCore import QUrl
    from PyQt6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile
    from PyQt6.QtWebEngineWidgets import QWebEngineView
    from PyQt6.QtWidgets import QApplication

    app = QApplication(["anyconnect-login"])
    # A named profile persists, so the identity provider can remember this device.
    profile = QWebEngineProfile("anyconnect-login")
    tokens = []

    def on_cookie(cookie):
        # The gateway first clears the cookie by setting it empty.
        if cookie.name().data().decode() == cookie_name and cookie.value():
            tokens.append(cookie.value().data().decode())
            app.quit()

    profile.cookieStore().cookieAdded.connect(on_cookie)
    view = QWebEngineView()
    page = QWebEnginePage(profile, view)
    view.setPage(page)
    view.setWindowTitle(gateway)
    view.resize(520, 760)
    view.load(QUrl(url))
    view.show()
    view.raise_()
    view.activateWindow()
    app.exec()
    page.deleteLater()
    return tokens


def login(gateway, browse):
    challenge = post(
        gateway,
        "init",
        element("group-access", text=f"https://{gateway}/"),
        element("capabilities", element("auth-method", text="single-sign-on-v2")),
    )
    url = require(challenge, "auth/sso-v2-login")
    cookie_name = require(challenge, "auth/sso-v2-token-cookie-name")
    tokens = browse(gateway, url, cookie_name)
    if not tokens:
        sys.exit("Sign-in cancelled")
    reply = post(
        gateway,
        "auth-reply",
        challenge.find("opaque"),
        element("auth", element("sso-token", text=tokens[0])),
    )
    return require(reply, "session-token")


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: anyconnect-login GATEWAY")
    browse = browse_webkit if sys.platform == "darwin" else browse_qt
    print(login(sys.argv[1], browse))


if __name__ == "__main__":
    main()
