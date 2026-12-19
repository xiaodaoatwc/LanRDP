# LanRDP

[English](README.en.md) | 简体中文 | [更新日志 / Changelog](CHANGELOG.md) | [已知问题 / Known issues](KNOWN_ISSUES.md) | [隐私 / Privacy](PRIVACY.md)

一个局域网 RDP 的 macOS 小工具，底层使用 **FreeRDP 3.33.0** 的 `sdl-freerdp`。
它不依赖 Microsoft 账号，也没有 Windows App 那套联网健康检查。
只要目标 Windows 的 3389 端口可达，局域网和广域网都可以连接；广域网通常需要端口映射、VPN 或内网穿透。

## 1.14.13 更新 / What's New

- 修复两个远程窗口之间粘贴**多个文件夹**失败：发布前完整枚举目录树，并用镜像树提供稳定的文件列表；
  文件内容仍在粘贴到远端时按需下载。
- 修复从 macOS Finder 或 Microsoft Remote Desktop 复制文件夹到 LanRDP 远程窗口失败（目录 URL
  末尾斜杠导致文件列表生成失败）。
- 修复切回远程窗口时偶发的崩溃退出（SDL 剪贴板类型列表改为一次快照）。

## 1.14.12 更新 / What's New

- 远端文件/文件夹复制到 macOS 改为**按需传输**：复制时不下载，粘贴时才下载
  （File Provider 占位文件，对齐微软远程桌面行为）。
- 剪贴板文件恢复「远端 → 本机」，并支持文件夹（含子文件夹）；文本双向不变。
- 修复粘贴出的文件/文件夹只读的问题（文件 0644、目录 0755）。

## 1.14.11 更新 / What's New

- 修复全屏复制大文件后切回 macOS 触发剪贴板文件下载导致的假死：文件剪贴板仅支持本机 → 远程，
  文本双向正常；远端文件请用共享文件夹。

## 1.14.10 更新 / What's New

- 修复切换应用后 Cmd/Win 键卡住导致 Win+L 锁屏；失焦时释放所有按下的键。
- 修复视频画面绿色边框/绿线（撤销 AVC 区域外扩）。

## 1.14.9 更新 / What's New

- 修复 HiDPI/缩放模式局部刷新后的细横/纵条纹（整帧缩放绘制 + AVC 解码区域外扩）。

## 1.14.8 更新 / What's New

- 新增 RDP UDP 传输（实验）：设置 → 网络可选关闭 / 仅动态通道 / 全部通道，失败自动回退 TCP。
- 新增「极低带宽」画质（16 位色 + NSC + 关字体平滑/整窗拖动）。
- 自适应呈现合并：仅在积压时跳过中间呈现，局域网不变。
- HiDPI 全屏首帧即为逻辑分辨率，不再先高分辨率后切换。
- 移除常用分辨率里的 HiDPI 50%/75% 预设。

## 1.14.7 更新 / What's New

- 修复退出全屏后卡死/崩溃（全屏 Space 转场期间不再操作窗口）。
- HiDPI 窗口/固定分辨率模式按逻辑尺寸建立会话，启动时不再出现高分辨率闪动。

## 1.14.6 更新 / What's New

- 显示设置新增缩放滤波：线性（默认）/ 最近邻。
- 固定分辨率不再被 HiDPI 放大：1280×720 就是 1280×720；窗口可缩放、锁定宽高比、无黑边。
- 设置 → 更新 →「查找新版本」：打开 GitHub 最新发布页。
- 凭据列表支持行内删除；删除后被引用的电脑回退默认直接登录。

## 1.14.5 更新 / What's New

- 证书策略新增「询问（不信任时警告）」并设为默认：App 原生警告、记住指纹、自动重连；
  删除电脑或清除证书缓存会一并清除指纹。
- 证书警告跟随 App 语言。
- 修复窗口缩放 / 退出全屏后远程分辨率不跟随的问题。
- 修复 HiDPI 模式下缩放档位不生效。
- 新建电脑默认全屏 + HiDPI；从分组添加时自动选中该分组。

