"""Upload scan reports to Faraday with the login saved by faraday-scan-setcreds.

nmap XML goes through Faraday's normal report upload (auto-detected).
nuclei v3 JSONL is not auto-detected by Faraday, so it is parsed locally with
faraday-plugins (plugin "nuclei") and sent to the bulk_create API instead.
"""
import json
import os
import subprocess
import sys

import requests

BASE = "http://127.0.0.1:5985"
CRED = "/etc/faraday-scan/credentials"
PLUGINS = "/opt/faraday/venv/bin/faraday-plugins"
FORCE_PLUGIN = {".jsonl": "nuclei"}


def creds():
    d = {}
    with open(CRED) as fh:
        for line in fh:
            k, _, v = line.strip().partition("=")
            if k:
                d[k] = v
    return d["FARADAY_USER"], d["FARADAY_PASSWORD"]


def main():
    ws = sys.argv[1]
    files = [f for f in sys.argv[2:] if os.path.isfile(f) and os.path.getsize(f) > 0]
    user, pw = creds()
    s = requests.Session()
    r = s.post(f"{BASE}/_api/login", json={"email": user, "password": pw}, timeout=30)
    if r.status_code != 200:
        sys.exit(f"login failed: HTTP {r.status_code}")
    if s.get(f"{BASE}/_api/v3/ws/{ws}", timeout=30).status_code == 404:
        r = s.post(f"{BASE}/_api/v3/ws", json={"name": ws, "description": "Weekly automated LAN scans (nmap + nuclei)"}, timeout=30)
        r.raise_for_status()
        print(f"created workspace {ws}")
    csrf = s.get(f"{BASE}/_api/session", timeout=30).json().get("csrf_token", "")
    failed = 0
    for f in files:
        name = os.path.basename(f)
        plugin = FORCE_PLUGIN.get(os.path.splitext(f)[1])
        if plugin:
            out = subprocess.run([PLUGINS, "process-report", "--plugin_id", plugin, f],
                                 capture_output=True, text=True, check=True, cwd="/tmp").stdout
            data = json.loads(out)
            n = sum(len(h.get("vulnerabilities", [])) + sum(len(sv.get("vulnerabilities", [])) for sv in h.get("services", []))
                    for h in data.get("hosts", []))
            r = s.post(f"{BASE}/_api/v3/ws/{ws}/bulk_create", json=data,
                       headers={"X-CSRFToken": csrf}, timeout=600)
            print(f"bulk {name} ({plugin}, {n} findings): HTTP {r.status_code} {r.text[:200]}")
        else:
            with open(f, "rb") as fh:
                r = s.post(f"{BASE}/_api/v3/ws/{ws}/upload_report",
                           files={"file": (name, fh)}, data={"csrf_token": csrf}, timeout=600)
            print(f"upload {name}: HTTP {r.status_code} {r.text[:200]}")
        failed += r.status_code >= 300
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
