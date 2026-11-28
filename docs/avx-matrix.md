# 实测数据

测试对象：QQ NT Linux 客户端（`/opt/QQ`），CPU 为 Intel Pentium P6100
（2 核 2.0GHz，支持 SSE2/SSSE3，**不支持 SSE4.1/SSE4.2/AVX/AVX2**）。

统计 AVX 指令：

```bash
objdump -d --no-show-raw-insn "$f" | grep -c '%ymm'
```

| 文件 | AVX 指令数 | 结果 |
|---|---|---|
| `resources/app/sharp-lib/libvips-cpp.so.42` | 29649 | **SIGILL（无 CPU 派发）** |
| `resources/app/avsdk/libAVSDKPlugin.so` | 214562 | 正常（有派发） |
| `libffmpeg.so` | 20001 | 正常 |
| `resources/app/wrapper.node` | 12317 | 正常 |
| `resources/app/avsdk/libcrypto.so.1.1` | 6456 | 正常 |
| `resources/app/avsdk/libopenh264.so` | 3254 | 正常 |
| `resources/app/libparent-ipc-core-x64.so` | 382 | 正常 |
| `resources/app/initIpc_x64.node` | 128 | 正常 |
| `resources/app/iohook.node` | 105 | 正常 |
| `resources/app/initIpc_ia32.node` | 27 | 正常 |

## 结论

AVX 指令多不多，和会不会崩**没有直接关系**。
决定因素是**有没有运行时 CPU 派发**：

- 成熟库（ffmpeg / openssl / openh264）启动时探测 CPU，老机器走 SSE2 分支
- QQ 自带的 libvips 是按 AVX 直编的，没有分支

所以修复只需要换掉 libvips 一个文件。

## 替换后

发行版包（`libvips42`）与本仓库释出的自编译版本，`objdump` 统计 AVX 均为 0：

```
libvips-cpp.so.42  AVX=0
libvips.so.42      AVX=0
```