## 1.14.4 更新 / What's New

- 新增「HiDPI（按逻辑分辨率显示）」：全屏/窗口/固定分辨率均可用，远程桌面按 macOS 逻辑分辨率
  运行并由客户端放大，界面大小与 macOS 一致、带宽更低。
- 全屏使用原生 macOS 全屏 Space，Dock / Mission Control 可切换。
- 系统分辨率变化时原地调整远程分辨率（Display Control），不重连。
- 缩放保持宽高比，修正窗口偏移下的鼠标定位。

## 1.14.3 更新 / What's New

- H.264 解码只使用系统 VideoToolbox（显式请求硬件解码），App 不再分发 H.264 解码实现。
- 渲染优化：合并脏矩形，窗口视频的纹理上传耗时约下降 40%；present 也只在有待处理更新时合并。

## 1.14.2 更新 / What's New

### 中文

- 修复“直接输入”凭据的电脑连接时弹出 macOS 钥匙串授权框的问题；现在会直接询问远程密码。
- 连接时不再自动读取钥匙串：本地密码文件有密码就直接连接，没有就弹窗询问。
- 弹窗会提示钥匙串里有保存的密码，并可点“从钥匙串读取”主动读取（这一步才可能要求系统授权）。
- 密码弹窗的输入框有明确的“用户名”“域（可选）”“密码”标签。
- 直接登录默认不勾选“保存密码到钥匙串”，不勾选时每次连接都询问密码。
- 设置里“关于”显示实际版本号和 build 号。
- 修复画质档传 `/bpp` 导致 GFX/H.264 被关闭的问题（任务管理器图表不刷新、视频卡顿撕裂）。
- 修复视频播放时窗口假死（画面在动、有声音，但点不动、转菊花）：每次事件只画一帧，堆积的 damage 合并成一次呈现。

### English

- Fixed the macOS Keychain authorization panel appearing when connecting to a PC with “direct login” credentials; LanRDP now asks for the remote password instead.
- Passwords are no longer read from the Keychain automatically while connecting: the local password file is used when present, otherwise LanRDP asks.
- The prompt notes that a password is saved in the Keychain and offers “Read from Keychain” (the only path that may ask for system authorization).
- The password sheet now labels “Username”, “Domain (optional)” and “Password” explicitly.
- For direct logins, “Save password in Keychain” is unchecked by default; with it unchecked every connection asks again.
- Settings → About shows the real version and build number.
- Fixed quality presets passing `/bpp`, which disabled GFX and H.264 (Task Manager graphs frozen, video tearing).
- Fixed the window hanging during video playback (picture and audio keep running, clicks stop working): one frame per event, queued damage merged into a single present.

## 1.14.1 更新 / What's New

### 中文

- 修复右 Shift 组合键被客户端快捷键截获：右 Shift+D 会断开连接，右 Shift+G / 右 Shift+R 打不出大写字母，右 Shift+M 会最小化窗口。
- 客户端快捷键的修饰键改为左 Ctrl + 左 Alt，正常输入大写字母不再被截获；全屏切换相应改为左 Ctrl + 左 Alt + Enter。

### English

- Fixed right Shift combinations being captured by the client shortcuts: right Shift+D disconnected the session, right Shift+G/R swallowed the capital letters, and right Shift+M minimized the window.
- Client shortcuts now require left Ctrl + left Alt, so typing capital letters always reaches the remote desktop; the fullscreen toggle is left Ctrl + left Alt + Enter.

## 1.14 更新 / What's New

### 中文

- 每台 PC 新增画质档：自动 / 高质量 / 平衡 / 省流量，默认自动。
- 自动档在连接前探测 RTT 和抖动；VPN/公网最高使用平衡，不确定时使用平衡。
- 手动选择后按手动档位连接；新建 PC 默认自动。
- 左侧新增“最常访问”，按累计访问次数排序，可在设置中隐藏。
- 未分组的电脑自动归入“未分组”虚拟分组。
- 单击 PC 卡片会显示选中边框，双击仍然连接。
- 支持把 PC 卡片拖到左侧分组；也可以右键“移动到分组”。

