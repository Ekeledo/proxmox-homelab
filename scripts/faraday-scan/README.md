# Weekly LAN vulnerability scan → Faraday

Runs inside the Faraday LXC (109), triggered weekly by Semaphore (`ansible/faraday-scan.yml`).

1. **nmap** – top 1000 TCP ports with service versions across the LAN, plus a second pass for homelab
   ports outside that list (Proxmox UI 8006, Home Assistant 8123, Plex 32400, alt TLS).
2. **nuclei** – every HTTP/HTTPS service nmap found, fingerprinted first (`-as`) so only templates for the
   detected technology run; severity low → critical; `dos`, `fuzz`, `intrusive` and `bruteforce`
   templates excluded; 50 requests/s; capped at 30 minutes (`NUCLEI_MAX`), partial results still upload.
   Running the full template set took over an hour on 14 services, hence the fingerprinting and cap.
3. **upload.py** – signs in to Faraday and loads results into workspace `home-lan` (created on first run).
   nmap XML goes through the normal report upload. Faraday 5.26 does not auto-detect nuclei v3 JSONL, so
   that file is parsed locally with `faraday-plugins --plugin_id nuclei` and sent to the `bulk_create` API.
4. Keeps the newest 8 runs under `/var/lib/faraday-scan/`.

| File | Installed at |
|---|---|
| `faraday-scan.sh` | `/usr/local/bin/faraday-scan.sh` |
| `upload.py` | `/usr/local/lib/faraday-scan/upload.py` (runs with Faraday's venv Python) |
| `faraday-scan-setcreds` | `/usr/local/sbin/faraday-scan-setcreds` |

Faraday Community allows a single user, so the uploader uses that login. Run `faraday-scan-setcreds`
inside the container once: it prompts for the password, verifies it against Faraday, and stores it in
`/etc/faraday-scan/credentials` (root only, never in this repo).

Requirements in the container: `nmap`, `nuclei` (v3, in `/usr/local/bin`), Faraday 5.x at `/opt/faraday`.
