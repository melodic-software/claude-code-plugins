import http.server
import ssl
import sys
from pathlib import Path


def main():
    cert, key, port_file, target = sys.argv[1:5]

    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.0"

        def log_message(self, _fmt, *_args):
            sys.stderr.write(
                f"redirect: {self.command} {self.path.split('?')[0]} "
                f"auth={'Authorization' in self.headers}\n"
            )

        def redirect(self):
            safe_path = self.path.replace("\r", "").replace("\n", "")
            self.send_response(302)
            self.send_header("Location", f"https://{target}{safe_path}")
            self.send_header("Content-Length", "0")
            self.end_headers()

        do_GET = redirect  # noqa: N815  # outside-limit: http.server calls do_<METHOD>, https://docs.python.org/3/library/http.server.html
        do_POST = redirect  # noqa: N815  # outside-limit: http.server calls do_<METHOD>, https://docs.python.org/3/library/http.server.html

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(cert, key)
    server.socket = context.wrap_socket(server.socket, server_side=True)
    tmp_path = Path(port_file + ".tmp")
    tmp_path.write_text(str(server.server_address[1]), encoding="ascii")
    tmp_path.replace(port_file)
    server.serve_forever()


if __name__ == "__main__":
    main()
