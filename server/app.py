#!/usr/bin/env python3
"""Shortcut Signer server: firma file .shortcut su Linux (Render free) con shortcut-sign.

shortcut-sign (https://github.com/0xilis/shortcut-sign, MIT) firma uno Shortcut con la tua chiave
ECDSA-P256 dell'Apple ID e i relativi "auth data" (catena di certificati): non servono Mac né iCloud
al momento della firma. Chiave e auth data si estraggono una volta (vedi server/README.md).

Solo libreria standard di Python.

Variabili d'ambiente:
  SIGN_API_TOKEN       obbligatoria: token che l'app invia come "Authorization: Bearer <token>"
  SIGNING_KEY_B64      chiave privata raw X9.63 ECDSA-P256 (97 byte), in base64
  SIGNING_AUTH_B64     auth data (plist) in base64; in alternativa:
  SIGNING_TEMPLATE_B64 uno Shortcut già firmato da te, in base64: gli auth data vengono estratti da lì
  SHORTCUT_SIGN_BIN    percorso dell'eseguibile (predefinito: shortcut-sign nel PATH)
  PORT                 porta HTTP (Render la imposta da sé)

API:
  GET  /health            stato (nessuna autenticazione)
  POST /sign?name=Nome    corpo: il file .shortcut (non firmato, XML o binario; uno già firmato viene
                          estratto e firmato di nuovo). Risposta: lo Shortcut firmato.
  POST /verify            corpo: uno Shortcut firmato. Risposta JSON con l'esito della verifica.
"""

import base64
import hmac
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, quote, urlparse

VERSION = "1.0.0"
MAX_BODY = 25 * 1024 * 1024
TOOL_TIMEOUT = 60
MAX_PARALLEL = 4

BIN = os.environ.get("SHORTCUT_SIGN_BIN") or shutil.which("shortcut-sign") or "shortcut-sign"
API_TOKEN = os.environ.get("SIGN_API_TOKEN", "")

_slots = threading.BoundedSemaphore(MAX_PARALLEL)


class SignError(Exception):
    def __init__(self, status, message, detail=""):
        super().__init__(message)
        self.status = status
        self.message = message
        self.detail = detail


def run_tool(args, cwd):
    """Esegue shortcut-sign (mai tramite shell). Restituisce l'output combinato."""
    try:
        p = subprocess.run([BIN] + args, cwd=cwd, capture_output=True, timeout=TOOL_TIMEOUT)
    except FileNotFoundError:
        raise SignError(500, "shortcut-sign non è installato sul server")
    except subprocess.TimeoutExpired:
        raise SignError(504, "shortcut-sign non ha risposto in tempo")
    out = (p.stdout + p.stderr).decode("utf-8", "replace").strip()
    return p.returncode, out


def tool_version():
    try:
        _, out = run_tool(["version"], tempfile.gettempdir())
        return out.splitlines()[0] if out else "?"
    except SignError:
        return None


def is_signed(data):
    return data[:4] == b"AEA1"


def is_unsigned_plist(data):
    return data[:6] == b"bplist" or data.lstrip()[:5] == b"<?xml"


