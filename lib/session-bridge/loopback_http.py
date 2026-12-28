import http.client
import json
import math
import socket
import time
from typing import Any, TypeGuard, cast

PING_MAX_BYTES = 4096
MAX_PORT = 65535


def valid_port(port: object) -> TypeGuard[int]:
    return type(port) is int and 1 <= port <= MAX_PORT


class DeadlineSocket(socket.socket):
    """Charge every operation, including HTTPResponse's buffered reads, to one deadline."""

    def __init__(self, deadline: float) -> None:
        super().__init__()
        self.deadline = deadline

    def _set_remaining(self) -> None:
        remaining = self.deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError
        self.settimeout(remaining)

    def connect(self, address: Any, /) -> None:
        self._set_remaining()
        super().connect(address)

    def sendall(self, data: Any, flags: int = 0, /) -> None:
        self._set_remaining()
        super().sendall(data, flags)

    def recv(self, bufsize: int, flags: int = 0, /) -> bytes:
        self._set_remaining()
        return super().recv(bufsize, flags)

    def recv_into(self, buffer: Any, nbytes: int = 0, flags: int = 0) -> int:
        self._set_remaining()
        return super().recv_into(buffer, nbytes, flags)


def ping(port: object, timeout: object = 1.0) -> dict[str, Any] | None:
    if (
        not valid_port(port)
        or isinstance(timeout, bool)
        or not isinstance(timeout, (int, float))
    ):
        return None
    try:
        if not math.isfinite(timeout) or timeout <= 0:
            return None
        deadline = time.monotonic() + timeout
        with DeadlineSocket(deadline) as sock:
            sock.connect(("127.0.0.1", port))
            # Why: closing on the client keeps TIME_WAIT off the reusable server port.
            request = f"GET /api/ping HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\n\r\n"
            sock.sendall(request.encode("ascii"))
            with http.client.HTTPResponse(sock) as response:
                response.begin()
                if (
                    response.status != 200
                    or response.headers.get_content_type() != "application/json"
                    or response.length is None
                    or not 0 < response.length <= PING_MAX_BYTES
                ):
                    return None
                raw = response.read(PING_MAX_BYTES)
                if response.length:
                    return None
                body = json.loads(raw)
    except (
        OSError,
        OverflowError,
        ValueError,
        RecursionError,
        http.client.HTTPException,
    ):
        return None
    if not isinstance(body, dict) or time.monotonic() >= deadline:
        return None
    return cast(dict[str, Any], body)
