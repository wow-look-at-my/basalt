#!/usr/bin/env python3
"""Patch /opt/basalt/serve/handler.py from a Basalt release archive to add /ready."""
import sys
from pathlib import Path

ANCHOR = (
    '                self._json(200, {"status": "ok", "max_context": shown.engine.max_context, "model": shown.model,\n'
    '                                 "images": shown.vision is not None, "api_key": bool(shared.api_key),\n'
    '                                 "loaded": shown.loaded(), "loading": shown.loading, "service": "basalt",\n'
    '                                 "percent": load.get("percent") if load else None, "swap": router.swap_status()})\n'
)

READY_ROUTE = (
    '            elif path in ("/ready", "/api/ready"):\n'
    '                if router.registering and not router.services:\n'
    '                    return self._json(503, {"status": "starting", "service": "basalt", "loaded": False,\n'
    '                                            "startup": router.registry.status()}, {"Retry-After": str(RETRY_AFTER_S)})\n'
    '                shown = router.shown()\n'
    '                load = shown.load_progress()\n'
    '                ready = shown.loaded() and not shown.loading and shown.boot_error is None\n'
    '                code = 200 if ready else 503\n'
    '                headers = None if ready else {"Retry-After": str(RETRY_AFTER_S)}\n'
    '                self._json(code, {"status": "ready" if ready else "loading", "max_context": shown.engine.max_context,\n'
    '                                  "model": shown.model, "loaded": shown.loaded(), "loading": shown.loading,\n'
    '                                  "service": "basalt", "percent": load.get("percent") if load else None}, headers)\n'
)

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
if '"/ready"' in text:
    sys.exit(0)
if ANCHOR not in text:
    raise SystemExit(f"could not locate /health handler block in {path}")
path.write_text(text.replace(ANCHOR, ANCHOR + READY_ROUTE, 1), encoding="utf-8")