class Identity:
    """Chiave e auth data, caricati una volta all'avvio e scritti in una cartella privata."""

    def __init__(self):
        self.dir = tempfile.mkdtemp(prefix="signer-identity-")
        os.chmod(self.dir, 0o700)
        self.key_path = os.path.join(self.dir, "key.dat")
        self.auth_path = os.path.join(self.dir, "auth.plist")
        self.error = None
        try:
            self._load()
        except SignError as e:
            self.error = e.message

    @staticmethod
    def _load_secret(base):
        """Legge un segreto da <BASE>_B64 (base64 in env) o da <BASE>_FILE (percorso di un file raw,
        es. i "Secret Files" di Render — utile per valori oltre il limite degli argomenti/env)."""
        path = os.environ.get(base + "_FILE", "").strip()
        if path:
            try:
                with open(path, "rb") as f:
                    return f.read()
            except OSError as e:
                raise SignError(500, f"{base}_FILE non leggibile: {e}")
        v = os.environ.get(base + "_B64", "").strip()
        if not v:
            return None
        try:
            return base64.b64decode(re.sub(r"\s+", "", v), validate=True)
        except Exception:
            raise SignError(500, f"{base}_B64 non è base64 valido")

    def _write(self, path, data):
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(data)

    def _load(self):
        key = self._load_secret("SIGNING_KEY")
        if key is None:
            raise SignError(503, "chiave di firma non configurata (SIGNING_KEY_B64 o SIGNING_KEY_FILE)")
        if len(key) != 97 or key[0] != 0x04:
            raise SignError(500, f"la chiave deve essere raw X9.63 ECDSA-P256 di 97 byte (ricevuti {len(key)})")
        self._write(self.key_path, key)

        auth = self._load_secret("SIGNING_AUTH")
        if auth is None:
            template = self._load_secret("SIGNING_TEMPLATE")
            if template is None:
                raise SignError(503, "auth data non configurati (SIGNING_AUTH_B64/_FILE o SIGNING_TEMPLATE_B64/_FILE)")
            if not is_signed(template):
                raise SignError(500, "lo Shortcut modello (SIGNING_TEMPLATE) non è firmato")
            tpl = os.path.join(self.dir, "template.shortcut")
            self._write(tpl, template)
            _, out = run_tool(["auth", "-i", tpl, "-o", self.auth_path], self.dir)
            if not os.path.exists(self.auth_path) or os.path.getsize(self.auth_path) == 0:
                raise SignError(500, "impossibile estrarre gli auth data dallo Shortcut modello", out)
            os.chmod(self.auth_path, 0o600)
        else:
            self._write(self.auth_path, auth)

    @property
    def ready(self):
        return self.error is None


IDENTITY = None


def sign_bytes(data):
    """Firma lo Shortcut e restituisce (byte firmati, verificato, log)."""
    if IDENTITY is None or not IDENTITY.ready:
        raise SignError(503, (IDENTITY.error if IDENTITY else None) or "firma non configurata")
    if not data:
        raise SignError(400, "corpo vuoto: invia il file .shortcut")

    with tempfile.TemporaryDirectory(prefix="sign-") as work:
        src = os.path.join(work, "input.shortcut")
        log = []
        if is_signed(data):
            # già firmato (es. da iCloud): si estrae la plist e la si firma con la tua identità
            signed_in = os.path.join(work, "already-signed.shortcut")
            with open(signed_in, "wb") as f:
                f.write(data)
            _, out = run_tool(["extract", "-i", signed_in, "-o", src], work)
            log.append(out)
            if not os.path.exists(src):
                raise SignError(422, "impossibile estrarre lo Shortcut dal file già firmato", out)
        elif is_unsigned_plist(data):
            # normalizza in plist binaria (formato di uno Shortcut esportato)
            try:
                obj = plistlib.loads(data)
            except Exception as e:
                raise SignError(422, f"il file non è una plist valida: {e}")
            if not isinstance(obj, dict) or "WFWorkflowActions" not in obj:
                raise SignError(422, "la plist non sembra uno Shortcut (manca WFWorkflowActions)")
            with open(src, "wb") as f:
                plistlib.dump(obj, f, fmt=plistlib.FMT_BINARY)
        else:
            raise SignError(422, "formato non riconosciuto: serve un file .shortcut (plist o firmato)")

        out_path = os.path.join(work, "signed.shortcut")
        _, out = run_tool(["sign", "-i", src, "-o", out_path, "-k", IDENTITY.key_path, "-a", IDENTITY.auth_path], work)
        log.append(out)
        # shortcut-sign spesso esce con 0 anche in caso di errore: conta solo il file prodotto
        if not os.path.exists(out_path) or os.path.getsize(out_path) == 0:
            raise SignError(500, "firma non riuscita", "\n".join(l for l in log if l))
        with open(out_path, "rb") as f:
            signed = f.read()
        if not is_signed(signed):
            raise SignError(500, "shortcut-sign ha prodotto un file non firmato", "\n".join(l for l in log if l))

        _, vout = run_tool(["verify", "-i", out_path], work)
        verified = "Verification successful" in vout
        log.append(vout)
        return signed, verified, "\n".join(l for l in log if l)


