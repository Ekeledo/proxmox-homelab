# Monitoring: Proxmox → InfluxDB → Grafana

Proxmox pushes host and guest metrics over UDP to InfluxDB; Grafana reads them from InfluxDB.
Nothing in Grafana logs into Proxmox, and no API token is involved.

```mermaid
flowchart LR
  P["pvestatd on the Proxmox host<br/>host + guest stats, ~every 10 s"] -- "UDP 8089 (push)" --> I
  subgraph CT102 ["LXC 102 · grafana"]
    I["InfluxDB 1.13<br/>database: proxmox"] -- "InfluxQL, localhost:8086" --> G["Grafana 13.4<br/>dashboard 10048"]
  end
  B["Browser → grafana.home"] -- DNS --> A["AdGuard Home (LXC 107)"]
  B -- HTTP --> N["Nginx Proxy Manager (LXC 108)"] -- ":3000" --> G
```

## 1. Size the Grafana container (Proxmox shell)

```bash
pct set 102 --memory 2048     # Grafana 13 + InfluxDB swapped hard at 1 GB
pct resize 102 rootfs 8G      # a full 4 GB disk broke a Grafana upgrade mid-install
```

## 2. InfluxDB 1.x in LXC 102

```bash
apt update && apt install -y curl gnupg
install -d /etc/apt/keyrings
curl -fsSL https://repos.influxdata.com/influxdata-archive.key | gpg --dearmor -o /etc/apt/keyrings/influxdata.gpg
echo 'deb [signed-by=/etc/apt/keyrings/influxdata.gpg] https://repos.influxdata.com/debian stable main' > /etc/apt/sources.list.d/influxdata.list
apt update && apt install -y influxdb
systemctl enable --now influxdb
```

Append to `/etc/influxdb/influxdb.conf` (sample: [`influxdb-udp.conf`](influxdb-udp.conf)), then:

```bash
influx -execute 'CREATE DATABASE proxmox'
systemctl restart influxdb
ss -tulnp | grep -E '8086|8089'
```

## 3. Proxmox metric server

Datacenter → Metric Server → Add → InfluxDB: name `grafana-influx`, server = Grafana container IP,
port `8089`, protocol `UDP`. Stored in `/etc/pve/status.cfg` (sample: [`status.cfg.example`](status.cfg.example)).

## 4. Grafana

| Data source field | Value |
|---|---|
| Type | InfluxDB, query language InfluxQL |
| URL | `http://localhost:8086` (same container) |
| Database | `proxmox` |
| Auth | none |

Dashboard: Dashboards → New → Import → ID **10048** → pick the data source above.

## Known limits

- UDP has no delivery check: if InfluxDB is down, those metrics are lost.
- InfluxDB keeps data forever by default; a retention policy (e.g. 90 days) is on the to-do list.
- InfluxDB auth is off; it is reachable only on the LAN.
