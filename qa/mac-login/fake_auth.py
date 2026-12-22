"""클라우드 맥 로그인 창 시험의 가짜 인증 서버(계정 · 비밀값 없음 · 이 기계 안에서만).
이 기계의 시스템 프록시(포트+1)가 되어 운영 Supabase 로 가는 연결에 대신 답하고, 다른 곳은 거절한다.
/etc/hosts 만으로는 안 된다 — 앱의 URLSession 이 그것을 건너뛰고 운영 서버로 갔다(12-22 두 번 · 155 요청은 다 거절됨).
  client_release  → 구글 · 애플 단추가 뜨는 답
  authorize       → mode 파일이 close 면 가만히 있는 화면, finish 면 앱으로 돌려보내기(가짜 code)
  그 밖           → 400
사용: python3 -I fake_auth.py <cert.pem> <key.pem> <mode 파일> <기록 파일> [포트=443]"""
import http.server, json, socket, ssl, sys, threading, time

cert, key, mode_path, log_path = sys.argv[1:5]
port = int(sys.argv[5]) if len(sys.argv) > 5 else 443
host = "xfnhfjvubetkdnfkfljg.supabase.co"


class Handler(http.server.BaseHTTPRequestHandler):
    def answer(self, status, body=b"", kind="application/json", headers=()):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        for name, value in headers:
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(body)

    def handle_any(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        path = self.path.split("?")[0]
        with open(log_path, "a", encoding="utf-8") as log:
            log.write(json.dumps({"t": time.time(), "method": self.command, "path": path}) + "\n")
        if path == "/rest/v1/rpc/client_release":
            return self.answer(200, json.dumps({"status": "ok", "platform": "macos", "min_build": 1, "mode": "group",
                                                "gate": "off", "features": {"social_login": True}}).encode())
        if path == "/auth/v1/authorize":
            if open(mode_path, encoding="utf-8").read().strip() == "finish":
                return self.answer(302, headers=[("Location", "aingcheck://auth/callback?code=fake-code")])
            return self.answer(200, "<!doctype html><meta charset=utf-8><title>login window test</title><h1>로그인 창 시험</h1>".encode(),
                               "text/html; charset=utf-8")
        return self.answer(400, b'{"error":"fake_server","msg":"fake server"}')

    do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = do_HEAD = handle_any

    def log_message(self, *_):
        pass


context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)


def note(**fields):
    with open(log_path, "a", encoding="utf-8") as log:
        log.write(json.dumps({"t": time.time(), **fields}) + "\n")


class Server(http.server.ThreadingHTTPServer):
    """악수(TLS)를 연결마다 제 줄기에서 한다. 듣는 소켓을 통째로 감싸면 말 없는 연결 하나가 뒤의 모든 연결을 막는다
    (12-22 첫 실행: 앱 물음이 하나도 안 와 구글 단추가 안 떴다)."""
    daemon_threads = True

    def finish_request(self, request, client_address):
        request.settimeout(20)
        try:
            tls = context.wrap_socket(request, server_side=True)
        except OSError as error:
            return note(tls_failed=str(error)[:200])
        try:
            super().finish_request(tls, client_address)
        finally:
            tls.close()

    def handle_error(self, request, client_address):
        note(connection_error=repr(sys.exc_info()[1])[:200])


class Server6(Server):
    address_family = socket.AF_INET6


class ProxyServer(Server):
    """HTTPS 프록시: CONNECT 를 받아 그 자리에서 가짜 서버로 답한다. 우리 주소가 아니면 403."""

    def finish_request(self, request, client_address):
        request.settimeout(20)
        head = b""
        while not head.endswith(b"\r\n\r\n") and len(head) < 8192:
            byte = request.recv(1)
            if not byte:
                return
            head += byte
        target = head.split(b" ")[1].decode("latin1") if head.startswith(b"CONNECT ") else ""
        if target != host + ":443":
            return request.sendall(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        request.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n")
        super().finish_request(request, client_address)


threading.Thread(target=ProxyServer(("127.0.0.1", port + 1), Handler).serve_forever, daemon=True).start()
threading.Thread(target=Server6(("::1", port), Handler).serve_forever, daemon=True).start()
Server(("127.0.0.1", port), Handler).serve_forever()
