#!/usr/bin/env python3
"""End-to-end check of the named access on the lab: python3 tests/named-access.py

Logs in to Keycloak like a browser (login form, PKCE), then uses that identity on the
Kubernetes API, on Argo CD and on Harbor. Never prints a password or a token.
"""
import base64, hashlib, html, http.cookiejar, json, os, re, secrets, socket, ssl
import subprocess, sys, tempfile, urllib.error
from urllib.parse import parse_qs, urlencode, urlparse
from urllib.request import HTTPCookieProcessor, HTTPRedirectHandler, HTTPSHandler, build_opener

DOMAIN, USER, CONTEXT = "k3s-stack.localhost", "devdeniro", "k3d-lab"
CA = os.path.join(os.path.dirname(__file__), "../clusters/lab/internal-ca.crt")
AUTH, ARGOCD, HARBOR = (f"https://{name}.{DOMAIN}" for name in ("auth", "argocd", "harbor"))
OIDC, CALLBACK = f"{AUTH}/realms/platform/protocol/openid-connect", "http://localhost:8000"

resolve = socket.getaddrinfo
socket.getaddrinfo = lambda host, *a, **k: resolve(
    "127.0.0.1" if str(host).endswith(".localhost") else host, *a, **k)


class Redirects(HTTPRedirectHandler):
    """Follows the redirections, except the final one to the workstation."""
    def redirect_request(self, req, fp, code, msg, headers, url):
        if url.startswith(CALLBACK):
            return None
        return super().redirect_request(req, fp, code, msg, headers, url)


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


tls = HTTPSHandler(context=ssl.create_default_context(cafile=CA))
browser = build_opener(tls, HTTPCookieProcessor(http.cookiejar.CookieJar()), Redirects)
browser.addheaders = [("Accept", "text/html,application/json")]
failures = 0


def check(name, ok, detail=""):
    global failures
    failures += not ok
    print(f"{'ok  ' if ok else 'FAIL'} {name} {detail}")


def status(url):
    try:
        return build_opener(tls, NoRedirect).open(url, timeout=10).status
    except urllib.error.HTTPError as error:
        return error.code


def kubectl(*args, config=None):
    command = ["kubectl"] + ([] if config else ["--context", CONTEXT]) + list(args)
    env = dict(os.environ, KUBECONFIG=config) if config else None
    return subprocess.run(command, capture_output=True, text=True, env=env).stdout.strip()


# Login form of Keycloak, client "kubernetes"
password = base64.b64decode(kubectl(
    "get", "secret", f"user-{USER}", "-n", "tofu", "-o", "jsonpath={.data.password}")).decode()
verifier = secrets.token_urlsafe(48)
challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=")
page = browser.open(f"{OIDC}/auth?" + urlencode({
    "client_id": "kubernetes", "response_type": "code", "scope": "openid", "state": "x",
    "redirect_uri": CALLBACK, "code_challenge": challenge.decode(),
    "code_challenge_method": "S256"})).read().decode()
form = html.unescape(re.search(r'action="([^"]+)"', page)[1])
location = ""
try:
    browser.open(form, urlencode({"username": USER, "password": password}).encode())
except urllib.error.HTTPError as error:
    location = error.headers.get("Location", "")
code = parse_qs(urlparse(location).query).get("code", [""])[0]
check("Keycloak login", bool(code))
if not code:
    sys.exit(1)
tokens = json.load(browser.open(f"{OIDC}/token", urlencode({
    "grant_type": "authorization_code", "client_id": "kubernetes", "code": code,
    "redirect_uri": CALLBACK, "code_verifier": verifier}).encode()))

# Same cluster, but with the identity of the user instead of the admin certificate
config = json.loads(kubectl("config", "view", "--minify", "--raw", "-o", "json"))
config["users"][0]["user"] = {"token": tokens["id_token"]}
with tempfile.NamedTemporaryFile("w", suffix=".json") as file:
    json.dump(config, file)
    file.flush()
    who = json.loads(kubectl("auth", "whoami", "-o", "json", config=file.name) or "{}")
    who = who.get("status", {}).get("userInfo", {})
    check("Kubernetes identity", who.get("username") == f"oidc:{USER}", who.get("groups"))
    check("Kubernetes rights", kubectl("auth", "can-i", "*", "*", config=file.name) == "yes")

# Argo CD reuses the Keycloak session
browser.open(f"{ARGOCD}/auth/login?" + urlencode({"return_url": f"{ARGOCD}/applications"}))
info = json.load(browser.open(f"{ARGOCD}/api/v1/session/userinfo"))
check("Argo CD identity", bool(info.get("loggedIn")), info.get("groups"))
apps = json.load(browser.open(f"{ARGOCD}/api/v1/applications")).get("items") or []
check("Argo CD rights", len(apps) > 0, f"{len(apps)} applications")

# Harbor too, with the rights of the group
browser.open(f"{HARBOR}/c/oidc/login")
user = json.load(browser.open(f"{HARBOR}/api/v2.0/users/current"))
check("Harbor identity", user.get("username") == USER)
check("Harbor rights", bool(user.get("sysadmin_flag") or user.get("admin_role_in_auth")))

check("master realm not published", status(f"{AUTH}/realms/master") == 404)
check("admin console not published", status(f"{AUTH}/admin/") == 404)
check("HTTP redirected", status(f"http://argocd.{DOMAIN}/") == 301)
sys.exit(1 if failures else 0)
