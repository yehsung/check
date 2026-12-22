"""클라우드 맥 로그인 창 시험의 가짜 인증 서버(계정 · 비밀값 없음 · 이 기계 안에서만).
운영 Supabase 주소를 /etc/hosts 로 127.0.0.1 에 돌려놓고 이 서버가 대신 답한다 — 운영 서버에는 아무것도 안 간다.
  client_release  → 구글 · 애플 단추가 뜨는 답
  authorize       → mode 파일이 close 면 가만히 있는 화면, finish 면 앱으로 돌려보내기(가짜 code)
  그 밖           → 400
사용: python3 -I fake_auth.py <cert.pem> <key.pem> <mode 파일> <기록 파일> [포트=443]"""
import http.server, json, ssl, sys, time

cert, key, mode_path, log_path = sys.argv[1:5]
port = int(sys.argv[5]) if len(sys.argv) > 5 else 443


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


server = http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
