# shulker-debian — shulker.in DevSpace 的 Debian 运行镜像

Debian (trixie) 镜像，专为 [shulker.in DevSpace](https://shulker.in) 免费容器设计：

- **init = supervisord (PID1)** — 守护 sshd / tunc / rpxy-l4 / 用户注册程序，
  崩溃退避拉起、日志轮转、优雅停止；`supervisorctl` 原生可用
- **acc 管理台** — 纯交互菜单 + CLI（一切操作经 supervisorctl / 配置文件），
  功能参考 sue (Supervisor 管理助手)：进程启停/日志/清空、program 增删改参数、
  reload、supervisord 管理
- **集成平台两个一键脚本（已做 init 兼容）**
  - `sshx` — SSH 一键配置：`/etc/init.d/sshd` 垫片使其判定为 SysV 系统，
    服务操作经 supervisorctl（不会再拉起游离 sshd）
  - `tunc` — Cloudflare Tunnel：管理器注入 supervisord 兼容层，
    start/stop/restart/status/log 全部委托 supervisorctl
- **rust-rpxy-l4 分流** — 平台只开放一个端口，rpxy-l4 在该端口做 L4 协议嗅探，
  SSH / TLS(SNI/ALPN) / HTTP / SOCKS5 / QUIC / WireGuard 同端口共存

```
容器内 (supervisord = PID1, 程序: sshd / tunc / rpxy-l4 / <用户程序>)
        │
平台端口映射(容器 8000 → 宿主 8057)
        │
   rpxy-l4 :8000 ──┬─ SSH 握手 ─────────→ 127.0.0.1:2222 (sshd)
   (协议嗅探分流)   ├─ TLS ClientHello ──→ 按 SNI/ALPN 路由
                   ├─ HTTP 请求行 ──────→ 后端
                   └─ 其余 ─────────────→ 丢弃(协议净化)

  tunc (cloudflared) ──→ Cloudflare 边缘 (入口在 CF 侧配置, 免开端口)
  acc = 管理菜单 (supervisorctl) · boot.sh = bootstrap + exec supervisord
```

## 部署（DevSpace API）

```bash
KEY="shulker_ds_xxx"
BASE="https://shulker.in/api/devspace-v1.0"

# 1) 换镜像 (reinstall 会清空文件与环境变量)
curl -X POST "$BASE?action=reinstall" -H "X-API-Key: $KEY" -H "Content-Type: application/json" \
  -d '{"server_name":"vbox","confirm":"vbox","image":"ghcr.io/nxcoom/shulker-debian:latest"}'

# 2) 环境变量
curl -X POST "$BASE?action=env_set" -H "X-API-Key: $KEY" -H "Content-Type: application/json" \
  -d '{"server_name":"vbox","variables":[
        {"key":"TUNNEL_TOKEN","value":"eyJhIjoi..."},
        {"key":"SSH_PORT","value":"2222"},
        {"key":"SSH_PUBLIC_KEY","value":"ssh-ed25519 AAAA..."},
        {"key":"RPXY_PORT","value":"8000"},
        {"key":"RPXY_ENABLED","value":"1"},
        {"key":"ACC_PUBLIC_HOST","value":"in.shulker.in"},
        {"key":"ACC_PUBLIC_PORT","value":"8057"}]}'

# 3) 启动
curl -X POST "$BASE?action=start&server_name=vbox" -H "X-API-Key: $KEY"
```

`TUNNEL_TOKEN` 支持整串 `cloudflared.exe service install eyJ...`，镜像会自动截取真正的 token。

## 环境变量

| 变量 | 默认 | 说明 |
|---|---|---|
| `TUNNEL_TOKEN` | — | Cloudflare Tunnel Token（首次开机播种） |
| `SSH_PORT` | `2222` | sshd 端口（分流模式下仅监听 127.0.0.1） |
| `SSH_PUBLIC_KEY` | — | 注入 root 的 SSH 公钥 |
| `RPXY_PORT` | `8000` | rpxy-l4 监听端口 = 平台映射的容器端口 |
| `RPXY_ENABLED` | `1` | 启用分流；`0` 时 sshd 直接接管公网端口 |
| `ACC_PUBLIC_HOST` | `in.shulker.in` | 展示用公网主机 |
| `ACC_PUBLIC_PORT` | — | 展示用宿主端口（如 `8057`） |

环境变量只在**首次开机或取值变化**时播种到 `/etc/acc/config`；之后以 `acc` 运行期修改为准。

## acc 命令

SSH 登录后直接敲 `acc` 进菜单；命令行模式：

```
acc status                     服务总览
acc start|stop|restart <服务>  sshd / tunc / rpxy-l4 / 已注册程序 / all
acc add <名> <CMD...>          注册程序 (菜单 9 可设完整参数)
acc del|rm <名>                删除注册程序
acc enable|disable <名>        开机自启开关
acc log <名> / follow <名> / clear-log <名>
acc reload                     应用 supervisord 配置变更 (reread+update)
acc port <端口>                改 sshd 端口
acc key-add|key-list|key-del|key-reset
acc hostkey-reset              重新生成 host key
acc token [TOKEN]              更换隧道 Token
acc rpxy on|off|add|del|conf   分流管理 (acc rpxy 看总览)
acc tunnel / acc ssh           打开 tunc / sshx 完整菜单
acc connection / info          连接信息 / 系统信息
acc update [force]             刷新 sshx / tunc 安装脚本 / rpxy
```

## 构建镜像

```bash
docker build -t ghcr.io/nxcoom/shulker-debian:latest .
docker push ghcr.io/nxcoom/shulker-debian:latest
```

- 构建期即装好 cloudflared 与 rpxy-l4（R2 源优先、GitHub 回退），开机零下载
- SSH host key 不进镜像（首次开机生成），避免公开镜像共享私钥
