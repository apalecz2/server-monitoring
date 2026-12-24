#!/bin/bash
# Host-side setup: audit rules, readable audit log, Docker events, disk health.
# Run with sudo. Safe to run again.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run with sudo" >&2; exit 1; }
cd "$(dirname "$0")"

apt-get update -q
apt-get install -y auditd laurel smartmontools

install -m 640 laurel.toml /etc/laurel/config.toml

rules=/etc/audit/rules.d/50-monitoring.rules
install -m 640 audit.rules "$rules"
for home in /root /home/*; do
  if [ -d "$home/.ssh" ]; then echo "-w $home/.ssh -p wa -k keyfile" >> "$rules"; fi
done

# journald keeps its own copy of every audit record; auditd has them already.
systemctl mask --now systemd-journald-audit.socket
systemctl restart systemd-journald

systemctl enable auditd
systemctl restart auditd
augenrules --load

install -m 644 docker-events.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable docker-events smartmontools
systemctl restart docker-events smartmontools

sleep 2
auditctl -l | grep -q 'key=cmd' || { echo "FAILED: audit rules not loaded" >&2; exit 1; }
[ -s /var/log/laurel/audit.log ] || { echo "FAILED: laurel is not writing /var/log/laurel/audit.log" >&2; exit 1; }
systemctl is-active auditd docker-events smartmontools
echo "Host setup OK"