### English

- Added per-PC quality presets: Auto / High quality / Balanced / Data saver, default Auto.
- Auto probes RTT and jitter before connecting; VPN/public connections are capped at Balanced, and uncertain results fall back to Balanced.
- Manual selections are remembered per PC; new PCs default to Auto.
- Added “Most visited” in the sidebar, sorted by total connection count; can be hidden in Settings.
- PCs without a group are collected under the virtual “Ungrouped” group.
- Clicking a PC card highlights it; double-click still connects.
- Drag a PC card onto a sidebar group, or use “Move to group” from the context menu.

## 1.13 更新 / What's New

### 中文

- 中英双语界面：跟随系统 / 简体中文 / English。
- 设置页可切换语言，立即生效。
- 新增英文 README：`README.en.md`。

### English

- Bilingual UI: Follow System / Simplified Chinese / English.
- Language can be switched in Settings and takes effect immediately.
- Added an English README: `README.en.md`.

完整双语更新日志见 **[CHANGELOG.md](CHANGELOG.md)**。

## 1.12 更新

- 钥匙串条目增加可读标签，例如 `LanRDP: Office-PC`、`LanRDP: Laptop`。
- 设置页增加“打开钥匙串访问”按钮。

## 1.11 更新

- 全屏切回窗口时，窗口会按可见桌面大小恢复，避开 Dock 和菜单栏。
- 同时处理 FreeRDP 快捷键退出和 macOS 原生全屏退出两条路径。
- 显式发送 100% DPI，修复远程桌面图标异常放大。
- “使用可见桌面（不含 Dock）”按钮。

## 1.10 更新

- PC 增加“管理员会话（/admin）”开关，等价于 `mstsc /admin`。
- 适用于安装了 RDS 角色但没有可用 CAL 的服务器，例如某些 RDS 服务器。
- 需要登录账户具备管理员权限。

## 1.9 更新

- 隐藏 FreeRDP 自带的连接进度小窗。
- 主 RDP 窗口先隐藏，等首帧画面绘制完成后再显示，去掉连接时的黑屏闪窗。
- 保留 1.8 的许可/传输失败检测和简短错误提示。

## 1.8 更新

- 增加 RDP 许可/传输阶段失败的检测，服务器“连接后立刻关闭、没有弹窗”的情况现在会提示。
- 失败弹窗不再依赖进程退出码，即使 FreeRDP 以 0 退出，只要日志里有明确失败也会提示。

## 1.7 更新

- 连接失败提示改为简短分类：登录失败、端口拒绝、连接超时、证书变化、TLS 握手失败等。
- 弹窗不再直接贴大段 FreeRDP 日志；需要时点“查看日志”打开日志文件夹。

## 1.6 更新

- 新增 Universal 构建：Apple Silicon（arm64）和 Intel（x86_64）都能运行，版本号仍为 1.6。
- README 改为“局域网 RDP 的 macOS 小工具”；补充广域网访问说明。
- 默认证书策略改为“忽略证书错误”，不再首次信任/弹证书提示；首次信任仍保留为高级选项。
- 更新 GitHub 远程地址：`https://github.com/xiaodaoatwc/LanRDP.git`。

## 1.5 更新

- 增加 MIT `LICENSE`，版权人：`xiaodaoatwc`。
- App 和 DMG 内也包含 `LICENSE`。

## 1.4 更新

- App 内打包第三方许可证全文和修改说明；设置页可打开。
- 生成 FreeRDP 修改补丁，方便复核 Apache-2.0 下的修改。
- 初始化本地 Git 仓库和本地 bare remote（见“本地 Git”）。

## 1.3 更新

