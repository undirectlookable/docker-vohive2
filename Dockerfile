# syntax=docker/dockerfile:1

FROM debian:stable-slim

# 让 GitHub Packages 将 vohive2 包关联到本仓库
LABEL org.opencontainers.image.source="https://github.com/undirectlookable/docker-vohive2"

# VERSION 由构建参数传入（x.y.z），TARGETARCH 由 BuildKit 按目标平台自动注入。
ARG VERSION=2.1.0
ARG TARGETARCH

# ca-certificates：程序会通过 HTTPS 拉取 MCC/MNC 等数据
# tzdata：支持 TZ 环境变量与本地时区
RUN set -eux; \
    apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates \
        tzdata; \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

# 构建上下文由 build.sh 临时生成，binary 位于上下文内的 binaries/ 目录。
# 文件名只要求同时包含 <架构> 和 <x.y.z 版本号>
RUN --mount=type=bind,source=binaries,target=/mnt/binaries,ro \
    set -eux; \
    matches="$(find /mnt/binaries -maxdepth 1 -type f -name "*${TARGETARCH}*" -name "*${VERSION}*")"; \
    count="$(printf '%s\n' "$matches" | sed '/^$/d' | wc -l)"; \
    [ "$count" -eq 1 ] || { \
        echo "expected exactly 1 binary for ${TARGETARCH}/${VERSION}, found ${count}:" >&2; \
        printf '%s\n' "$matches" >&2; \
        exit 1; \
    }; \
    cp "$matches" /usr/local/bin/vohive; \
    chmod 0755 /usr/local/bin/vohive

# 程序默认在 $PWD/config 下创建配置、数据库、日志和自签名 TLS 证书
EXPOSE 7575

# 程序处理 SIGINT 做优雅关闭，Docker stop 默认发送 SIGTERM，这里改为 SIGINT
STOPSIGNAL SIGINT

ENTRYPOINT ["/usr/local/bin/vohive"]
