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
│  Faraday                      (vulnerability mgmt)    │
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
| — | Faraday | Container | Vulnerability management: import scan results, track and prioritize findings |
<!-- CONFIRM: where Faraday runs (its own LXC/VM ID, or on the Docker host) -->

Most containers were deployed with the [Proxmox VE Community Scripts](https://community-scripts.github.io/ProxmoxVE/) and then configured and hardened by hand.

## ⚙️ Design Choices

- **LXC over VMs** for most services — low overhead on limited hardware (e.g. the Docker host runs in 2 GB RAM)
- **VM for Home Assistant** — HAOS expects a full VM for add-ons and updates
- **One service per container** — easy to snapshot, back up, rebuild or roll back independently
- **Tags** in Proxmox to track how each container was deployed

## 🔐 Security Practices

- No inbound ports opened on the home router — remote access via Twingate
- Single TLS-terminating entry point through Nginx Proxy Manager
- DNS filtering for all LAN clients via AdGuard Home
- Routine patching automated with Ansible through Semaphore
- Vulnerability findings centralized in **Faraday**: scan results imported, deduplicated, prioritized by severity and tracked through remediation
- <!-- Add your own: backups, snapshots, Proxmox firewall rules, VLANs, SSH key-only auth, non-root admin user, etc. -->

## 📸 Screenshots

<!-- Blur IPs, hostnames and tokens before uploading -->
| Grafana | AdGuard stats | Home Assistant | Faraday |
|---|---|---|---|
| ![](docs/grafana.png) | ![](docs/adguard.png) | ![](docs/homeassistant.png) | ![](docs/faraday.png) |

## 📁 Repo Contents

```
proxmox-homelab/
├── README.md
├── docker/          # docker-compose files (secrets removed)
├── ansible/         # playbooks run via Semaphore
├── nginx/           # proxy host notes / sample configs
└── docs/            # screenshots and diagrams
```

## 🗺️ Roadmap

- [ ] Prometheus data source for Grafana (node + container metrics)
- [ ] Kubernetes lab (k3s)
- [ ] SIEM / log aggregation
- [ ] Close the loop: Faraday findings → Ansible remediation playbooks in Semaphore
- [ ] Automated backups with Proxmox Backup Server
