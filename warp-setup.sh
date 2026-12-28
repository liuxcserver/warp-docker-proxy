#!/bin/bash
set -uo pipefail          # 注意：去掉 set -e。CLI 临时失败不该把整个容器带崩

WARP() { run-as-cloudflare warp-cli --accept-tos "$@"; }

echo "[warp] waiting for daemon"
sleep 10

# ---- 2. 用 status 判断是否已注册 ----
STATE=$(WARP status 2>&1 || true)
echo "[warp] current: $(echo "$STATE" | tr '\n' ' ')"

if [[ "$STATE" == *"Registration Missing"* ]]; then
    # registry warp (free/zero trust)
    if [ -z "$WARP_TOKEN" ]; then
        # 注册 free 账号
        echo "registration free"
        run-as-cloudflare warp-cli --accept-tos registration new
        if [ -n "$WARP_LICENSE" ]; then
          echo "set WARP License..."
          run-as-cloudflare warp-cli registration license "$WARP_LICENSE"
        fi
    else
        # 注册 zero trust 账户
        echo "registration zero trust"
        run-as-cloudflare warp-cli --accept-tos registration token "$WARP_TOKEN"
    fi
else
    echo "[warp] registration already exists, skip"
fi

# ---- 3. 模式（warp 连接）----
WARP connect

# ---- 5. 常驻监控 + 指数退避（上限 30s）----
FAIL=0
while sleep 30; do
    if [[ "$(WARP status 2>/dev/null || echo unavailable)" != *"Connected"* ]] || ! warp_online; then
        FAIL=$((FAIL + 1))
        BACKOFF=$(( FAIL * 5 )); [ "$BACKOFF" -gt 30 ] && BACKOFF=30
        echo "[warp] connection lost, reconnect #$FAIL in ${BACKOFF}s"
        sleep "$BACKOFF"
        WARP connect >/dev/null 2>&1 || true
    else
        FAIL=0
    fi
done
