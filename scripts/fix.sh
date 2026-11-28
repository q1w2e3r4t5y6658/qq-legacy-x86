#!/usr/bin/env bash
# 用无 AVX 版本替换 QQ 自带的 libvips-cpp.so.42
#
# 用法:
#   ./fix.sh container <容器名> [本地 .so 路径]
#   ./fix.sh path /opt/QQ     [本地 .so 路径]
#
# 不传本地 .so 时会尝试从 Releases 下载。
set -euo pipefail

MODE="${1:-}"
TARGET="${2:-}"
LOCAL_SO="${3:-}"

ASSET_URL="https://github.com/q1w2e3r4t5y6658/qq-legacy-x86/releases/latest/download/libvips-cpp.so.42"
REL_PATH="resources/app/sharp-lib/libvips-cpp.so.42"

die() { echo "错误: $*" >&2; exit 1; }
[ -n "$MODE" ] && [ -n "$TARGET" ] || die "用法: fix.sh container|path <目标> [本地 .so]"

# 1) 准备替换文件
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
if [ -n "$LOCAL_SO" ]; then
  cp "$LOCAL_SO" "$TMP/libvips-cpp.so.42"
else
  echo "下载 $ASSET_URL ..."
  curl -fL --retry 3 -o "$TMP/libvips-cpp.so.42" "$ASSET_URL" || die "下载失败，可手动指定本地 .so"
fi
# 简单的 ELF 校验
[ "$(head -c4 "$TMP/libvips-cpp.so.42")" = $'\x7fELF' ] || die "下载到的不是 ELF 文件"

case "$MODE" in
  container)
    docker inspect "$TARGET" >/dev/null 2>&1 || die "容器不存在: $TARGET"
    SRC="/opt/QQ/${REL_PATH}"
    echo "备份容器内原库 -> ${SRC}.orig"
    docker exec "$TARGET" sh -c "[ -f '$SRC.orig' ] || ( [ -e '$SRC' ] && [ ! -L '$SRC' ] && cp -a '$SRC' '$SRC.orig' ) || true"
    docker cp "$TMP/libvips-cpp.so.42" "${TARGET}:${SRC}"
    echo "验证 AVX 指令数（应为 0）:"
    docker exec "$TARGET" sh -c "command -v objdump >/dev/null && objdump -d --no-show-raw-insn '$SRC' | grep -c '%ymm' || echo '容器内无 objdump，跳过验证'"
    echo "完成。需要 docker restart ${TARGET} 生效。"
    ;;
  path)
    QQ_DIR="${TARGET%/}"
    SRC="${QQ_DIR}/${REL_PATH}"
    [ -e "$SRC" ] || die "找不到 $SRC"
    echo "备份 -> ${SRC}.orig"
    [ -e "${SRC}.orig" ] || cp -a "$SRC" "${SRC}.orig"
    cp "$TMP/libvips-cpp.so.42" "$SRC"
    echo "验证 AVX 指令数（应为 0）:"
    if command -v objdump >/dev/null; then
      objdump -d --no-show-raw-insn "$SRC" | grep -c '%ymm' || true
    else
      echo "本机无 objdump，跳过"
    fi
    echo "完成。重新启动 QQ 即可。"
    ;;
  *) die "未知模式: $MODE（应为 container 或 path）" ;;
esac
