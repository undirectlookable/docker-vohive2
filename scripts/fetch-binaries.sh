#!/usr/bin/env bash
# 通过 tailcat 从 `tailcat serve files` 提供的地址下载并校验二进制文件。
#
# 用法: scripts/fetch-binaries.sh <tailcat-address> [dest-dir]
# 输出: 下载的二进制位于 dest-dir（默认 binaries/），版本号同时写入
#       stdout 和 $GITHUB_OUTPUT（若存在）。
set -euo pipefail

ADDR="${1:-}"
DEST="${2:-binaries}"

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

log() {
  printf '==> %s\n' "$*"
}

[[ -n "$ADDR" ]] || die "用法: $0 <tailcat-address> [dest-dir]"
command -v tailcat >/dev/null 2>&1 || die "未找到 tailcat 命令"
command -v scp >/dev/null 2>&1 || die "未找到 scp 命令（tailcat cp 需要 openssh-client）"

# 地址是凭据，避免在日志中完整泄露
if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  echo "::add-mask::$ADDR"
fi

mkdir -p "$DEST"

log "列取远端文件"
LISTING="$(tailcat ls "$ADDR")" || die "无法连接 tailcat 地址或列取文件失败"

# 提取以 vohive2 开头的候选文件。架构和版本号从文件名中识别，
# musl、upx、commit id、分隔符等字样都不参与匹配。
FILES=()
while IFS= read -r name; do
  [[ -n "$name" ]] && FILES+=("$name")
done < <(
  printf '%s\n' "$LISTING" |
    grep -oE 'vohive2[A-Za-z0-9._+-]+' |
    sort -u
)

if [[ ${#FILES[@]} -eq 0 ]]; then
  printf '%s\n' "$LISTING" >&2
  die "地址中没有找到 vohive2* 文件"
fi

declare -a VALID=()
declare -a ARCHES=()
VERSIONS=()

for name in "${FILES[@]}"; do
  lower="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"

  arch=""
  case "$lower" in
    *amd64*) arch=amd64 ;;
    *arm64*) arch=arm64 ;;
  esac
  if [[ -z "$arch" ]]; then
    log "忽略无法识别架构的文件: $name"
    continue
  fi

  version="$(printf '%s\n' "$name" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true)"
  if [[ -z "$version" ]]; then
    log "忽略无法识别版本号的文件: $name"
    continue
  fi

  VALID+=("$name")
  ARCHES+=("$arch")
  VERSIONS+=("$version")
done

[[ ${#VALID[@]} -gt 0 ]] ||
  die "没有找到同时包含架构（amd64/arm64）和版本号（x.y.z）的 vohive2 文件"

# 版本号必须一致
UNIQUE_VERSIONS="$(printf '%s\n' "${VERSIONS[@]}" | sort -u)"
[[ "$(printf '%s\n' "$UNIQUE_VERSIONS" | grep -c .)" -eq 1 ]] ||
  die "二进制文件版本不一致: $UNIQUE_VERSIONS"
VERSION="$UNIQUE_VERSIONS"

# 每个架构必须恰好一个文件
for wanted in amd64 arm64; do
  found=0
  for arch in "${ARCHES[@]}"; do
    [[ "$arch" == "$wanted" ]] && found=$((found + 1))
  done
  [[ $found -eq 1 ]] ||
    die "需要且仅需要一个 ${wanted} 架构的二进制文件，实际 ${found} 个"
done

log "版本: $VERSION"
log "文件: ${VALID[*]}"

file_size() {
  if stat -c %s "$1" >/dev/null 2>&1; then
    stat -c %s "$1"
  else
    stat -f %z "$1"
  fi
}

for i in "${!VALID[@]}"; do
  name="${VALID[$i]}"
  arch="${ARCHES[$i]}"
  target="$DEST/$name"

  log "下载 $name"
  rm -f "$target"
  tailcat cp "$ADDR:$name" "$target" || die "下载 $name 失败"

  [[ -f "$target" ]] || die "下载后文件不存在: $target"
  size="$(file_size "$target")"
  log "大小: $size 字节"

  # 1MB < size < 200MB
  [[ "$size" -gt $((1024 * 1024)) ]] || die "$name 体积异常（<= 1MB）"
  [[ "$size" -lt $((200 * 1024 * 1024)) ]] || die "$name 体积异常（>= 200MB）"

  desc="$(file -b "$target" || true)"
  [[ "$desc" == *ELF* ]] || die "$name 不是 ELF 文件: $desc"

  case "$arch" in
    amd64)
      [[ "$desc" == *x86-64* ]] || die "$name 架构与文件名不符: $desc"
      ;;
    arm64)
      [[ "$desc" == *aarch64* || "$desc" == *ARM* ]] || die "$name 架构与文件名不符: $desc"
      ;;
  esac

  log "校验通过: $name"
done

log "全部文件下载并校验完成，版本 $VERSION"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "version=$VERSION" >>"$GITHUB_OUTPUT"
fi
printf 'VERSION=%s\n' "$VERSION"
