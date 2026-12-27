# server-monitoring

Metrics, logs, an audit trail and alerts for the home server.

| Page | Address (tailnet only) | Shows |
|---|---|---|
| Grafana | `https://<server>.<tailnet>.ts.net:8446` | History, logs, audit trail, alerts |
| Glances | `https://<server>.<tailnet>.ts.net:8447` | Live processes and containers |

Alloy collects everything. It sends metrics to Prometheus (90 days) and logs to Loki
(30 days; 1 year for the audit trail). Grafana sends alerts through `telegram-service`.

## Install

Needs `navi` running first, since it creates the shared `navi` network.

1. Host setup (audit rules, Docker events, disk health): `sudo host/install.sh`
2. `cp .env.example .env` and fill it in.
3. `cp glances/glances.conf.example glances/glances.conf` and fill it in.
4. On a server that never ran navi's Prometheus and Grafana:
   `docker volume create navi_prometheus-data && docker volume create navi_grafana-data`
5. `docker compose up -d`
6. Put both pages on the tailnet:
   ```sh
   sudo tailscale serve --bg --https=8446 http://127.0.0.1:3000
   sudo tailscale serve --bg --https=8447 http://127.0.0.1:61208
   ```
7. `./check.sh` (sends a test message to Telegram)

## Update

Copy the changed files over, then `docker compose up -d`. Compose does not notice edits to
mounted files, so restart what you changed: `docker compose restart alloy` (or `grafana`,
`loki`, `prometheus`, `glances`). Re-run `sudo host/install.sh` after editing anything in `host/`,
and after adding a user or a first `.ssh` folder: until then only the folder's creation is
recorded, not changes inside it.

Dashboards and alert rules are files under `grafana/`. Edits made in the Grafana UI are not saved.

## Good to know

- **Commands are recorded with their arguments**, so a password typed on a command line is kept
  for a year. Use prompts, files or environment variables for secrets.
- **Audit records only exist on this server.** Someone with root could erase them.
- **Alloy and Glances can use the Docker socket**, which amounts to root. Keep both off the LAN.
- **A login from `::1` triggers the outside-login alert** on purpose: it can be SSH through the
  Cloudflare tunnel.
- If the server, Grafana or `telegram-service` is down, no alert is sent from here. The
  healthchecks.io ping in aiden's crontab covers that, as long as it only runs when both work:
  ```sh
  curl -fs 127.0.0.1:3000/api/health >/dev/null && docker exec monitoring-grafana curl -fs http://telegram-service:8000/healthz >/dev/null && <ping command>
  ```

## Back up and restore

Stop the container, then archive its volume, for example Grafana:

```sh
docker compose stop grafana
docker run --rm -v navi_grafana-data:/v:ro -v ~/archive:/b alpine tar czf /b/grafana.tgz -C /v .
docker compose start grafana
```

To restore, stop it again and extract the archive into the same volume.
