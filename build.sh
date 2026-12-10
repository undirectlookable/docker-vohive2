#!/usr/bin/env bash
# 通过 tailcat 获取二进制并构建 vohive2 的 amd64 / arm64 镜像。
#
# 用法:
#   ./build.sh <tailcat-address>            # 构建并加载到本地
#   ./build.sh <tailcat-address> --push     # 构建多架构镜像并推送到 $IMAGE
#
# 推送时需设置 IMAGE（可选 EXTRA_IMAGE）：
#   IMAGE=ghcr.io/<owner>/vohive2 \
#   EXTRA_IMAGE=ghcr.io/<owner>/<repo> \
#     ./build.sh <tailcat-address> --push
#
# 二进制只通过 tailcat 获取，构建上下文是临时目录。
set -euo pipefail
cd "$(dirname "$0")"

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

ADDR=""
PUSH=0
for arg in "$@"; do
  case "$arg" in
    --push) PUSH=1 ;;
    -h|--help)
      sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    -*)
      die "未知参数: $arg"
      ;;
    *)
      [[ -z "$ADDR" ]] || die "只能提供一个 tailcat 地址"
      ADDR="$arg"
      ;;
  esac
done

[[ -n "$ADDR" ]] || die "用法: $0 <tailcat-address> [--push]"

command -v docker >/dev/null 2>&1 || die "未找到 docker"
docker buildx version >/dev/null 2>&1 || die "需要 docker buildx"
[[ -x scripts/fetch-binaries.sh ]] || die "缺少 scripts/fetch-binaries.sh"
[[ -f Dockerfile ]] || die "缺少 Dockerfile"

# 临时构建上下文：只包含 Dockerfile 和本次通过 tailcat 下载的二进制。
CONTEXT="$(mktemp -d)"
trap 'rm -rf "$CONTEXT"' EXIT
cp Dockerfile "$CONTEXT/Dockerfile"
mkdir -p "$CONTEXT/binaries"

FETCH_LOG="$CONTEXT/fetch.log"
echo "==> 通过 tailcat 获取二进制"
scripts/fetch-binaries.sh "$ADDR" "$CONTEXT/binaries" | tee "$FETCH_LOG"
VERSION="$(sed -n 's/^VERSION=//p' "$FETCH_LOG" | tail -n1)"
rm -f "$FETCH_LOG"
[[ -n "$VERSION" ]] || die "无法从下载结果中获取版本号"
echo "==> 版本: $VERSION"

if [[ "$PUSH" -eq 1 ]]; then
  [[ -n "${IMAGE:-}" ]] || die "使用 --push 时必须设置 IMAGE，例如 IMAGE=ghcr.io/<owner>/vohive2"

  # 多平台推送需要 docker-container 类型的 builder；没有则自动创建。
  BUILDER="${BUILDX_BUILDER:-vohive2-builder}"
  if docker buildx inspect "$BUILDER" >/dev/null 2>&1; then
    docker buildx inspect "$BUILDER" --bootstrap >/dev/null
  else
    echo "==> 创建多平台 builder: $BUILDER"
    docker buildx create --name "$BUILDER" --driver docker-container --bootstrap >/dev/null
  fi

  tags=(--tag "$IMAGE:$VERSION" --tag "$IMAGE:latest")
  if [[ -n "${EXTRA_IMAGE:-}" ]]; then
    tags+=(--tag "$EXTRA_IMAGE:$VERSION")
  fi

  docker buildx build \
    --builder "$BUILDER" \
    --platform linux/amd64,linux/arm64 \
    --build-arg "VERSION=$VERSION" \
    "${tags[@]}" \
    --push \
    "$CONTEXT"
  echo "==> 已推送 $IMAGE:$VERSION"
  exit 0
fi

for arch in amd64 arm64; do
  echo "==> 构建 linux/$arch"
  docker buildx build \
    --platform "linux/$arch" \
    --build-arg "VERSION=$VERSION" \
    --tag "vohive2:$VERSION-$arch" \
    --load \
    "$CONTEXT"
done

# 将本机架构的镜像额外标记为 vohive2:<version>
case "$(uname -m)" in
  arm64|aarch64) HOST_ARCH=arm64 ;;
  x86_64|amd64) HOST_ARCH=amd64 ;;
  *) HOST_ARCH="" ;;
esac
if [[ -n "$HOST_ARCH" ]]; then
  docker tag "vohive2:$VERSION-$HOST_ARCH" "vohive2:$VERSION"
  echo "==> 已加载: vohive2:$VERSION-$HOST_ARCH (本机架构) 和 vohive2:$VERSION"
fi

echo "==> 完成。镜像: vohive2:$VERSION-amd64, vohive2:$VERSION-arm64"
