# 给 AI 的修复提示词

把下面整段复制给任意编码助手（Claude Code / OpenCode / DSH / Cursor 等），
它会自己完成排查与修复。适合不想手动敲命令的人。

---

````text
你是一台 Linux 老机器的运维助手。用户的某个 Electron 桌面客户端（QQ / 微信 / 钉钉 / 飞书之一）
一启动就退出，怀疑是 CPU 缺少 AVX 指令集导致原生库触发 SIGILL。请按下面流程排查并修复。

【硬性要求】
- 每一步先取证再动手；没有证据不要猜。
- 改动任何文件前先备份（cp -a 原文件 原文件.orig）。
- 不要删除用户数据目录（聊天记录、缓存、配置）。
- 最后必须给出验证结果和回滚方法。

【第 1 步：确认 CPU 指令集】
执行：
  lscpu | grep -o '\b\(sse4_1\|sse4_2\|avx\|avx2\|fma\)\b' | sort -u
判读：
- 输出为空或只有 sse4_2 → 符合本问题特征，继续。
- 输出包含 avx → 不是这个原因，停止本流程，改为分析应用日志。
把判读结果告诉我。

【第 2 步：找到崩溃证据】
执行：
  sudo dmesg | grep -i "trap invalid opcode" | tail -5
  sudo journalctl -k --since "1 hour ago" | grep -i "invalid opcode" | tail -5
把命中的那一行里的 .so 文件名记下来（例如 libvips-cpp.so.42）。
如果日志里没有，让用户启动一次应用再立刻执行上面的命令。

【第 3 步：定位应用安装目录】
如果是宿主机安装：
  ls -d /opt/* /usr/lib/* 2>/dev/null | grep -iE 'qq|wechat|dingtalk|feishu|lark|electron'
如果跑在容器里：
  docker ps --format '{{.Names}}\t{{.Image}}'
  docker exec <容器> sh -c 'ls -d /opt/* 2>/dev/null'
把找到的安装根目录（记为 APP_DIR）告诉我。

【第 4 步：判断到底哪个库没有 CPU 派发】
如果第 2 步已经指出是 libvips-cpp.so.42，直接进入第 5 步。
如果是别的库，扫描该目录里所有原生库的 AVX 指令数：
  for f in $(find "$APP_DIR" -type f \( -name '*.so*' -o -name '*.node' \) -size +100k); do
    n=$(objdump -d --no-show-raw-insn "$f" 2>/dev/null | grep -c '%ymm')
    [ "$n" -gt 0 ] && echo "$n $f"
  done | sort -nr
说明：指令数多不代表会崩，取决于该库有没有运行时 CPU 派发。
ffmpeg / openssl / openh264 这类成熟库会探测 CPU 并退回 SSE2 路径，属于安全；
QQ 自带的 libvips 没有派发，是崩因。
如果命中的不是 libvips，先告诉用户结论，等他确认再继续。

【第 5 步：替换库文件】
从下面地址下载替换用的库（348 KB）：
  https://github.com/q1w2e3r4t5y6658/qq-legacy-x86/releases/download/v1.0.0/libvips-cpp.so.42
校验：
  echo "0bb711ccb84c705b294d55c82297811b6a80bd9154d42f3a1cbdeac1f438c262  libvips-cpp.so.42" | sha256sum -c
若校验失败，停止并报告，不要继续安装。

宿主机模式：
  sudo cp -a "$APP_DIR/resources/app/sharp-lib/libvips-cpp.so.42" \
             "$APP_DIR/resources/app/sharp-lib/libvips-cpp.so.42.orig"
  sudo cp libvips-cpp.so.42 "$APP_DIR/resources/app/sharp-lib/libvips-cpp.so.42"

容器模式：
  docker cp "$容器":/opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42 /tmp/libvips-cpp.so.42.orig
  docker cp libvips-cpp.so.42 "$容器":/opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42

注意：如果应用目录结构和 QQ 不同（微信/钉钉），先用
  find "$APP_DIR" -name 'libvips-cpp.so*'
找到真实路径再替换。

【第 6 步：验证】
  objdump -d --no-show-raw-insn "$APP_DIR/resources/app/sharp-lib/libvips-cpp.so.42" | grep -c '%ymm'
必须输出 0。
然后让用户重新启动应用，再执行第 2 步的命令，确认不再出现 trap invalid opcode。
如果启动报 libvips.so.42: cannot open shared object file，说明该环境没有系统 libvips，
再下载 https://github.com/q1w2e3r4t5y6658/qq-legacy-x86/releases/download/v1.0.0/libvips.so.42
放到同一目录，并执行：
  echo "$APP_DIR/resources/app/sharp-lib" | sudo tee /etc/ld.so.conf.d/99-app-vips.conf
  sudo ldconfig

【输出要求】
1. CPU 指令集结论
2. 崩溃证据（原始日志行）
3. 改了哪个文件、备份在哪
4. 验证结果（AVX 计数、重启后日志）
5. 回滚命令（把 .orig 换回去）
6. 如果失败，说明卡在哪一步、下一步建议
````

---

需要更底层的原理和实测数据，见 [README](README.md) 与 [docs/avx-matrix.md](docs/avx-matrix.md)。
