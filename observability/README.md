# Observability Stack

Complementary monitoring / observability stack for the **Linux Server Hardening &
Automation Toolkit**. It provides metrics, alerting and dashboards for a hardened
Ubuntu host, covering the same signals the toolkit's shell health monitor
(`scripts/08-health-monitor.sh`) checks — CPU, memory, disk and SSH brute-force —
plus host-level visibility (load, network, uptime) with history and alerting.

## Components

| Service        | Image                       | Port  | Purpose                                  |
|----------------|-----------------------------|-------|------------------------------------------|
| Prometheus     | `prom/prometheus:v2.54.1`   | 9090  | Metric collection, storage & rule engine |
| node_exporter  | `prom/node-exporter:v1.8.2` | 9100  | Host metrics (CPU, mem, disk, net, …)    |
| Alertmanager   | `prom/alertmanager:v0.27.0` | 9093  | Alert routing / grouping / inhibition    |
| Grafana        | `grafana/grafana:11.2.0`    | 3000  | Dashboards (provisioned)                 |

All four run on a shared user-defined network (`monitoring`), use
`restart: unless-stopped`, and have healthchecks where the image supports it.

## Prerequisites

- **Docker Engine** + **Docker Compose v2** (`docker compose version`).
- Run on **Ubuntu Server 22.04+** (the same target the toolkit hardens).
- ~1 GB RAM and a few GB disk for the metric/TSDB volumes.

## Quick start

```bash
# 1. Configure secrets/ports (never commit .env)
cp observability/.env.example observability/.env
$EDITOR observability/.env          # set GRAFANA_ADMIN_PASSWORD, optional ports

# 2. Start the stack from the repo root
docker compose -f observability/docker-compose.yml up -d

# 3. Check status / logs
docker compose -f observability/docker-compose.yml ps
docker compose -f observability/docker-compose.yml logs -f
```

### Where to open

| UI          | URL                     | Default credentials                        |
|-------------|-------------------------|--------------------------------------------|
| Grafana     | http://<host>:3000      | `admin` / value of `GRAFANA_ADMIN_PASSWORD` |
| Prometheus  | http://<host>:9090      | none                                       |
| Alertmanager| http://<host>:9093      | none                                       |

> **Default credentials note:** the stack sets the Grafana admin password from the
> `GRAFANA_ADMIN_PASSWORD` env var (default `change-me`). **Change it** in
> `observability/.env` before exposing Grafana to any network. Grafana is
> reached over HTTP here; put it behind a TLS reverse proxy (e.g. Nginx) for
> internet-facing use.

## Directory layout

```
observability/
├── docker-compose.yml
├── .env.example
├── prometheus/
│   ├── prometheus.yml
│   └── rules/alerts.yml
├── alertmanager/
│   └── alertmanager.yml
├── grafana/
│   ├── provisioning/
│   │   ├── datasources/datasource.yml
│   │   └── dashboards/dashboard.yml
│   └── dashboards/node-overview.json
└── README.md
```

## Alert rules

Rules live in `prometheus/rules/alerts.yml` and are grouped under `node-health`.
Thresholds mirror `08-health-monitor.sh` (CPU/MEM/DISK > 85 %):

| Alert                     | Condition                                              | For   | Severity |
|---------------------------|--------------------------------------------------------|-------|----------|
| `InstanceDown`            | `up == 0`                                              | 1m    | critical |
| `HighCpuLoad`             | CPU utilisation > 85 %                                  | 5m    | warning  |
| `HighMemoryUsage`         | memory usage > 85 %                                     | 5m    | warning  |
| `LowDiskSpace`            | any real filesystem > 85 % full                         | 10m   | warning  |
| `TooManyFailedSshLogins`  | inbound TCP connection rate (`node_netstat_Tcp_PassiveOpens`) > 25/s | 5m | warning |
| `HighSystemLoad`          | 5-min load per core > 2                                 | 10m   | warning  |
| `NodeRebooted`            | uptime < 10 min                                         | 0m    | info     |

### SSH brute-force caveat (please read)

The toolkit's shell monitor counts failed SSH logins from `journalctl`:
`journalctl -u ssh --since "-1 hour" | grep -c "Failed password" >= 10`.

**node_exporter cannot expose SSH authentication failures** — it has no
syslog/journald collector, and there is deliberately no fabricated metric here.
Instead, `TooManyFailedSshLogins` uses
`rate(node_netstat_Tcp_PassiveOpens[5m])` — the rate of *server-side* (inbound)
TCP connection attempts — as a justified host-level proxy. A sustained spike is
consistent with a brute-force/scan burst, but it is **not** SSH-specific and can
also be caused by other inbound traffic.

For an **exact** failed-login count, choose one of:

