#!/usr/bin/env python3
"""Chay GUI quan ly file nhac cua WaveBox tren may host.

Ban mo trinh duyet tai dia chi in ra (mac dinh http://127.0.0.1:8899).
Tu dien thoai, dung dia chi Tailscale cua host de truy cap cung mang.

Vi du:
    python host_admin/serve.py
    python host_admin/serve.py --port 8899 --host 0.0.0.0
"""
import argparse
import http.server
import os
import socket
import socketserver
import sys
import webbrowser

HERE = os.path.dirname(os.path.abspath(__file__))


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=HERE, **kwargs)

    def end_headers(self):
        # Khong cache de thay doi giao dien/JS duoc ap dung ngay.
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, fmt, *args):
        sys.stderr.write("  %s\n" % (fmt % args))


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


def local_ips():
    """Lay cac IP cua host (u tien IPv4 khong phai loopback)."""
    ips = set()
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip = info[4][0]
            if not ip.startswith("127."):
                ips.add(ip)
    except OSError:
        pass
    return sorted(ips)


def main():
    ap = argparse.ArgumentParser(description="Chay WaveBox Host Admin GUI")
    ap.add_argument("--port", type=int, default=8899)
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--no-browser", action="store_true",
                    help="Khong tu mo trinh duyet")
    args = ap.parse_args()

    with Server((args.host, args.port), Handler) as httpd:
        shown = f"http://127.0.0.1:{args.port}"
        print("=" * 62)
        print("  WAVEBOX - GUI QUAN LY FILE NHAC (HOST)")
        print("=" * 62)
        print(f"  Tren may host : {shown}")
        for ip in local_ips():
            print(f"  Tu may khac   : http://{ip}:{args.port}")
        print("=" * 62)
        print("  Nhan Ctrl+C de dung.")
        print()
        if not args.no_browser:
            try:
                webbrowser.open(shown)
            except Exception:
                pass
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\n  Da dung.")


if __name__ == "__main__":
    main()
