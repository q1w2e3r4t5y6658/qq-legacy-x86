# QQ on legacy x86 (no AVX / SSE4)

> 让 **QQ NT 桌面客户端**在缺少 AVX / SSE4.2 的老 CPU 上跑起来。
> Intel Pentium / Celeron（Sandy Bridge 之前）、Atom、早期 Core 2 等等。

## 症状

QQ 启动瞬间退出，`dmesg` / `journalctl` 里能看到：

```
traps: qq[152] trap invalid opcode ip:7f8e... sp:7ffe... error:0 in libvips-cpp.so.42[7f8e...]
```

`invalid opcode` 就是 CPU 遇到了它不认识的指令 —— 这里是不支持 AVX。

## 根因

QQ 客户端是 Electron 应用，其中处理图片的部分用 `sharp`，而 `sharp` 依赖 `libvips`。
QQ 自带的这份 `libvips-cpp.so.42` **用 AVX 编译，而且没有运行时 CPU 派发**：

- 有 AVX 的机器：正常
- 没有 AVX 的老机器：**一执行就 SIGILL**

关键在于第二点：同一份 QQ 里其实还有很多库带 AVX（ffmpeg、openssl、h264……），但它们会在启动时
探测 CPU 能力、自动退回 SSE2 路径，所以不崩。**只有 libvips 没有这个回退。**

所以我们只需要替换**一个文件**，不用重编整个 QQ。

## 一键修复

```bash
# 容器里
./scripts/fix.sh container <容器名>

# 或者直接对宿主机上的 QQ 目录
./scripts/fix.sh path /opt/QQ
```

脚本会：备份原库 → 放入无 AVX 版本 → 用 `objdump` 验证 AVX 指令数为 0。

也可以手动做，就三行：

```bash
tar xzf libvips-8.12.1-noavx-x86_64.tar.gz
cp -a lib/* /opt/vips-own/lib/
ln -sf /opt/vips-own/lib/libvips-cpp.so.42 /opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42
```

最省事则是只下一个文件（见 [Releases](../../releases)）：

```bash
docker cp libvips-cpp.so.42 <容器>:/opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42
```

## 验证

```bash
# 必须输出 0
objdump -d --no-show-raw-insn /opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42 | grep -c '%ymm'
```

再启动 QQ，内核日志里不应再有 `trap invalid opcode`。

## 先确认你的 CPU 到底缺什么

```bash
lscpu | grep -o '\b\(sse4_1\|sse4_2\|avx\|avx2\|fma\)\b' | sort -u
```

- 输出为空 → 一个都没有，适用本方案
- 只有 `sse4_2` → 有 SSE4.2 无 AVX，同样适用
- 有 `avx` → 你的问题不是这个，崩在别处

## 并不是所有情况都能修

如果 `SIGILL` 来自其它库（改名换姓的 `.so`/`.node`），要看那个库有没有运行时派发。
本方案只针对**已确认缺少回退**的 libvips。

扫描整个 QQ 目录看谁带 AVX：

```bash
./scripts/scan.sh /opt/QQ
```

## 目录

```
scripts/fix.sh    一键替换 + 验证
scripts/scan.sh   扫描目录里所有原生库的 AVX 指令数
docs/avx-matrix.md  某个 QQ NT 版本的实测数据
```

## 许可

脚本与文档 MIT。QQ 客户端、libvips 等第三方组件的许可与分发限制请遵守各自协议。
