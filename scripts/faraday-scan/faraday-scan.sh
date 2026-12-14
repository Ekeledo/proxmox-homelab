#!/usr/bin/env bash
# Weekly LAN scan -> Faraday (runs as root in CT109). Triggered by Semaphore.
set -euo pipefail
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export HOME=/root
TARGETS="${TARGETS:-192.168.1.0/24}"   # set to your LAN
WORKSPACE="${WORKSPACE:-home-lan}"
OUT_ROOT=/var/lib/faraday-scan
KEEP_RUNS=8
STAMP=$(date +%Y%m%d-%H%M)
OUT="$OUT_ROOT/$STAMP"
mkdir -p "$OUT"
exec > >(tee -a "$OUT/run.log") 2>&1
echo "== $(date -Is) scanning $TARGETS into workspace $WORKSPACE"

# 1. Host discovery + service versions, top 1000 TCP ports
nmap -sV --version-light -T4 --top-ports 1000 --open \
  -oX "$OUT/nmap.xml" -oG "$OUT/nmap.gnmap" $TARGETS >/dev/null
echo "nmap: $(grep -c 'Status: Up' "$OUT/nmap.gnmap" || true) hosts up, $(grep -o '/open/' "$OUT/nmap.gnmap" | wc -l) open ports"

# 1b. Homelab ports outside nmap's top 1000 (Proxmox UI, Home Assistant, Plex, alt TLS)
EXTRA_PORTS="${EXTRA_PORTS:-8006,8007,8123,9443,10443,32400}"
nmap -sV --version-light -T4 -p "$EXTRA_PORTS" --open \
  -oX "$OUT/nmap-extra.xml" -oG "$OUT/nmap-extra.gnmap" $TARGETS >/dev/null
echo "nmap extra ports ($EXTRA_PORTS): $(grep -o '/open/' "$OUT/nmap-extra.gnmap" | wc -l) open"

# 2. Web services nmap found -> nuclei target list
python3 - "$OUT/nmap.xml" "$OUT/nmap-extra.xml" > "$OUT/web-targets.txt" <<'PY'
import sys, xml.etree.ElementTree as ET
hosts = [h for f in sys.argv[1:] for h in ET.parse(f).findall('host')]
for h in hosts:
    a = h.find("address[@addrtype='ipv4']")
    if a is None:
        continue
    for p in h.findall('ports/port'):
        st = p.find('state')
        if st is None or st.get('state') != 'open':
            continue
        s = p.find('service')
        name = (s.get('name') if s is not None else '') or ''
        tun = (s.get('tunnel') if s is not None else '') or ''
        if 'http' in name or name == 'ssl' or tun == 'ssl':
            scheme = 'https' if (tun == 'ssl' or 'https' in name or name == 'ssl') else 'http'
            print(f"{scheme}://{a.get('addr')}:{p.get('portid')}")
PY
echo "nuclei targets: $(wc -l < "$OUT/web-targets.txt")"

# 3. Nuclei: known CVEs/misconfigs for detected tech, no DoS/fuzz/brute-force templates
nuclei -update-templates -silent || echo "template update failed; using cached templates"
if [ -s "$OUT/web-targets.txt" ]; then
  # -as: fingerprint each service (wappalyzer) and run only matching templates.
  # Hard cap so a slow target can't hold the weekly job open; partial results still upload.
  timeout --signal=INT "${NUCLEI_MAX:-30m}" \
  nuclei -l "$OUT/web-targets.txt" -as -severity low,medium,high,critical \
    -etags dos,fuzz,intrusive,bruteforce -rate-limit 50 -timeout 10 \
    -jsonl -o "$OUT/nuclei.jsonl" -silent -no-color -disable-update-check \
    || echo "nuclei stopped early or exited non-zero (exit $?); uploading what it found"
fi
echo "nuclei findings: $(cat "$OUT/nuclei.jsonl" 2>/dev/null | wc -l)"

# 4. Upload both reports to Faraday
/opt/faraday/venv/bin/python /usr/local/lib/faraday-scan/upload.py "$WORKSPACE" "$OUT/nmap.xml" "$OUT/nmap-extra.xml" "$OUT/nuclei.jsonl"

# 5. Keep the newest $KEEP_RUNS runs on disk
ls -1dt "$OUT_ROOT"/*/ | tail -n +$((KEEP_RUNS + 1)) | xargs -r rm -rf
echo "== $(date -Is) done"
