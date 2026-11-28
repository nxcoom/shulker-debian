# ============================================================================
#  shulker DevSpace · Debian 运行镜像 v2 (supervisord init)
#
#  init = supervisord (PID1): 守护 sshd / tunc / rpxy-l4 / 用户注册程序
#  acc  = 管理菜单 + CLI (经 supervisorctl 操作一切)
#
#  集成脚本兼容:
#    sshx  → /etc/init.d/sshd 垫片让 sshx 判定为 SysV 系统, 服务操作走 supervisorctl
#    tunc  → 管理器被注入 supervisord 兼容层 (服务生命周期委托 supervisorctl)
#
#  平台侧用法 (DevSpace):
#    image       : ghcr.io/nxcoom/shulker-debian:latest
#    startup     : default (CMD = boot.sh → bootstrap + supervisord)
#    端口映射    : 容器 8000/tcp (rpxy-l4 监听)
#    环境变量    : TUNNEL_TOKEN / SSH_PORT / SSH_PUBLIC_KEY /
#                  RPXY_PORT / RPXY_ENABLED / ACC_PUBLIC_HOST / ACC_PUBLIC_PORT
#
#  构建: docker build -t ghcr.io/nxcoom/shulker-debian:latest .
# ============================================================================
FROM debian:trixie-slim

ARG SSHPX_URL=https://sb.vir.kdns.fr/sh/ssh.sh
ARG TUNC_URL=https://tun.uvn.kdns.fr/tunc.sh
ARG RPXY_VER=0.2.5
ARG RPXY_R2=https://aclclouds.vuvu.kdns.fr/acc/rpxy
ARG RPXY_GH=https://github.com/junkurihara/rust-rpxy-l4/releases/download

ENV SSH_PORT=2222 \
    RPXY_PORT=8000 \
    RPXY_ENABLED=1 \
    ACC_PUBLIC_HOST=in.shulker.in \
    SSHX_URL=https://sb.vir.kdns.fr/sh/ssh.sh \
    TUNC_URL=https://tun.uvn.kdns.fr/tunc.sh \
    DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        bash supervisor openssh-server curl ca-certificates procps iproute2 tar gzip \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /run/sshd /etc/acc /var/log/acc /var/log/supervisor /usr/local/sbin

# ---- sshx (平台集成脚本: SSH 一键配置, 注册为 sshx 命令) --------------------
ADD $SSHPX_URL /usr/local/bin/sshx
RUN chmod 755 /usr/local/bin/sshx && bash -n /usr/local/bin/sshx

# ---- tunc (平台集成脚本: cloudflared tunnel; 构建期安装二进制+管理器) -------
ADD $TUNC_URL /etc/acc/tunc-install.sh
RUN chmod 755 /etc/acc/tunc-install.sh && bash -n /etc/acc/tunc-install.sh \
 && /etc/acc/tunc-install.sh --no-start \
 && test -x /usr/local/lib/tunc/tunc && test -x /usr/local/bin/tunc \
 && rm -f /var/log/tunc.log


# ---- rpxy-l4 (L4 分流; R2 直出裸二进制优先, GitHub tar.gz 回退) --------------
RUN set -e; \
    tmp=/tmp/rpxy-l4.bin; \
    if curl -fsSL --retry 2 --connect-timeout 20 -o "$tmp" "$RPXY_R2/rpxy-l4" \
       && [ "$(od -An -tx1 -N4 "$tmp" | tr -d ' \n')" = "7f454c46" ]; then \
        echo "rpxy-l4: from R2"; \
    else \
        echo "rpxy-l4: fallback to GitHub $RPXY_VER"; \
        case "$(dpkg --print-architecture)" in \
            arm64) triple=aarch64-unknown-linux-musl; sub=/arm64 ;; \
            *)     triple=x86_64-unknown-linux-musl;  sub= ;; \
        esac; \
        curl -fsSL --retry 2 --connect-timeout 20 -o /tmp/rpxy.tgz \
             "$RPXY_GH/$RPXY_VER/rpxy-l4-$triple.tar.gz" \
             || curl -fsSL --retry 2 --connect-timeout 20 -o /tmp/rpxy.tgz \
             "$RPXY_R2${sub}/rpxy-l4"; \
        mkdir -p /tmp/rpxyx && tar -xzf /tmp/rpxy.tgz -C /tmp/rpxyx; \
        find /tmp/rpxyx -type f -name 'rpxy-l4*' -exec cp {} "$tmp" \; ; \
        rm -rf /tmp/rpxyx /tmp/rpxy.tgz; \
        [ "$(od -An -tx1 -N4 "$tmp" | tr -d ' \n')" = "7f454c46" ]; \
    fi; \
    install -m 755 "$tmp" /usr/local/bin/rpxy-l4; rm -f "$tmp"; \
    echo "$RPXY_VER" > /etc/acc/rpxy.version

# ---- acc 管理台 + boot + supervisord 服务定义 + sshd 垫片 --------------------
COPY rootfs/ /
RUN chmod 755 /usr/local/bin/acc /usr/local/bin/boot.sh /usr/local/bin/tunc-run \
              /usr/local/sbin/patch-tunc-supervisor.sh /etc/init.d/sshd \
 && bash -n /usr/local/bin/acc && sh -n /usr/local/bin/boot.sh && sh -n /etc/init.d/sshd \
 && chmod 644 /etc/motd /etc/supervisor/conf.d/acc.conf \
 && command -v service >/dev/null

# ---- tunc 管理器打 supervisord 兼容补丁 (COPY 之后才有补丁脚本) --------------
RUN test -x /usr/local/lib/tunc/tunc && test -x /usr/local/bin/tunc \
 && /usr/local/sbin/patch-tunc-supervisor.sh /usr/local/bin/tunc \
 && sh -n /usr/local/bin/tunc

# 不在构建期生成 SSH host key —— 避免镜像公开后所有实例共享同一私钥;
# 首次开机由 acc bootstrap 自动 ssh-keygen -A 生成。

EXPOSE 8000 2222
HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
  CMD supervisorctl status sshd 2>/dev/null | grep -q RUNNING || exit 1

WORKDIR /root
CMD ["/usr/local/bin/boot.sh"]
