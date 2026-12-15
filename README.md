# 🖥️ Proxmox Homelab

A self-hosted homelab running **Proxmox VE 9** on repurposed hardware (an old MacBook Pro), used as a sandbox for security tooling and vulnerability management, automation, monitoring, container workloads and home services. Running since 2023.

![Proxmox VE dashboard](docs/proxmox-dashboard.png)

## 🎯 Goals

- Practice enterprise Linux security and automation patterns at home
- Isolate each service in its own lightweight container
- Reach lab services remotely without opening inbound ports
- Provide network-wide ad/tracker blocking and home automation

## 🧱 Architecture

```
                         Internet
                            │
                         Twingate
                (zero-trust remote access)
                            │
┌───────────────────────────┴───────────────────────────┐
│              Proxmox VE 9 — single node "pve"         │
│                                                       │
│  VM 100  Home Assistant OS    (home automation)       │
│                                                       │
│  LXC 101 Docker               (container host)        │
│  LXC 102 Grafana              (monitoring dashboards) │
│  LXC 103 Twingate Connector   (remote access)         │
│  LXC 104 Semaphore            (Ansible automation UI) │
│  LXC 105 Apache Tomcat        (Java web apps)         │
│  LXC 106 Fedora               (RHEL-family test box)  │
│  LXC 107 AdGuard Home         (LAN DNS filtering)     │
│  LXC 108 Nginx Proxy Manager  (reverse proxy + TLS)   │
│  LXC 109 Faraday              (vulnerability mgmt)    │
│                                                       │
│  Storage: local + local-lvm                           │
└───────────────────────────────────────────────────────┘
```

## 🧩 Workloads

| ID | Name | Type | Role |
|---|---|---|---|
| 100 | Home Assistant | VM | Home automation hub |
| 101 | Docker | LXC | Container runtime for self-hosted apps |
| 102 | Grafana | LXC | Monitoring and dashboards |
| 103 | Twingate Connector | LXC | Zero-trust remote access without port-forwarding |
| 104 | Semaphore | LXC | Web UI for Ansible playbooks (patching, config) |
| 105 | Apache Tomcat | LXC | Java application server |
| 106 | Fedora | LXC | RHEL-family test environment |
| 107 | AdGuard Home | LXC | Network-wide DNS filtering and ad/tracker blocking |
| 108 | Nginx Proxy Manager | LXC | Reverse proxy with SSL certificates |
| 109 | Faraday | LXC | Vulnerability management: import scan results, track and prioritize findings |

Most containers were deployed with the [Proxmox VE Community Scripts](https://community-scripts.github.io/ProxmoxVE/) and then configured and hardened by hand.

## 📈 Monitoring

Proxmox streams host and guest metrics over UDP to InfluxDB, and Grafana charts them from the same container. Grafana is reached by name (`grafana.home`) through AdGuard DNS and Nginx Proxy Manager. Full setup: [`monitoring/`](monitoring/), [`nginx/`](nginx/).

```mermaid
flowchart LR
  P["Proxmox pvestatd"] -- "UDP 8089" --> I["InfluxDB 1.13"]
  I -- "InfluxQL" --> G["Grafana 13.4"]
  B["Browser"] -- "grafana.home" --> N["Nginx Proxy Manager"] --> G
```

## 🤖 Automation (Ansible + Semaphore)

Semaphore runs these playbooks against the Proxmox host over a source-restricted SSH key. Details and lessons learned: [`ansible/`](ansible/).

| Job | Schedule | Result |
|---|---|---|
| Check updates | Daily | Pending and security update counts per container |
| Patch containers | Weekly | Pre-patch snapshot, disk-space preflight, upgrade, restart-needed report, snapshot pruning |
| Rollback container | On demand | Restore a container to its last pre-patch snapshot |
| Faraday LAN scan | Weekly | nmap + nuclei across the LAN, results imported into Faraday |

## 🛡️ Vulnerability Scanning (Faraday)

A weekly scan from the Faraday container discovers hosts and services with **nmap**, checks every web service with **nuclei** (no DoS, fuzzing or brute-force templates), and uploads both reports to a Faraday workspace where findings are deduplicated and tracked. Scripts: [`scripts/faraday-scan/`](scripts/faraday-scan/).

## ⚙️ Design Choices

- **LXC over VMs** for most services — low overhead on limited hardware (e.g. the Docker host runs in 2 GB RAM)
- **VM for Home Assistant** — HAOS expects a full VM for add-ons and updates
- **One service per container** — easy to snapshot, back up, rebuild or roll back independently
- **Tags** in Proxmox to track how each container was deployed

## 🔐 Security Practices

- No inbound ports opened on the home router — remote access via Twingate
- Single TLS-terminating entry point through Nginx Proxy Manager
- DNS filtering for all LAN clients via AdGuard Home
- Routine patching automated with Ansible through Semaphore, with a snapshot before every update and one-click rollback
- Automation SSH key restricted by source IP (`from=` in `authorized_keys`)
- Weekly nmap + nuclei scans of the LAN feeding Faraday
- Vulnerability findings centralized in **Faraday**: scan results imported, deduplicated, prioritized by severity and tracked through remediation
- <!-- Add your own: backups, snapshots, Proxmox firewall rules, VLANs, SSH key-only auth, non-root admin user, etc. -->

## 📸 Screenshots

IP addresses are masked.

| Grafana: Observability & Reliability | AdGuard Home: LAN DNS filtering |
|---|---|
| ![Grafana Proxmox dashboard](docs/grafana.jpg) | ![AdGuard Home dashboard](docs/adguard.jpg) |
| **Nginx Proxy Manager: `grafana.home`** | **Home Assistant: automations** |
| ![Nginx Proxy Manager proxy hosts](docs/npm.jpg) | ![Home Assistant automations](docs/homeassistant.jpg) |
| **Twingate Connector (Home Assistant add-on)** | **Faraday: first LAN scan (21 hosts, 11 findings)** |
| ![Twingate Connector add-on](docs/twingate.jpg) | ![Faraday home-lan workspace](docs/faraday.jpg) |

## 📁 Repo Contents

```
proxmox-homelab/
├── README.md
├── ansible/         # patching, rollback and scan playbooks run via Semaphore
├── monitoring/      # Proxmox → InfluxDB → Grafana setup and sample configs
├── nginx/           # reverse proxy + local DNS notes
├── scripts/         # faraday-scan: nmap + nuclei → Faraday uploader
└── docs/            # screenshots and diagrams
```

## 📝 Changelog

| Date | Change |
|---|---|
| 2026-12-14 | InfluxDB locked to localhost with auth after the first scan flagged it |
| 2026-12-14 | Weekly nmap + nuclei scans uploading to Faraday, scheduled in Semaphore |
| 2026-12-14 | Ansible patching with snapshots, preflight disk check, rollback; daily update report |
| 2026-12-14 | Proxmox metrics → InfluxDB → Grafana; `grafana.home` via AdGuard + Nginx Proxy Manager |
| 2026-12-14 | Grafana container resized to 2 GB RAM / 8 GB disk; AdGuard disk grown to 4 GB |

## 🗺️ Roadmap

- [ ] Prometheus data source for Grafana (node + container metrics)
- [ ] Kubernetes lab (k3s)
- [ ] SIEM / log aggregation
- [ ] InfluxDB retention policy and DHCP reservations for core services
- [ ] Close the loop: Faraday findings → Ansible remediation playbooks in Semaphore
- [ ] Automated backups with Proxmox Backup Server
