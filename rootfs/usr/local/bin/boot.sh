#!/bin/sh
# ============================================================================
#  boot.sh — 容器入口 (CMD)
#  1) acc bootstrap: 环境播种 + sshd 配置 + host key + 路由 (幂等, 快速)
#  2) exec supervisord 作为 PID1 (init: 守护 sshd/tunc/rpxy-l4/用户程序)
# ============================================================================
mkdir -p /run/sshd /var/log/acc /var/log/supervisor /etc/acc 2>/dev/null
chmod 755 /run/sshd 2>/dev/null

/usr/local/bin/acc bootstrap || true

exec /usr/bin/supervisord -n -c /etc/supervisor/supervisord.conf