- 修复已保存密码仍被 FreeRDP 多次询问：现在通过 `FREERDP_ASKPASS` 临时助手在每次认证提示时提供同一密码，而不是只喂一次 stdin。
- 密码仍不出现在进程参数里；askpass 临时文件权限 0600，会话结束即删除。
- 由于本地签名每次更新都会变化，macOS 钥匙串可能反复要求授权。密码会同时写入一个权限为 0600 的本地 fallback 文件，读取时优先用它，避免每次连接都弹密码框。文件位置：`~/Library/Application Support/LanRDP/passwords-fallback.json`。如果不接受明文 fallback，可以删掉该文件；钥匙串里仍有副本。

## 1.2 更新

- 修复窗口模式启动时“闪一下全屏”：FreeRDP 在 macOS 上用了一个会短暂全屏的虚拟窗口来查询显示器，已改为直接读取显示器信息。
- 修复全屏模式初始分辨率/任务栏显示异常：现在启动时按真实显示器尺寸建立会话。
- 增加常用分辨率预设和“使用当前屏幕”。
- 缩放增加 125%、150%、175%、200%；FreeRDP 原生 140%/180% 仍保留。

## 打开

已构建好的 App：

```text
lanrdp/build/LanRDP.app
```

双击打开。因为这是本地 ad-hoc 签名的 App，没有经过 Apple 公证；如果 macOS 第一次拦截，右键点击 App →“打开”，或者在终端执行：

```bash
xattr -dr com.apple.quarantine lanrdp/build/LanRDP.app
```

## 使用

1. 点 **添加 PC**。
   - 填 Windows 的 IP 和端口（默认 3389）
   - 凭据默认是 **“直接输入”**：填用户名（域可选），连接时输入密码即可，不需要先新建凭据
   - 需要的话调整显示、Retina 缩放、共享文件夹
2. 如果多台电脑用同一个账户，可以先去 **凭据** 新建一套共享凭据，再在 PC 里选择它。
   - 名称：随便起，例如“办公室账户”
   - 用户名：Windows 用户名
   - 域：可选，例如 `DESKTOP-ABC`
   - 密码：保存在 macOS 钥匙串；留空则连接时询问
3. 点 **连接**。第一次连接会根据证书策略处理证书。
4. 直接输入的密码可以选择保存在钥匙串，仅该 PC 使用；共享凭据的密码则由多台 PC 共用。

## 功能

- 添加/编辑/删除 PC
- 自定义分组；删除分组不会删除 PC
- 直接用户名/密码登录（默认），无需先建凭据
- 共享凭据，密码保存在 macOS 钥匙串
- 显示模式：窗口、全屏、固定分辨率
- 常用分辨率预设（720p、1080p、1440p、4K 等）和“使用当前屏幕”
- 动态分辨率
- Retina/高 DPI：100%、125%、150%、175%、200%（另保留 FreeRDP 原生 140%/180%）
- 多显示器
- 剪贴板（文本双向；远端文件/文件夹复制到本机时按需传输；两个远程窗口之间可粘贴多个文件夹）、声音
- 共享本地文件夹（Windows 中显示为 `\\tsclient\MacShare`）
- 证书策略：忽略证书错误（默认，无提示）、首次信任、严格校验
- 额外 FreeRDP 参数
- 连接日志，失败时自动提示

## 数据位置

```text
~/Library/Application Support/LanRDP/config.json
~/Library/Application Support/LanRDP/Logs/
```

密码不在 `config.json` 里，而是在 macOS 钥匙串，服务名为 `com.lanrdp.credentials`。

## 实现说明

- `sdl-freerdp` 和 OpenSSL 动态库已经打进 App 包，移动到别的 Mac 也能用。
- 密码通过 `/from-stdin:force` 从标准输入传给 FreeRDP，不出现在进程参数里。
- Retina 200% 使用 `/scale-desktop:200` + `/scale-device:180`；FreeRDP 的 `/scale` 本身只接受 100/140/180。
- 连接失败时，程序会读取 FreeRDP 日志并结束卡住的客户端进程，然后把错误显示在 App 里。

