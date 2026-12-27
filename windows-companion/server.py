"""
Windows Companion Server for HarmonyOS Remote Fingerprint Unlock.

Chay tren Windows de:
- Nhan lenh /ping (kiem tra ket noi tu dien thoai HarmonyOS)
- Nhan lenh /lock (khoa man hinh Windows ngay lap tuc)
- Nhan lenh /unlock (luu y: Windows Lock Screen yeu cau Credential Provider DLL
  nhu czqu/RemoteFingerUnlock de mo khoa khi da Lock Win+L; server nay co the
  phat su kien hoac giu may khong ngu / chay lenh tuy chon khi da dang nhap).
"""

import ctypes
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

HOST = "0.0.0.0"
PORT = int(os.environ.get("RFU_PORT", "8765"))
SECRET_TOKEN = os.environ.get("RFU_TOKEN", "my-secret-token")


class UnlockHandler(BaseHTTPRequestHandler):
    def _send_json(self, code: int, payload: dict) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self) -> None:
        token = self.headers.get("X-Auth-Token", "")
        if token != SECRET_TOKEN:
            self._send_json(401, {"ok": False, "error": "Unauthorized"})
            return

        if self.path == "/ping":
            self._send_json(200, {"ok": True, "message": "Pong from Windows!"})
            return

        if self.path == "/lock":
            # Khoa man hinh Windows bang Win32 API
            ctypes.windll.user32.LockWorkStation()
            self._send_json(200, {"ok": True, "message": "Windows locked"})
            return

        if self.path == "/unlock":
            # Gui phim Space/Wake man hinh; de mo khoa qua man hinh mat khau Win+L,
            # can cai them Windows Credential Provider (vd: czqu/RemoteFingerUnlock).
            print("[UNLOCK] Nhan duoc xac thuc van tay hop le tu dien thoai!")
            self._send_json(
                200,
                {
                    "ok": True,
                    "message": "Da nhan xac thuc van tay! (Can Credential Provider de mo khoa Win+L)",
                },
            )
            return

        self._send_json(404, {"ok": False, "error": "Unknown endpoint"})


if __name__ == "__main__":
    print(f"Remote Fingerprint Unlock Server dang chay tai http://{HOST}:{PORT}")
    print(f"Secret Token: {SECRET_TOKEN}")
    print("Nho mo Firewall cong TCP 8765 neu dien thoai khong ping duoc.")
    HTTPServer((HOST, PORT), UnlockHandler).serve_forever()
