# QQ on legacy x86 (no AVX / SSE4)

> 让 **QQ NT 桌面客户端**在没有 AVX / SSE4.2 的老 CPU 上跑起来。
> 适用：Intel Pentium / Celeron（Sandy Bridge 之前）、Atom、早期 Core 2 等。

---

## 一、先确认是不是这个问题

症状：QQ 启动瞬间退出，`dmesg` 或 `journalctl -k` 里出现：

```
traps: qq[152] trap invalid opcode ip:7f8e... sp:7ffe... error:0 in libvips-cpp.so.42[7f8e...]
```

`invalid opcode` = CPU 执行了它不认识的指令，这里是不支持 AVX。

确认 CPU 缺少什么：

```bash
lscpu | grep -o '\b\(sse4_1\|sse4_2\|avx\|avx2\|fma\)\b' | sort -u
```

| 输出 | 结论 |
|---|---|
| 空 | 一个都没有 → 适用本方案 |
| 只有 `sse4_2` | 有 SSE4.2 无 AVX → 适用 |
| 有 `avx` | 不是这个问题，崩在别处 |

---

## 二、三种修法，按省事程度排序

### 方式 A：装打好补丁的 deb（最省事）

```bash
sudo dpkg -i qq_3.2.34-53644+noavx1_amd64.deb
# 缺依赖时
sudo apt-get install -f
```

这个包就是官方 QQ 3.2.34 的完整内容，只把里面的 `libvips` 换成了不带 AVX 的版本，
并附带 `postinst` 让系统能找到它。

> 若你的机器上已经装过官方 QQ，先 `sudo dpkg -r linuxqq` 再装，避免文件冲突。

### 方式 B：只换一个文件（已有 QQ 的情况）

下载 `libvips-cpp.so.42`（约 348 KB），覆盖 QQ 里的同名文件：

```bash
# 容器里
docker cp libvips-cpp.so.42 <容器>:/opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42

# 或者宿主机
sudo cp libvips-cpp.so.42 /opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42
```

也可以直接用脚本，自动备份 + 替换 + 校验：

```bash
./scripts/fix.sh path /opt/QQ
./scripts/fix.sh container <容器名>
```

### 方式 C：自己编译

```bash
./scripts/build-libvips.sh
```

脚本会：起一个 Ubuntu 22.04 容器 → 装依赖 → 用下面的参数编译 → 用 objdump 自检。

```
-O2 -march=x86-64 -mtune=generic -mno-avx -mno-avx2 -mno-fma -mno-sse4.1 -mno-sse4.2
```

---

## 二·五、懒得手动做？把这段丢给 AI

仓库根目录的 [`PROMPT.md`](PROMPT.md) 是一段给编码助手（Claude Code / OpenCode / DSH 等）的提示词，
整段复制过去，它会自动完成：确认 CPU 指令集 → 找内核崩溃证据 → 定位安装目录 →
扫描带 AVX 的库 → 下载并校验替换文件 → 验证 → 给回滚方法。

适合不想逐条敲命令的场景。

## 三、验证

```bash
# 必须输出 0
objdump -d --no-show-raw-insn /opt/QQ/resources/app/sharp-lib/libvips-cpp.so.42 | grep -c '%ymm'
```

再启动 QQ，内核日志里不应再出现 `trap invalid opcode`。

---

## 四、发行文件与校验和

| 文件 | 大小 | SHA256 | MD5 |
|---|---|---|---|
| `qq_3.2.34-53644+noavx1_amd64.deb` | 275 MB | `924e3b7a82ca274c9286578888e972a1949a3fea58b956e53059037ad34a7798` | `dd43887ed224c9b5dbb5d2a3aceb350f` |
| `libvips-cpp.so.42` | 348 KB | `0bb711ccb84c705b294d55c82297811b6a80bd9154d42f3a1cbdeac1f438c262` | `d2c9a5185aa7eb651c3cd016f0a749dd` |
| `libvips.so.42` | 2.9 MB | `f4c6298a3df6558cc59e77a365016826390aaaad55457e1ef5fdca8bf3e925b9` | `e42ea09f196101bb0df5e7737a5f9c8e` |
| `libvips-8.12.1-noavx-x86_64.tar.gz` | 1.4 MB | `b79b8d70dadedeb3c1de8e82d614ebeadc164264df21034ab942b63546448355` | `1796a6b656ba89030297fcc74ac7064a` |

