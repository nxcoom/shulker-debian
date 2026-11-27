#!/bin/bash
# vbox 部署第二步: 环境变量 + 启动模式 + 启动 (镜像切换后运行)
export KEY="shulker_ds_992c3ee2e6904d65efc4cc1a8eba8e556680b2b3559bdde5c29ee5ccc21b2080"
BASE="https://shulker.in/api/devspace-v1.0"

# 平台环境变量 (来自 /root/.zcode/Workspace/环境变量.txt; token 支持整串)
TUNNEL_TOKEN='cloudflared.exe service install eyJhIjoiMjBiMmJiODVmMjRhZWVmNTdjYjc1ODUyYzMyOWU4ZTkiLCJ0IjoiYmQ3NDA4ZjQtMWFmNC00MzhjLTk5ZGUtNjJhMjUyYzU4YTk2IiwicyI6Ik5HVmpZakJqTW1RdE1qVTRNaTAwTURCa0xUazJNVE10TkdJd09UTXlabVpsTXpneCJ9'
SSH_PUBLIC_KEY='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBbOngF8zJjVVvAlDWjZnGE83jXrt3aDviPCqIIE5Ju6'

echo "=== env_set ==="
python3 - "$BASE" "$KEY" <<'PY'
import json, sys, urllib.request
base, key = sys.argv[1], sys.argv[2]
tun = 'cloudflared.exe service install eyJhIjoiMjBiMmJiODVmMjRhZWVmNTdjYjc1ODUyYzMyOWU4ZTkiLCJ0IjoiYmQ3NDA4ZjQtMWFmNC00MzhjLTk5ZGUtNjJhMjUyYzU4YTk2IiwicyI6Ik5HVmpZakJqTW1RdE1qVTRNaTAwTURCa0xUazJNVE10TkdJd09UTXlabVpsTXpneCJ9'
pub = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBbOngF8zJjVVvAlDWjZnGE83jXrt3aDviPCqIIE5Ju6'
payload = {
  "server_name": "vbox",
  "variables": [
    {"key": "TUNNEL_TOKEN",     "value": tun},
    {"key": "SSH_PORT",         "value": "2222"},
    {"key": "SSH_PUBLIC_KEY",   "value": pub},
    {"key": "RPXY_PORT",        "value": "8000"},
    {"key": "RPXY_ENABLED",     "value": "1"},
    {"key": "ACC_PUBLIC_HOST",  "value": "in.shulker.in"},
    {"key": "ACC_PUBLIC_PORT",  "value": "8057"},
  ],
}
req = urllib.request.Request(
    f"{base}?action=env_set&server_name=vbox",
    data=json.dumps(payload).encode(),
    headers={"X-API-Key": key, "Content-Type": "application/json"},
    method="POST")
print(urllib.request.urlopen(req).read().decode()[:600])
PY

echo "=== startup_get ==="
curl -sL "$BASE?action=startup_get&server_name=vbox" -H "X-API-Key: $KEY" | head -c 300; echo

echo "=== start ==="
curl -sL -X POST "$BASE?action=start&server_name=vbox" -H "X-API-Key: $KEY" | head -c 400; echo

echo "=== env_list ==="
sleep 3
curl -sL "$BASE?action=env_list&server_name=vbox" -H "X-API-Key: $KEY" | python3 -c "
import json,sys
d=json.load(sys.stdin)['data']
print('count:', d['count'])
for v in d['variables']: print(' ', v['key'], '=', (v['value'][:40]+'...') if len(v['value'])>40 else v['value'])"
