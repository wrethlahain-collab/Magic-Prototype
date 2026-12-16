#!/usr/bin/env python3
"""Rebuild binary assets from the base64 text chunks in assets-b64/.

The push route for this repo is text-only, so models/icon are stored
as base64 chunks. Run once after cloning:  python3 restore_assets.py
Each rebuilt file is verified against the SHA-256 in the manifest.
"""
import base64
import hashlib
import json
import os
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))


def main() -> int:
    with open(os.path.join(ROOT, "assets-b64", "manifest.json")) as f:
        manifest = json.load(f)
    ok = True
    for rel, info in manifest.items():
        parts = []
        for i in range(info["chunks"]):
            chunk = os.path.join(
                ROOT, "assets-b64", f"{info['b64_name']}.{i:03d}"
            )
            with open(chunk) as f:
                parts.append(f.read().strip())
        data = base64.b64decode("".join(parts))
        digest = hashlib.sha256(data).hexdigest()
        if digest != info["sha256"] or len(data) != info["bytes"]:
            print(f"FAIL {rel}: sha256/size mismatch")
            ok = False
            continue
        dest = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "wb") as f:
            f.write(data)
        print(f"OK   {rel} ({len(data)} bytes)")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