校验方式：

```bash
sha256sum -c <<'EOF'
924e3b7a82ca274c9286578888e972a1949a3fea58b956e53059037ad34a7798  qq_3.2.34-53644+noavx1_amd64.deb
0bb711ccb84c705b294d55c82297811b6a80bd9154d42f3a1cbdeac1f438c262  libvips-cpp.so.42
EOF
```

> deb 体积较大，若从 GitHub 下载缓慢，可尝试任意 GitHub 下载加速前缀，
> 例如 `https://ghfast.top/` + 原始下载地址。

---

## 五、常见问题

**Q：启动报 `libvips.so.42: cannot open shared object file`**
极简镜像（slim/alpine 类）里没有系统 libvips。把 `libvips.so.42` 一起放到
`/opt/QQ/resources/app/sharp-lib/`，并让动态链接器认识这个目录：

```bash
echo /opt/QQ/resources/app/sharp-lib | sudo tee /etc/ld.so.conf.d/99-qq-vips.conf
sudo ldconfig
```

**Q：装 deb 时提示与已安装的 linuxqq 冲突**
先卸载官方包：`sudo dpkg -r linuxqq`，再装这个。

**Q：换了还是 SIGILL**
用 `scripts/scan.sh /opt/QQ` 扫一遍，看是不是别的库在崩。绝大多数带 AVX 的库
（ffmpeg / openssl / openh264）都有运行时派发，真正没派发的只有 libvips。

**Q：ARM 机器能用吗**
本仓库的二进制是 x86-64 的。ARM 上需要按同样思路自己编译（脚本可复用）。

---

## 六、同样的思路适用于其它 Electron 应用

微信、钉钉、飞书这类桌面客户端同样是 Electron + 原生库的组合，
**只要它们的 SIGILL 也指向 libvips，就能用完全相同的办法修**——换库，不用重编。

判断流程是通用的：

```bash
# 1) 看内核日志里崩的是哪个 .so
sudo dmesg | grep -i "trap invalid opcode"
# 或
sudo journalctl -k | grep -i "invalid opcode"
```

- 如果是 `libvips-cpp.so.42` → 直接套用本仓库的方式（替换同名文件）
- 如果是别的 `.so` → 用 `scripts/scan.sh <该应用的安装目录>` 扫一遍，找到带 AVX 的那个，
  再判断它**有没有运行时 CPU 派发**：
  - 有派发（ffmpeg / openssl 这类）→ 不是它的问题，继续往下找
  - 没有派发 → 只能换库：优先找发行版编译的版本，没有再自己按本仓库的参数编

几点实操提醒：

1. **路径各不相同**：QQ 在 `/opt/QQ`，微信常见 `/opt/wechat` 或 `/usr/lib/wechat`，
   钉钉、飞书也各有自己的目录，用 `find /opt /usr/lib -name 'libvips-cpp.so*'` 先定位。
2. **可能有多份**：Electron 应用有时在多个子目录里各带一份，都要换。
3. **升级会覆盖**：应用自动更新后补丁会被还原，需要重新执行一次；
   可以把这个替换脚本放进升级后的启动流程里。
4. **ARM 机器同理**，只是二进制要按 ARM 重新编译。

本仓库的 `scripts/scan.sh` 接受任意目录参数，不限于 QQ：

```bash
./scripts/scan.sh /opt/wechat
```

---

## 七、原理简述

QQ 是 Electron 应用，图片处理走 `sharp`，`sharp` 依赖 `libvips`。
QQ 自带的 `libvips-cpp.so.42` **按 AVX 编译且没有运行时 CPU 派发**，老 CPU 一执行就 SIGILL。

同一份 QQ 里其它库虽然也带 AVX，但会在启动时探测 CPU 能力并退回 SSE2 路径，所以不会崩。
详见 [docs/avx-matrix.md](docs/avx-matrix.md)。

---

## 八、目录

```
scripts/fix.sh    一键替换（容器 / 宿主机两种模式），自动备份与验证
scripts/scan.sh   扫描目录或容器里所有原生库的 AVX 指令数
docs/             实测数据
```

## 九、许可

脚本与文档 MIT。QQ 客户端、libvips 等第三方组件归各自权利人所有，
其许可与分发限制请自行遵守。
