# Ansible playbooks (run from Semaphore)

Semaphore (LXC 104) SSHes to the Proxmox host as root with a dedicated key, restricted in
`authorized_keys` with `from="<semaphore-ip>"`. Playbooks drive the containers with `pct exec`.

| Playbook | Semaphore schedule | What it does |
|---|---|---|
| `check-updates.yml` | Daily 6:30 AM ET | Read-only: pending and security update counts per container |
| `patch-containers.yml` | Sunday 3:30 AM ET | Snapshot → disk-space check → apt/dnf/apk upgrade → restart-needed report → prune old snapshots |
| `rollback.yml` | Manual, survey var `ctid` | Roll a container back to its newest `prepatch_*` snapshot and start it |
| `faraday-scan.yml` | Saturday 10:00 PM ET | Runs the nmap + nuclei scan in the Faraday LXC and uploads to Faraday (see `scripts/faraday-scan`) |

Setup: copy `inventory.ini.example` to `inventory.ini` and set the host IP. Tunables live in `group_vars/proxmox.yml`.

## Lessons baked in

- **`pct exec` hangs under Ansible** because it waits on stdin → every call passes `stdin: "\n"` and a task `timeout`.
- **One container failing must not stop the run** → each container is patched inside `block`/`rescue`, and the play fails at the end if any did.
- **"40 upgraded" was read as "0 upgraded"** by a substring check → change detection uses an anchored regex (`(?m)^0 upgraded, 0 newly installed`).
- **One timestamp per run** (`set_fact` at the start) so all snapshots from a run share a name.
- **A full disk broke a Grafana upgrade** → containers under `min_free_mb` are skipped and reported instead of half-installed.
- **dpkg fsync made each container take ~5 min** → `--force-unsafe-io`, acceptable because every run snapshots first.
- Semaphore itself is excluded so a run can't kill its own runner.
