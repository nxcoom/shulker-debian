#!/bin/bash
# vbox 部署辅助 — 镜像/环境变量/启动 (DevSpace API)
# 注意: 本平台的 POST body(JSON/form) 解析不可靠, 参数一律放 query string。
#       大 JSON(变量多时)用 URL 编码后的 variables 对象放 query。
export KEY="shulker_ds_992c3ee2e6904d65efc4cc1a8eba8e556680b2b3559bdde5c29ee5ccc21b2080"
BASE="https://shulker.in/api/devspace-v1.0"

qenc() { python3 -c "import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1]))" "$1"; }

# 平台环境变量 (来自 环境变量.txt; TUNNEL_TOKEN 支持整串 service install 前缀)
set_env() { # set_env <key> <value>
  local vjson; vjson=$(python3 -c "import json,sys;print(json.dumps({sys.argv[1]:sys.argv[2]}))" "$1" "$2")
  curl -sL -X POST "$BASE?action=env_set&server_name=vbox&variables=$(qenc "$vjson")" -H "X-API-Key: $KEY" | head -c 160; echo
}

case "$1" in
  image)  # 换镜像: 面板 DevSpace 页 NEW DEVSPACE 向导选 Custom image (API reinstall 不支持 image 参数)
    echo "面板: https://shulker.in/panel/dashboard/server/v6-services/collab/?id=5473"
    echo "向导 Custom image → ghcr.io/nxcoom/shulker-debian:latest" ;;
  env)
    set_env TUNNEL_TOKEN 'cloudflared.exe service install eyJhIjoiMjBiMmJiODVmMjRhZWVmNTdjYjc1ODUyYzMyOWU4ZTkiLCJ0IjoiYmQ3NDA4ZjQtMWFmNC00MzhjLTk5ZGUtNjJhMjUyYzU4YTk2IiwicyI6Ik5HVmpZakJqTW1RdE1qVTRNaTAwTURCa0xUazJNVE10TkdJd09UTXlabVpsTXpneCJ9'
    set_env SSH_PORT '2222'
    set_env SSH_PUBLIC_KEY 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBbOngF8zJjVVvAlDWjZnGE83jXrt3aDviPCqIIE5Ju6'
    set_env RPXY_PORT '8000'
    set_env RPXY_ENABLED '1'
    set_env ACC_PUBLIC_HOST 'in.shulker.in'
    set_env ACC_PUBLIC_PORT '8057'
    echo "== env_list =="
    curl -sL "$BASE?action=env_list&server_name=vbox" -H "X-API-Key: $KEY" \
      | python3 -c "import json,sys;[print(' ',v['key'],'=',v['value'][:40]) for v in sorted(json.load(sys.stdin)['data']['variables'],key=lambda x:x['key'])]" ;;
  update)  # 更新容器内 acc (从 GitHub raw)
    curl -sL -X POST "$BASE?action=exec&server_name=vbox" -H "X-API-Key: $KEY" \
      --data-urlencode "cmd=curl -fsSL https://raw.githubusercontent.com/nxcoom/shulker-debian/main/rootfs/usr/local/bin/acc -o /usr/local/bin/acc.new && bash -n /usr/local/bin/acc.new && chmod 755 /usr/local/bin/acc.new && mv -f /usr/local/bin/acc.new /usr/local/bin/acc && acc bootstrap" \
      -G 2>/dev/null | head -c 200; echo
    echo "(若 exec body 不生效, 用: ./deploy-env.sh qexec '命令')" ;;
  qexec)  # query 方式 exec
    curl -sL -X POST "$BASE?action=exec&server_name=vbox&cmd=$(qenc "$2")" -H "X-API-Key: $KEY" \
      | python3 -c "import json,sys;d=json.load(sys.stdin);print(d.get('data',{}).get('output','') or json.dumps(d)[:200])" ;;
  restart) curl -sL -X POST "$BASE?action=restart&server_name=vbox" -H "X-API-Key: $KEY" | head -c 120; echo ;;
  start)   curl -sL -X POST "$BASE?action=start&server_name=vbox" -H "X-API-Key: $KEY" | head -c 120; echo ;;
  status)  curl -sL -X POST "$BASE?action=exec&server_name=vbox&cmd=acc%20status" -H "X-API-Key: $KEY" \
      | python3 -c "import json,sys;print(json.load(sys.stdin).get('data',{}).get('output','?'))" ;;
  logs)    curl -sL "$BASE?action=logs&server_name=vbox&lines=40" -H "X-API-Key: $KEY" \
      | python3 -c "import json,sys;d=json.load(sys.stdin).get('data');print((d.get('logs') if isinstance(d,dict) else d) or '')" ;;
  *) echo "用法: $0 image|env|update|qexec <cmd>|restart|start|status|logs" ;;
esac