1. **Fail2Ban metrics** — the toolkit installs Fail2Ban (`04-fail2ban.sh`).
   Add a Fail2Ban Prometheus exporter (e.g. `fail2ban-exporter`), scrape it, and
   alert on the banned-IP count for the `sshd` jail.
2. **node_exporter textfile collector** — run a small cron/systemd job that
   writes a Prometheus text file (e.g.
   `node_textfile_ssh_failed_logins 3` from
   `journalctl -u ssh --since "-1h" | grep -c "Failed password"`) into the
   directory mounted with `--collector.textfile.directory`, then alert on
   `node_textfile_ssh_failed_logins > 10`.

Either approach keeps the metric real and honest rather than inventing a
node_exporter metric that does not exist.

## How alerts flow

```
node_exporter ──► Prometheus ──(rule fires)──► Alertmanager ──► receiver
   (metrics)      (evaluate rules)   (group/wait/inhibit)     (webhook/email)
```

1. Prometheus scrapes node_exporter every 15 s and evaluates
   `prometheus/rules/alerts.yml` every 30 s.
2. When a rule is `for` its duration, it fires to Alertmanager
   (`alertmanager:9093`, configured under `alerting:` in `prometheus.yml`).
3. Alertmanager groups by `alertname`/`instance`/`severity`, waits `group_wait`,
   then delivers to a receiver. `inhibit_rules` suppresses warning/info noise for
   an instance that already has a critical alert.
4. The default receiver is a **no-op webhook placeholder**
   (`http://127.0.0.1:5001/`). Replace it, or uncomment the email example, in
   `alertmanager/alertmanager.yml` to send real notifications, then reload:
   `docker compose -f observability/docker-compose.yml restart alertmanager`.

## Grafana dashboard

Grafana is provisioned automatically:

- Datasource: `Prometheus` → `http://prometheus:9090` (`isDefault: true`,
  fixed `uid: prometheus`).
- Dashboard provider: file-based, reading `/var/lib/grafana/dashboards`.
- Dashboard: **Node Overview** (`node-overview.json`) with 7 panels — CPU usage,
  memory usage, disk usage per mountpoint, network throughput, load average,
   node-exporter `up` status, and uptime.

After edits to the dashboard JSON, Grafana picks them up within ~30 s
(`updateIntervalSeconds: 30`); datasource/dashboard provisioning changes require
restarting the Grafana container.

## Pointing node-exporter at remote hosts

This compose file runs **on the host being monitored**: the `node-exporter`
service mounts the host's `/proc`, `/sys` and `/` read-only (`--path.rootfs=/host`)
and runs with `pid: host` so it reports the host's real metrics.

To monitor **additional remote hosts**:

1. Run node_exporter on each remote host (e.g. as a systemd service or its own
   container exposing port 9100).
2. Add them as extra scrape targets in `prometheus/prometheus.yml`:
   ```yaml
   - job_name: 'node-exporter-remote'
     static_configs:
       - targets: ['host1.example.com:9100', 'host2.example.com:9100']
   ```
3. Reload Prometheus (lifecycle API is enabled):
   `curl -X POST http://localhost:9090/-/reload`, or restart the container.

> **Security note:** the toolkit's firewall (`03-firewall.sh`, UFW
> deny-by-default) will block 9100 from remote Prometheus. Allow it explicitly
> from the Prometheus host only, e.g.
> `sudo ufw allow from <prometheus-ip> to any port 9100 proto tcp`.
> Prometheus itself should not be exposed to the internet unauthenticated.

## How it complements `health-monitor.sh`

The shell health monitor (`scripts/08-health-monitor.sh`, systemd timer every
15 min) is a lightweight, dependency-free **local** check: it logs alerts to
`logs/health-monitor.log` and via `logger`. This stack adds what the shell
script cannot:

- **History & trend** (15-day TSDB retention) instead of point-in-time checks.
- **Dashboards** for visualisation.
- **Push notifications** via Alertmanager (email/Slack/webhook).
- **Multiple hosts** from one Prometheus.

They are complementary, not redundant: keep the shell monitor as the
zero-dependency last resort (it works even if Docker is down), and use this
stack for observability, trending and routing.

## Verification

```bash
# JSON is valid
python3 -c "import json;json.load(open('observability/grafana/dashboards/node-overview.json'))"

# All YAML parses
python3 -c "import yaml,glob;[yaml.safe_load(open(f)) for f in glob.glob('observability/**/*.yml',recursive=True)]"

# Compose file is valid (requires docker compose)
docker compose -f observability/docker-compose.yml config
```

## Notes

- Metric and Grafana state live in named Docker volumes
  (`prometheus_data`, `alertmanager_data`, `grafana_data`). To reset everything:
  `docker compose -f observability/docker-compose.yml down -v`.
- Never commit a real `.env` or real credentials. Consider adding `observability/.env`
  to your `.gitignore`; only `.env.example` (with placeholder values) is tracked.
