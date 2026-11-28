#!/bin/sh
# ============================================================================
#  patch-tunc-supervisor.sh — 给 tunc 管理器注入 supervisord 兼容层
#  用法: patch-tunc-supervisor.sh /usr/local/bin/tunc
#
#  tunc 安装器在无 init 容器里(none 模式)用 nohup+pidfile 自管生命周期,
#  会和 supervisord 管理的 tunc 服务打架(双实例/停不掉)。
#  本补丁在管理器定义完原始函数之后、使用之前, 追加同名函数覆盖:
#    is_running / svc_start / svc_stop / svc_restart → 委托 supervisorctl
#    log_tail / log_follow → 指向 supervisord 的日志文件
#  幂等: 已打过补丁直接跳过; 找不到锚点则报错(上游脚本结构变了)。
# ============================================================================
MGR="$1"
[ -f "$MGR" ] || { echo "usage: $0 <tunc-manager-path>"; exit 1; }
grep -q "sup_is_active" "$MGR" && exit 0          # 已打过
grep -q "^# ---- Token ----$" "$MGR" || { echo "anchor missing"; exit 2; }

BLOCK=$(mktemp /tmp/patch-block.XXXXXX)
cat > "$BLOCK" <<'EOF'
# ==== supervisord 兼容层 (acc 镜像注入) ====
sup_is_active() { command -v supervisorctl >/dev/null 2>&1 && supervisorctl status "$SVC" 2>/dev/null | grep -q RUNNING; }
sup_log_file() { [ -f /var/log/acc/tunc.log ] && printf /var/log/acc/tunc.log || printf '%s' "$LOG_FILE"; }
is_running() { init_detect; case "$INIT" in systemd) systemctl is-active --quiet "$SVC" 2>/dev/null ;; openrc) rc-service "$SVC" status >/dev/null 2>&1 ;; *) sup_is_active ;; esac; }
svc_start() { init_detect; case "$INIT" in systemd) systemctl start "$SVC" ;; openrc) rc-service "$SVC" start ;; *) if sup_is_active; then warn "已在运行"; return 0; fi; [ -s "$TOKEN_FILE" ] || die "未设置 Token, 请先运行: tunc token"; supervisorctl start "$SVC" && ok "已启动 (supervisord)" ;; esac; }
svc_stop() { init_detect; case "$INIT" in systemd) systemctl stop "$SVC" ;; openrc) rc-service "$SVC" stop ;; *) supervisorctl stop "$SVC" 2>/dev/null; rm -f "$PID_FILE"; ok "已停止" ;; esac; }
svc_restart() { init_detect; case "$INIT" in systemd) systemctl restart "$SVC" ;; openrc) rc-service "$SVC" restart ;; *) supervisorctl restart "$SVC" ;; esac; }
log_tail() { n="${1:-50}"; f=$(sup_log_file); [ -f "$f" ] || { warn "日志文件不存在: $f"; return 0; }; tail -n "$n" "$f"; }
log_follow() { f=$(sup_log_file); echo "实时日志 (Ctrl+C 退出)"; hr; [ -f "$f" ] && tail -n 30 -f "$f"; return 0; }
# ==== 兼容层结束 ====
EOF

awk -v blk="$BLOCK" '
BEGIN { while ((getline line < blk) > 0) B[++n] = line; close(blk) }
/^# ---- Token ----$/ && !done { for (i = 1; i <= n; i++) print B[i]; done = 1 }
{ print }
' "$MGR" > "$MGR.new.$$" \
 && chmod --reference="$MGR" "$MGR.new.$$" 2>/dev/null || chmod 755 "$MGR.new.$$" \
 && mv "$MGR.new.$$" "$MGR"
rm -f "$BLOCK"
sh -n "$MGR" 2>/dev/null || { echo "patched file failed syntax check"; exit 3; }
[ -x "$MGR" ] || chmod 755 "$MGR"
exit 0
