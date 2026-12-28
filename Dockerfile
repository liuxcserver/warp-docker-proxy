FROM debian:13.4

# ---- 基础依赖：仅保留 WARP / gost / supervisor 真正会用到的 ----
RUN apt update && apt install -y \
        curl \
        nftables \
        gnupg \
        supervisor \
    && rm -rf /var/lib/apt/lists/*

# ---- 安装 gost（纯静态 Go 二进制，改用 curl，无需 wget）----
ARG GOST_VERSION=3.3.3
ARG TARGETARCH
RUN curl -fsSL -o /tmp/gost.tar.gz \
        "https://github.com/go-gost/gost/releases/download/v${GOST_VERSION}/gost_${GOST_VERSION}_linux_${TARGETARCH}.tar.gz" \
    && tar -zxf /tmp/gost.tar.gz -C /usr/local/bin/ \
    && chmod +x /usr/local/bin/gost \
    && rm -f /tmp/gost.tar.gz

# ---- 安装 cloudflare-warp ----
# 用 /etc/os-release 的 VERSION_CODENAME 取代 lsb-release
RUN . /etc/os-release && \
    curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg \
        | gpg --yes --dearmor --output /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ ${VERSION_CODENAME} main" \
        > /etc/apt/sources.list.d/cloudflare-client.list && \
    apt update && apt install -y cloudflare-warp && \
    rm -rf /var/lib/apt/lists/*

# ---- WARP 注册用的非 root 用户 ----
RUN useradd -m -s /bin/bash -u 1001 cloudflare

# ---- 以 cloudflare 用户执行 WARP 命令的包装脚本
RUN printf '#!/bin/bash\nexec su -c "$*" cloudflare\n' \
        > /usr/local/bin/run-as-cloudflare \
    && chmod +x /usr/local/bin/run-as-cloudflare

# ---- 配置脚本 ----
COPY warp-setup.sh /usr/local/bin/warp-setup.sh
COPY gost-setup.sh /usr/local/bin/gost-setup.sh
COPY clean-logs.sh /usr/local/bin/clean-logs.sh
RUN chmod +x /usr/local/bin/warp-setup.sh \
             /usr/local/bin/gost-setup.sh \
             /usr/local/bin/clean-logs.sh

COPY supervisord.conf /etc/supervisord.conf
RUN mkdir -p /var/log/supervisor

# ---- SOCKS5 / HTTP 代理端口 ----
EXPOSE 1080

CMD ["/usr/bin/supervisord", "-c", "/etc/supervisord.conf"]
