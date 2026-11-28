#!/usr/bin/env bash
# 扫描目录（或容器）里所有原生库的 AVX 指令数，从高到低排序
# 用法: ./scan.sh /opt/QQ      或   ./scan.sh --container <名字>
set -euo pipefail

if [ "${1:-}" = "--container" ]; then
  C="${2:?用法: scan.sh --container <名字>}"
  docker exec "$C" sh -c 'find /opt/QQ -type f \( -name "*.so" -o -name "*.so.*" -o -name "*.node" \) -size +100k 2>/dev/null' > /tmp/_files.txt
  while read -r f; do
    n=$(docker exec "$C" sh -c "objdump -d --no-show-raw-insn '$f' 2>/dev/null | grep -c '%ymm' || true")
    [ "${n:-0}" -gt 0 ] && echo "$n $f"
  done < /tmp/_files.txt | sort -nr
  rm -f /tmp/_files.txt
  exit 0
fi

DIR="${1:-/opt/QQ}"
[ -d "$DIR" ] || { echo "目录不存在: $DIR"; exit 1; }
command -v objdump >/dev/null || { echo "需要 binutils（apt install binutils）"; exit 1; }

find "$DIR" -type f \( -name '*.so' -o -name '*.so.*' -o -name '*.node' \) -size +100k -print0 2>/dev/null |
while IFS= read -r -d '' f; do
  n=$(objdump -d --no-show-raw-insn "$f" 2>/dev/null | grep -c '%ymm' || true)
  [ "${n:-0}" -gt 0 ] && echo "$n $f"
done | sort -nr
