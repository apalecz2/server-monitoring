#!/bin/bash
# Smoke test. Run on the server from an SSH session (the login itself feeds the audit log).
set -uo pipefail
fail=0
ok()  { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fail=1; }
prom() { curl -fsG 127.0.0.1:9090/api/v1/query --data-urlencode "query=$1"; }
loki() { curl -fsG 127.0.0.1:3100/loki/api/v1/query --data-urlencode "query=$1"; }

for c in prometheus loki grafana alloy glances; do
  [ "$(docker inspect -f '{{.State.Running}}' "monitoring-$c" 2>/dev/null)" = true ] && ok "$c running" || bad "$c not running"
done

down=$(prom 'up == 0') && [[ $down == *'"result":[]'* ]] && ok "all Prometheus targets up" || bad "Prometheus targets down: ${down:-no answer}"
for m in node_load1 node_systemd_unit_state namedprocess_namegroup_num_procs navi_loop_tick_interval_seconds_count; do
  [[ $(prom "$m") == *'"value"'* ]] && ok "metric $m" || bad "metric $m missing"
done

seen=$(prom 'container_last_seen{name!=""}')
for c in $(docker ps --format '{{.Names}}'); do
  [[ $seen == *"\"name\":\"$c\""* ]] || bad "no metrics for container $c"
done

for s in '{job="docker"}' '{job="journal"}' '{job="audit"}' '{job="journal", ident="docker-events"}'; do
  [[ $(loki "sum(count_over_time($s[24h]))") == *'"value"'* ]] && ok "logs $s" || bad "no logs in 24h for $s"
done

curl -fs 127.0.0.1:3000/api/health >/dev/null && ok "Grafana healthy" || bad "Grafana not healthy"
docker exec monitoring-grafana sh -c 'curl -fs -H "Authorization: Bearer $TELEGRAM_SERVICE_TOKEN" -H "Content-Type: application/json" -d "{\"body\":\"check.sh: test message\"}" http://telegram-service:8000/messages' >/dev/null && ok "Telegram message sent" || bad "Telegram message refused"
[ "$(curl -s -o /dev/null -w '%{http_code}' 127.0.0.1:61208/api/5/cpu)" = 401 ] && ok "Glances asks for a password" || bad "Glances is down or has no password"

exposed=$(ss -tlnH | awk '{print $4}' | grep -E ':(3000|3100|9090|12345|61208|8446|8447)$' | grep -vE '^127\.0\.0\.1:|%tailscale0:')
[ -z "$exposed" ] && ok "nothing exposed on the LAN" || bad "listening beyond loopback/tailnet: $exposed"
exit $fail