## 重新构建

```bash
cd lanrdp
./build.sh
```

`build.sh` 使用 `.build` 中已经编译好的 `sdl-freerdp`。如果要重新编译 FreeRDP，需要：

- CMake
- OpenSSL 3
- SDL3 3.4.20（静态库）
- SDL3_ttf 3.2.2（静态库，FreeType 2.15.0）
- FFmpeg 9.0.2 —— **LGPL-only 构建**，用 `./scripts/ffmpeg-lgpl.sh arm64` 生成到
  `.build/ffmpeg-lgpl/arm64`；FreeRDP 配置时需指定该前缀（`PKG_CONFIG_LIBDIR`）。
  App 以动态库形式打包 `libavcodec/libavutil/libswscale/libswresample/libavformat/libavfilter/libavdevice`。

如果从源码重建 SDL3，请先应用 `patches/sdl-0001-clipboard-mime-snapshot.patch`，
否则切回远程窗口时可能因剪贴板类型解析崩溃。

当前 `.build` 中已经包含这些依赖和 FreeRDP 源码构建产物。

### 打包 DMG

```bash
./scripts/make-dmg.sh \
  build/LanRDP-universal.app \
  build/LanRDP-<版本>-universal.dmg \
  "LanRDP"
```

DMG 根目录只放 `LanRDP.app` 和 `Applications` 快捷方式，许可证和说明保留在 App 包内。背景图、图标位置和窗口大小由脚本设置。

如果 `LanRDP` 卷已经挂载，先推出再打包，或给第三个参数换一个卷名。

## 保存的密码不对

- 直接登录：编辑这台 PC，点 **“清除此电脑保存的密码”**，下次连接会重新询问。
- 共享凭据：编辑左侧“凭据”里的对应项，输入新密码保存。
- 连接时提示“钥匙串里有保存的密码，但读取时需要 macOS 授权”：说明 App 更新后签名变了，
  macOS 不再信任旧的钥匙串条目。直接输入远程密码即可（会保存到本地密码文件，下次直接连接），
  也可以点 **“从钥匙串读取”** 主动授权读取。

## 证书变化 / 退出时报错

- 正常关闭远程桌面窗口不会弹“连接失败”。程序只在日志里检测到真正的连接失败、认证失败、3389 拒绝或证书主机密钥变化时才提示。
- 如果提示“证书已变化 / Host key verification failed”，通常是 Windows 重装、重置远程桌面或换了机器。编辑这台 PC，点 **“清除此电脑的证书缓存”**，然后重新连接；也可以临时把证书策略改成“忽略证书错误”。

## 已知限制

- 这是本地签名 App，不是 Apple 公证版本。
- 面向 Windows 远程桌面，可用于局域网或广域网；不支持 Azure Virtual Desktop、Windows 365 等云资源。
- FreeRDP 的显示缩放取决于 Windows 版本和桌面会话，200% 不保证所有应用都完美。
- 默认“忽略证书错误”不会弹出证书信任提示；如果启用“首次信任”，证书变化时可能拒绝连接，可在 PC 设置里改回忽略或清除证书缓存。

## 解码器与专利说明

LanRDP **不随包分发任何 H.264 解码实现**：

- macOS：H.264 由系统 **VideoToolbox** 解码；
- 随 App 分发的 FFmpeg 只保留 **swscale/swresample**（图像缩放/重采样），不含 H.264 编解码器；
- H.264 专利许可由操作系统厂商承担；LanRDP 自身只调用系统接口。

如果设备没有可用的系统 H.264 解码器，客户端会退回位图/Progressive 编码，不会尝试软件解码。

## 第三方组件与许可证

