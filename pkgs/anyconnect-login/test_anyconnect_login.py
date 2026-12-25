import xml.etree.ElementTree as ET

import anyconnect_login
import pytest

CHALLENGE = """<config-auth type="auth-request">
  <opaque is-for="sg"><tunnel-group>campus</tunnel-group></opaque>
  <auth id="main">
    <sso-v2-login>https://vpn.example/login?ctx=1&amp;cap=v2</sso-v2-login>
    <sso-v2-token-cookie-name>acSamlv2Token</sso-v2-token-cookie-name>
  </auth>
</config-auth>"""
COMPLETE = "<config-auth type='complete'><session-token>12@34@AB</session-token></config-auth>"
DENIED = "<config-auth type='auth-request'><auth><error>Login denied</error></auth></config-auth>"


def gateway(monkeypatch, *replies):
    sent, replies = [], list(replies)

    def post(_gateway, kind, *children):
        sent.append((kind, [ET.tostring(child).decode() for child in children]))
        return ET.fromstring(replies.pop(0))

    monkeypatch.setattr(anyconnect_login, "post", post)
    return sent


def test_login_trades_the_sso_token_for_a_session(monkeypatch):
    sent = gateway(monkeypatch, CHALLENGE, COMPLETE)
    opened = []

    def browse(*arguments):
        opened.append(arguments)
        return ["sso"]

    assert anyconnect_login.login("vpn.example", browse) == "12@34@AB"
    assert opened == [("vpn.example", "https://vpn.example/login?ctx=1&cap=v2", "acSamlv2Token")]
    kind, (opaque, auth) = sent[1]
    assert kind == "auth-reply"
    assert "<tunnel-group>campus</tunnel-group>" in opaque
    assert auth == "<auth><sso-token>sso</sso-token></auth>"


def test_login_reports_the_gateways_error(monkeypatch):
    gateway(monkeypatch, CHALLENGE, DENIED)
    with pytest.raises(SystemExit, match="Login denied"):
        anyconnect_login.login("vpn.example", lambda *_: ["sso"])


def test_login_stops_when_the_window_is_closed(monkeypatch):
    gateway(monkeypatch, CHALLENGE)
    with pytest.raises(SystemExit, match="cancelled"):
        anyconnect_login.login("vpn.example", lambda *_: [])