def verify_bytes(data):
    if not is_signed(data):
        raise SignError(422, "il file non è uno Shortcut firmato (manca l'intestazione AEA1)")
    with tempfile.TemporaryDirectory(prefix="verify-") as work:
        p = os.path.join(work, "in.shortcut")
        with open(p, "wb") as f:
            f.write(data)
        _, out = run_tool(["verify", "-i", p], work)
        _, info = run_tool(["info", "-i", p], work)
        return {"verified": "Verification successful" in out, "output": out, "info": info}


def safe_name(name):
    name = re.sub(r"[^\w\- .]", "-", name or "", flags=re.UNICODE).strip(" .-")
    for suffix in ("-firmato", "-signed"):
        if name.lower().endswith(suffix):
            name = name[: -len(suffix)]
    return (name or "Shortcut")[:80]


class Handler(BaseHTTPRequestHandler):
    server_version = "ShortcutSigner/" + VERSION
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):  # niente contenuti né token nei log
        sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))

    def _send(self, status, body, ctype="application/json; charset=utf-8", headers=None):
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        if status >= 400:
            # il corpo della richiesta può non essere stato letto: si chiude la connessione
            self.send_header("Connection", "close")
            self.close_connection = True
        self.end_headers()
        self.wfile.write(body)

    def _error(self, e):
        body = {"error": e.message}
        if e.detail:
            body["detail"] = e.detail[-2000:]
        self._send(e.status, body)

    def _authorized(self):
        if not API_TOKEN:
            raise SignError(503, "SIGN_API_TOKEN non configurato sul server")
        h = self.headers.get("Authorization", "")
        token = h[7:].strip() if h.lower().startswith("bearer ") else ""
        if not token or not hmac.compare_digest(token.encode(), API_TOKEN.encode()):
            raise SignError(401, "token mancante o errato")

    def _body(self):
        if "chunked" in self.headers.get("Transfer-Encoding", "").lower():
            raise SignError(411, "invia il file con Content-Length (niente chunked)")
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            raise SignError(400, "Content-Length non valido")
        if n <= 0:
            raise SignError(400, "corpo vuoto: invia il file .shortcut")
        if n > MAX_BODY:
            raise SignError(413, "file troppo grande (max 25 MB)")
        return self.rfile.read(n)

    def do_GET(self):
        path = urlparse(self.path).path
        if path in ("/", "/health"):
            self._send(200, {
                "ok": True,
                "service": "shortcut-signer",
                "version": VERSION,
                "signing_ready": bool(IDENTITY and IDENTITY.ready),
                "signing_error": IDENTITY.error if IDENTITY and not IDENTITY.ready else None,
                "token_configured": bool(API_TOKEN),
                "tool": tool_version(),
            })
        else:
            self._send(404, {"error": "non trovato"})

    def do_POST(self):
        url = urlparse(self.path)
        try:
            if url.path not in ("/sign", "/verify"):
                raise SignError(404, "non trovato")
            self._authorized()
            data = self._body()
            if not _slots.acquire(timeout=30):
                raise SignError(503, "server occupato, riprova")
            try:
                if url.path == "/verify":
                    self._send(200, verify_bytes(data))
                    return
                name = safe_name(parse_qs(url.query).get("name", [""])[0])
                signed, verified, _ = sign_bytes(data)
            finally:
                _slots.release()
            filename = f"{name}-firmato.shortcut"
            self._send(200, signed, "application/octet-stream", {
                "Content-Disposition": "attachment; filename*=UTF-8''" + quote(filename),
                "X-Signature-Verified": "true" if verified else "false",
            })
        except SignError as e:
            self._error(e)
        except Exception as e:  # noqa: BLE001
            self._error(SignError(500, "errore interno", type(e).__name__))


def main():
    global IDENTITY
    IDENTITY = Identity()
    port = int(os.environ.get("PORT", "10000"))
    srv = ThreadingHTTPServer(("0.0.0.0", port), Handler)
    srv.daemon_threads = True
    state = "pronta" if IDENTITY.ready else f"NON pronta: {IDENTITY.error}"
    print(f"Shortcut Signer server {VERSION} sulla porta {port} — firma {state}", flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    main()