- FreeRDP 3.33.0 — Apache License 2.0（已修改，见 `MODIFICATIONS.md` / `patches/`）
- SDL3 3.4.20 / SDL3_ttf 3.2.2 — zlib License
- OpenSSL 3.3.1 — Apache License 2.0
- FFmpeg 9.0.2 — GNU LGPL v2.1 or later（LGPL-only 构建，动态库，未启用 GPL 组件）
- FreeType 2.15.0 — FreeType License（FTL），另附 GPLv2 文本

完整的许可证文本在 `Resources/Licenses/`，规则说明在 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
App 内“设置 → 开源许可”也可以直接打开。

## 本地 Git

项目本身是一个 Git 仓库，另外在上一级目录创建了本地 bare remote：

```text
lanrdp-local.git
```

查看历史：

```bash
cd lanrdp
git log --oneline
git remote -v
```

推送到本地 remote：

```bash
git push origin main
```

## License

LanRDP 原始代码使用 MIT License，版权人：

```text
Copyright (c) 2026 xiaodaoatwc
```

完整文本见 [LICENSE](LICENSE)。FreeRDP、OpenSSL、SDL3、SDL3_ttf、FreeType 等第三方组件仍按各自许可证分发，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。


---

# LanRDP (English)

A small RDP client for macOS, built on **FreeRDP 3.33.0** (`sdl-freerdp`).
It does not require a Microsoft account and has no internet health check.
It works on LAN or WAN; WAN access usually needs port forwarding, a VPN, or a tunnel.

## What's New

- **1.14.9**: fixed thin horizontal/vertical stripes after partial updates in HiDPI/scaled modes.
- **1.14.8**: RDP UDP transport (experimental), "Very low bandwidth" quality preset, adaptive present coalescing, HiDPI fullscreen starts at the logical resolution.
- **1.14.7**: fixed the hang/crash after leaving fullscreen; HiDPI window/fixed modes no longer render at a high resolution before switching.

## Features

- Add, edit, and organize PCs into groups; most visited and ungrouped collections
- Drag PCs onto groups, or move them from the context menu
- Shared credentials or direct username/password login
- Passwords stored in the macOS Keychain (with a 0600 local fallback)
- Display modes: window, full screen, fixed resolution
- HiDPI (logical resolution) mode with a sharpness/bandwidth choice, plus a scaling filter (linear / nearest)
- Quality presets: Auto / High quality / Balanced / Data saver / Very low bandwidth; Auto probes RTT and jitter before connecting
- Certificate policy: ask (default), trust on first use, strict, ignore
- UDP multitransport (experimental): off / dynamic channels only / all channels, with automatic TCP fallback
- Multiple monitors, clipboard (text both ways; remote files/folders copied to this Mac transfer on demand), sound, local folder sharing (`\\tsclient\MacShare`)
- Admin session (`mstsc /admin`) for RDS servers without an available CAL
- Built-in update link (Settings → Updates) to the latest GitHub release
- English and Simplified Chinese UI (System / 中文 / English)
- Concise connection errors with a "View log" button

## Install

Download `LanRDP-<version>-universal.dmg` from the Releases page, open it, and drag **LanRDP** to `Applications`.

The app is ad-hoc signed and not notarized by Apple. If macOS blocks it, right-click the app and choose **Open**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/LanRDP.app
```

## Requirements

- macOS 14 or later
- Apple Silicon or Intel (Universal build)
- TCP 3389 reachable on the target Windows PC (UDP 3389 for the optional UDP transport)
- No Homebrew, XQuartz, FreeRDP, or Microsoft Remote Desktop installation required

## Data

```text
~/Library/Application Support/LanRDP/config.json
~/Library/Application Support/LanRDP/Logs/
~/Library/Application Support/LanRDP/passwords-fallback.json
```

Passwords are stored in the macOS Keychain (`com.lanrdp.credentials`, `com.lanrdp.pcpasswords`) with a 0600 local fallback.

## License

LanRDP original code: MIT License, Copyright (c) 2026 xiaodaoatwc.
Third-party components retain their own licenses; see `THIRD_PARTY_NOTICES.md`, `MODIFICATIONS.md`, and `patches/`.
