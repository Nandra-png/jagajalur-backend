"""One-shot live poll against the real MAGMA API.

Why this exists: the demo runs in fixtures mode, so the live code path (login,
token reuse, the 61-minute gate, real payload parsing) is never exercised by the
normal test suite. Before a demo, run this once to prove the credentials work and
that volcano/list and volcano/var parse into the database.

    bash scripts/probe-magma.sh

It polls exactly two routes and stops. Credentials come from .env through the
worker config; nothing is printed, and the login gate is never bypassed.

A local resolver can fail on this domain while the host itself is reachable. When
MAGMA_DNS_FALLBACK is set, the host is resolved through that resolver and the
connection is pinned to the resulting address, so the probe does not depend on the
machine's DNS configuration.
"""
from __future__ import annotations

import json
import os
import socket
import subprocess
import sys

from jagajalur_worker import config
from jagajalur_worker.scheduler import Scheduler


def _resolve_via(host: str, resolver: str) -> str | None:
    """Resolve host through a specific DNS server, using dig."""
    try:
        out = subprocess.run(
            ["dig", "+short", f"@{resolver}", host],
            capture_output=True, text=True, timeout=10,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    for line in out.stdout.splitlines():
        line = line.strip()
        # Skip CNAME targets: only take an IPv4 literal.
        if line and line[0].isdigit() and "." in line:
            return line
    return None


def main(argv: list[str]) -> int:
    cfg = config.load()
    if not cfg.is_live:
        print("probe: WORKER_MODE is not live; set it in .env or the environment", file=sys.stderr)
        return 2

    routes = argv[1:] or ["volcano_list", "var"]

    # Optional DNS fallback: the machine's resolver may not answer for this domain.
    resolver = os.environ.get("MAGMA_DNS_FALLBACK", "").strip()
    if resolver:
        host = cfg.magma_base_url.split("://", 1)[-1].split("/", 1)[0]
        address = _resolve_via(host, resolver)
        if address:
            original = socket.getaddrinfo

            def pinned(name, *args, **kwargs):
                if name == host:
                    name = address
                return original(name, *args, **kwargs)

            socket.getaddrinfo = pinned              # type: ignore[assignment]
            print(f"dns: {host} -> {address} (via {resolver})")

    sched = Scheduler(cfg)

    failed = 0
    for route in routes:
        try:
            out = sched.poll_once(route)
        except Exception as exc:                    # noqa: BLE001 - report, do not crash
            # The message never contains the URL: MagmaClient strips it.
            print(f"{route}: FAILED ({type(exc).__name__})", file=sys.stderr)
            failed += 1
            continue
        print(f"{route}: {json.dumps(out, default=str)}")

    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
