# AVX 实测数据

## 测试环境

- CPU：Intel Pentium P6100（2010，2 核 2.0GHz）
- 指令集：SSE2 / SSSE3 有；**SSE4.1 / SSE4.2 / AVX / AVX2 均无**
- 对象：QQ NT Linux 客户端，安装路径 `/opt/QQ`

## 方法

统计每个原生库里的 AVX 指令（`%ymm` 寄存器操作数）：

```bash
objdump -d --no-show-raw-insn "$f" | grep -c '%ymm'
```

## 结果

| 文件 | AVX 指令数 | 运行结果 |
|---|---|---|
| `resources/app/sharp-lib/libvips-cpp.so.42` | 29649 | **SIGILL（无 CPU 派发）** |
| `resources/app/avsdk/libAVSDKPlugin.so` | 214562 | 正常 |
| `libffmpeg.so` | 20001 | 正常 |
| `resources/app/wrapper.node` | 12317 | 正常 |
| `resources/app/avsdk/libcrypto.so.1.1` | 6456 | 正常 |
| `resources/app/avsdk/libopenh264.so` | 3254 | 正常 |
| `resources/app/libparent-ipc-core-x64.so` | 382 | 正常 |
| `resources/app/initIpc_x64.node` | 128 | 正常 |
| `resources/app/iohook.node` | 105 | 正常 |
| `resources/app/initIpc_ia32.node` | 27 | 正常 |

（只列大于 0 的条目；其余原生库不含 AVX。）

## 结论

**AVX 指令数量与是否会崩没有直接关系。** 决定因素是**有没有运行时 CPU 派发**：

- 成熟库（ffmpeg / openssl / openh264）启动时探测 CPU，老机器自动走 SSE2 分支
- QQ 自带的 libvips 是直接按 AVX 编译的，没有分支

因此修复只需替换 libvips 一个文件。

## 替换后

发行版包（Debian/Ubuntu 的 `libvips42`）与本仓库释出的自编译版本，统计结果均为 0：

```
libvips-cpp.so.42  AVX=0
libvips.so.42      AVX=0
```
