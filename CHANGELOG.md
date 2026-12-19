# Changelog / 更新日志

All notable changes to LanRDP are documented here.
LanRDP 的主要变更记录在这里。

## 1.14.13 — 2026-12-19

### 中文

- 修复两个远程窗口之间复制、粘贴「多个文件夹」失败的问题：发布远端文件 offer 前先完整枚举所有目录，
  另外为当前 offer 生成一棵由真实目录和符号链接组成的镜像树，供其它 LanRDP 窗口读取文件列表；
  文件内容仍通过 File Provider 按需下载，远端请求时才传输。
- 发布剪贴板前预先枚举目录树，其它读取 macOS 剪贴板的客户端（如 Microsoft Remote Desktop）
  在多个文件夹时也能拿到完整列表。
- 修复从 macOS Finder 或 Microsoft Remote Desktop 窗口复制文件夹到 LanRDP 远程窗口失败：
  目录 URL 末尾的 `/` 会让文件列表生成失败，现在会先规范化为不带末尾斜杠的路径。
- 修复切换回远程窗口时偶发的崩溃退出：SDL 读取 macOS 剪贴板类型列表时，两次遍历之间可能
  出现空项；改为一次快照后再生成列表（`patches/sdl-0001-clipboard-mime-snapshot.patch`）。

### English

- Fixed copying and pasting multiple folders between two remote windows: the full directory tree of a
  remote file offer is now enumerated before it is published, and a mirror tree of real directories
  and symlinks is exposed for other LanRDP windows to read the file list. File contents still load on
  demand through File Provider and transfer only when the remote asks for them.
- Pre-enumerating the directory tree before publishing also gives other clients that read the macOS
  pasteboard (such as Microsoft Remote Desktop) a complete list when several folders are copied.
- Fixed pasting folders from macOS Finder or from a Microsoft Remote Desktop window into a LanRDP
  remote window: a directory URL's trailing slash made file list generation fail; it is normalized now.
- Fixed the occasional crash when switching back to a remote window: SDL could produce a NULL entry
  while reading the macOS pasteboard type list in two passes; it now snapshots the list once
  (`patches/sdl-0001-clipboard-mime-snapshot.patch`).

## 1.14.12 — 2026-12-18

### 中文

- 新增远端文件/文件夹复制到 macOS 的按需传输：通过 File Provider 扩展把远端文件暴露为
  `~/Library/CloudStorage/LanRDP-远端文件` 里的无数据占位文件，复制时不占带宽，粘贴时才下载，
  对齐微软远程桌面的行为。
- 剪贴板文件恢复「远端 → 本机」方向，并支持文件夹（含子文件夹树）；文本仍双向。
- 修复粘贴出的文件/文件夹权限只读的问题（文件 0644、目录 0755，可删除、可修改权限）。
- 已知限制：两个远程窗口之间粘贴「多个文件夹」暂不支持；单个文件夹 + 文件、以及文本的跨窗口
  复制粘贴可用。

### English

- Remote files/folders copied to macOS now transfer on demand: a File Provider extension exposes
  them as dataless placeholders in `~/Library/CloudStorage/LanRDP-Remote Files`; nothing downloads
  at copy time and the transfer starts when you paste, matching Microsoft Remote Desktop.
- Clipboard files now work in the remote → Mac direction again, including folders (and nested trees);
  text still works both ways.
- Fixed pasted files/folders being read-only (files 0644, folders 0755 — deletable and re-permissionable).
- Known limitation: pasting several folders between two remote windows is not supported yet; a single
  folder plus files, and text, work across windows.

## 1.14.11 — 2026-12-14

### 中文

- 修复全屏远程复制大文件后切回 macOS 时剪贴板文件被自动下载、占满带宽导致假死的问题：
  剪贴板文件改为仅支持本机 → 远程，文本仍双向；远端内部的复制/粘贴不再触发任何文件传输。
  远端文件请用共享文件夹传输。

### English

- Fixed the freeze after copying a large file in a fullscreen remote session and switching back to
  macOS: the macOS/FreeRDP clipboard sync resolved the remote file promise and downloaded it. Files
  are now only allowed from this Mac to the remote (text still works both ways); copy/paste inside
  the remote session no longer transfers anything. Use the shared folder for files from the remote.

## 1.14.10 — 2026-12-07

### 中文

- 修复窗口失去焦点时修饰键卡住的问题：Cmd（映射为 Windows 键）在切换应用后可能一直处于按下
  状态，导致之后输入 `l` 触发 Win+L 锁屏；现在失焦时会释放所有按下的键。
- 修复视频画面出现绿色边框/绿线的问题：撤销 AVC420 局部更新区域的外扩（色度 2×2 下采样时
  外扩会让色度偏移错位）；细条纹仍由整帧缩放绘制修复。

### English

- Fixed stuck modifier keys when the window loses focus: Cmd (mapped to the Windows key) could stay
  pressed after switching apps, so typing `l` triggered Win+L; all held keys are now released on
  focus loss.
- Fixed green borders/lines around video: the AVC420 partial-update region expansion was reverted
  (it misaligned 2x2 chroma); the thin-stripe fix from single-pass scaled drawing remains.

## 1.14.9 — 2026-12-07

### 中文

- 修复 HiDPI / 缩放模式下局部刷新出现的细横或纵条纹：缩放绘制改为整帧一次完成，
  并对 AVC 局部更新的解码区域外扩 1 像素，避免边缘采样到旧画面。

### English

- Fixed the thin horizontal/vertical stripes that appeared after partial updates in HiDPI/scaled
  modes: the scaled frame is now drawn in a single pass, and AVC partial-update decode regions are
  expanded by one pixel so edges never sample stale pixels.

## 1.14.8 — 2026-11-30

### 中文

- 新增 RDP UDP 传输（MS-RDPEUDP，实验）：设置 → 网络可选择「关闭 / 仅动态通道（输入走 TCP）/
  全部通道（udp-preferred）」，UDP 不可用时自动回退 TCP。
- 新增「极低带宽」画质：16 位色 + NSC，并关闭字体平滑和整窗拖动。
- 自适应呈现合并：积压的待处理更新较多时才跳过中间呈现，局域网行为不变。
- 修复 HiDPI 全屏启动时先以高分辨率渲染再切换的问题：连接前即按逻辑分辨率建立会话。
- 常用分辨率中移除容易混淆的 HiDPI 50%/75% 预设。

### English

- New RDP UDP transport (MS-RDPEUDP, experimental): Settings → Network can choose
  "Off / Dynamic channels only (input stays on TCP) / All channels (udp-preferred)", falling back
  to TCP when UDP is unavailable.
- New "Very low bandwidth" quality preset: 16-bit color + NSC with font smoothing and
  full-window drag disabled.
- Adaptive present coalescing: intermediate presents are skipped only when several updates are
  already queued, so LAN behaviour is unchanged.
- Fixed HiDPI fullscreen rendering at a high resolution before switching: the session is now
  created at the logical resolution from the first frame.
- Removed the confusing HiDPI 50%/75% presets from the common resolutions menu.

## 1.14.7 — 2026-11-24

### 中文

- 修复退出全屏后卡死（彩虹球）或崩溃：不再用 0×0 清空窗口宽高比，并避免在 macOS
  全屏 Space 转场期间操作窗口；转场结束后再同步远程分辨率。
- HiDPI 窗口/固定分辨率模式改为按逻辑尺寸建立会话、窗口尺寸单独指定：连接瞬间不再先以
  高分辨率渲染再切换到 HiDPI。

### English

- Fixed the hang (beach ball) or crash after leaving fullscreen: the window aspect ratio is no longer
  cleared with 0×0, and the client no longer touches the window while macOS is running the fullscreen
  Space transition; the remote resolution is synced after the transition finishes.
- HiDPI window/fixed modes now create the session at the logical size with a separately specified
  window size, so connecting no longer renders at a high resolution first and then switches.

## 1.14.6 — 2026-11-20

### 中文

- 显示设置新增「缩放滤波」：线性（平滑，默认）/ 最近邻（锐利，非整数倍缩放可能有锯齿）。
- 修复固定分辨率模式在 HiDPI 下被放大成 2 倍会话尺寸的问题：现在 1280×720 就是 1280×720，
  与窗口模式一致。
- 固定分辨率模式下窗口可自由缩放，画面由客户端等比缩放填充；窗口锁定会话宽高比，不再出现黑边。
- 设置新增「更新 → 查找新版本」，点击在浏览器打开 GitHub 最新 Release 页面（不做后台检查、
  不自动下载）。
- 凭据列表新增行内删除按钮；删除凭据后，引用它的电脑自动回退为默认的直接登录。

### English

- New "Scaling filter" display option: linear (smooth, default) or nearest (sharper, may alias at
  non-integer scales).
- Fixed the fixed-resolution mode being doubled into a 2x session in HiDPI: 1280×720 now means
  1280×720, the same as window mode.
- Fixed-resolution windows are now resizable and the client scales the image to fill them; the window
  aspect ratio is locked to the session so there are no letterbox bars.
- New Settings → Updates → "Find new version" button that opens the latest GitHub release page in the
  browser (no background checks, no automatic downloads).
- The credentials list now has an inline delete button; deleting a credential makes the PCs that
  reference it fall back to the default direct login.

## 1.14.5 — 2026-11-19

### 中文

- 新增证书策略「询问（不信任时警告）」（默认）：证书不受信任或发生变化时由 App 弹出原生警告，
  接受后保存指纹、自动重连，之后不再询问；证书变化会再次询问。
- 删除电脑时一并清除该主机的证书缓存；「清除证书缓存」同时清除已保存的指纹。
- 证书警告跟随 App 语言（中文 / English）。
- 修复拖动改变窗口大小时远程分辨率不跟随（窗口被拉回初始尺寸）。
- 修复退出全屏后窗口没有恢复原尺寸、远程分辨率不变。
- 修复 HiDPI 模式下缩放设置（100% / 125% / 140% …）被强制为 100% 而不生效。
- 新建电脑默认全屏 + HiDPI + 跟随屏幕分辨率；从分组内添加电脑时自动选中该分组。

### English

- New certificate policy "Ask (warn when untrusted)" (default): the app shows a native warning for
  untrusted or changed certificates; accepting stores the fingerprint and reconnects automatically,
  and later connections no longer prompt. A changed certificate prompts again.
- Deleting a PC also removes that host's stored certificate; "Clear certificate cache" now also
  clears the saved fingerprint.
- The certificate warning follows the app language (Chinese / English).
- Fixed the remote resolution not following window resizes (the window was reset to its initial size).
- Fixed leaving fullscreen not restoring the window size and not updating the remote resolution.
- Fixed the scaling setting (100% / 125% / 140% …) being forced to 100% in HiDPI mode.
- New PCs default to fullscreen + HiDPI + follow-screen; adding a PC from a group preselects it.

## 1.14.4 — 2026-11-19

### 中文

- 新增「HiDPI（按逻辑分辨率显示）」选项，全屏 / 窗口 / 固定分辨率三种模式都可用：
  远程桌面按 macOS 逻辑分辨率运行（窗口内截图约等于逻辑尺寸），由客户端放大铺满，
  界面大小与 macOS 一致、带宽明显低于原生分辨率。
- 全屏改为原生 macOS 全屏 Space：Dock 点击 / Mission Control 可以切换到对应连接。
- 支持“不重连、原地改分辨率”：macOS 系统分辨率变化时，通过 Display Control 让服务器
  直接调整会话分辨率（与 mstsc 行为一致），连接状态保持已连接。
- 缩放显示保持宽高比（圆不再被拉伸），并修正相对窗口偏移下的鼠标定位。

### English

- New "HiDPI (render at logical size)" option, available in fullscreen, window and fixed modes:
  the remote desktop runs at the macOS logical resolution and the client scales it up, so the UI
  matches macOS and bandwidth stays much lower than native pixels.
- Fullscreen now uses a native macOS fullscreen Space, so the Dock icon / Mission Control can switch
  to the connection.
- In-place resolution changes: when the macOS display resolution changes, the client asks the server
  to resize the session through Display Control (like mstsc) without reconnecting.
- Scaled output keeps its aspect ratio (no more stretched circles) and mouse mapping is corrected
  for the window offset.

## 1.14.3 — 2026-11-15

### 中文

- H.264 解码改为**完全由操作系统提供**（macOS：VideoToolbox），App **不再随包分发任何 H.264 解码实现**：
  FreeRDP 关闭 `WITH_VIDEO_FFMPEG`，随包的 FFmpeg 去掉 H.264 解码器/parser，只保留 swscale。
- 音频改用 FreeRDP 内置解码（关闭 `WITH_DSP_FFMPEG`），不再依赖 FFmpeg 音频路径。
- 渲染优化：把一次更新里的众多小脏矩形合并为一次纹理上传，窗口视频的上传耗时下降约 40%；
  另外只在还有待处理更新时才合并 present，减少无谓的呈现。
- 许可证说明更新：H.264 专利许可由系统厂商承担，LanRDP 只调用系统接口。

### English

- H.264 decoding is now provided **only by the operating system** (VideoToolbox on macOS); the app no
  longer ships any H.264 decoding implementation. FreeRDP is built with `WITH_VIDEO_FFMPEG=OFF`, and
  the bundled FFmpeg drops the H.264 decoder/parser and keeps only swscale.
- Audio uses FreeRDP's built-in decoders (`WITH_DSP_FFMPEG=OFF`) instead of the FFmpeg audio path.
- Rendering: coalesce the many small dirty rectangles of one update into a single texture upload
  (windowed video upload time drops by ~40%) and only merge presents while more updates are pending.
- Updated the license notes: H.264 patent licensing is covered by the OS vendor; LanRDP only calls
  the system interfaces.

## 1.14.2 — 2026-11-15

### 中文

- 修复使用“直接输入”凭据的电脑在连接时弹出 macOS 钥匙串授权框的问题。
  现在连接时不再自动读取钥匙串：本地密码文件里有密码就直接连接，没有就询问远程密码。
- 密码弹窗会提示“钥匙串里有保存的密码”，并可点“从钥匙串读取”主动读取（只有这一步会让
  macOS 要求钥匙串授权），读完会记入本地密码文件，下次直接连接。
- 密码弹窗的输入框现在有明确的“用户名”“域（可选）”“密码”标签，不再只有占位提示。
- 直接登录默认**不**勾选“保存密码到钥匙串”；不勾选时每次连接都会重新询问
  （以前密码会在本次运行内被记住，断开重连不再询问）。
- 点“清除此电脑保存的密码”时，会一并清理旧版本留下的钥匙串条目。
- 设置里的“关于”改为显示实际的版本号和 build 号，方便确认运行的是哪个测试包。
- 修复画质档传入 `/bpp` 导致 FreeRDP 关闭图形管线（GFX）和 H.264/RemoteFX 的问题：
  任务管理器图表不刷新、视频卡顿/撕裂都由它引起；现在各画质档都会启用 GFX + AVC444。
- FFmpeg H.264 解码改为**自建的 LGPL-only 构建**（`--disable-gpl`，只含 h264 解码与 swscale），
  以动态库随 App 分发；不再依赖 GPL 版 Homebrew FFmpeg。许可证与源码说明见 `THIRD_PARTY_NOTICES.md`。
- 修复视频播放时窗口假死：画面还在动、声音正常，但点击无响应并出现转菊花。
  原因是 SDL 客户端在同一事件里把积压帧一直画到队列为空，主线程回不到事件循环；
  现在每次事件只画一帧，并把堆积的 damage 合并成一次呈现。

### English

- Fixed connecting to a PC with “direct login” credentials showing the macOS Keychain
  authorization panel instead of asking for the remote password. The app no longer reads the
  Keychain automatically while connecting: it uses the local password file when present and
  otherwise asks for the remote password.
- The password prompt now mentions that a password exists in the Keychain and offers an explicit
  “Read from Keychain” action (the only path that may ask macOS for Keychain authorization).
  Once read, the password is stored in the local file so later connections go straight through.
- The prompt now labels the fields “Username”, “Domain (optional)” and “Password” instead of
  relying on placeholder text only.
- “Save password in Keychain” is now unchecked by default for direct logins; with it unchecked
  every connection asks again (previously the password stayed cached for the whole app run).
- “Clear saved password for this PC” now also removes keychain items left behind by older builds.
- Settings → About now shows the real version and build number, so it is obvious which build runs.
- Fixed the quality presets passing `/bpp`, which made FreeRDP skip the Graphics Pipeline,
  H.264/AVC444 and RemoteFX defaults. That was the reason Task Manager graphs did not refresh and
  video stuttered/tore. All presets now keep GFX + AVC444 enabled.
- Bundled a self-built **LGPL-only FFmpeg** (no GPL components; H.264 decode + swscale only) as
  dynamic libraries instead of linking the GPL Homebrew build. See `THIRD_PARTY_NOTICES.md`.
- Fixed the window hanging during video playback (picture and audio keep running, but clicks stop
  working and macOS shows the spinning beachball). The SDL client used to drain the whole damage
  queue inside one event handler, so the main thread never returned to the event loop. It now
  paints one frame per event and merges queued damage into a single present.

## 1.14.1 — 2026-11-13

### 中文

- 修复右 Shift 组合键被 FreeRDP 客户端快捷键截获的问题：
  右 Shift+D 会直接断开连接，右 Shift+G / 右 Shift+R 打不出对应的大写字母，
  右 Shift+M 会把窗口最小化。
- 客户端快捷键的修饰键从“单独的右 Shift”改为“左 Ctrl + 左 Alt”，
  正常输入大写字母不再被截获；全屏切换等快捷键相应变为左 Ctrl + 左 Alt + 按键。

### English

- Fixed right Shift combinations being captured by the FreeRDP client shortcuts:
  right Shift+D disconnected the session, right Shift+G/R swallowed the capital letters,
  and right Shift+M minimized the window.
- Client shortcuts now require left Ctrl + left Alt instead of a lone right Shift, so typing
  capital letters always reaches the remote desktop. Fullscreen and the other shortcuts
  become left Ctrl + left Alt + key.

## 1.14 — 2026-11-11

### 中文

- 新增每台 PC 的画质档：自动 / 高质量 / 平衡 / 省流量，默认自动。
- 自动档在连接前探测 RTT、抖动和路径类型；VPN/公网最高使用平衡，不确定时回退平衡。
- 手动选择后按手动档位连接；新建 PC 默认自动。
- 高质量：`/network:lan`、32bpp；平衡：`/network:auto`、24bpp；省流量：`/network:wan`、16bpp、NSC、关闭壁纸/主题/菜单动画。
- 修复窗口模式连接时指定分辨率被可见桌面大小覆盖的问题。
- 画质档在部分服务器上看不出差异，记录在 `KNOWN_ISSUES.md`。
- 左侧新增“最常访问”，按累计访问次数排序，可在设置中隐藏。
- 未分组 PC 自动归入“未分组”虚拟分组。
- 单击 PC 卡片显示选中样式，双击仍然连接。
- 支持把 PC 拖放到左侧分组或“未分组”；右键菜单也提供“移动到分组”。

### English

- Added per-PC quality presets: Auto / High quality / Balanced / Data saver, default Auto.
- Auto probes RTT, jitter, and path type before connecting; VPN/public connections are capped at Balanced, with Balanced as the fallback.
- Manual selections are remembered per PC; new PCs default to Auto.
- High: `/network:lan`, 32bpp; Balanced: `/network:auto`, 24bpp; Data saver: `/network:wan`, 16bpp, NSC, wallpaper/themes/menu animations disabled.
- Fixed the specified resolution being replaced by the visible desktop size in windowed mode.
- Quality presets may look identical on some servers; documented in `KNOWN_ISSUES.md`.
- Added “Most visited” in the sidebar, sorted by total connection count; can be hidden in Settings.
- Ungrouped PCs are collected under the virtual “Ungrouped” group.
- Clicking a PC card highlights it; double-click still connects.
- Drag a PC onto a sidebar group or “Ungrouped”; the context menu also has “Move to group”.

## 1.13 — 2026-11-09

### 中文

- 中英双语界面：跟随系统 / 简体中文 / English。
- 设置页可切换语言，立即生效。
- 主要界面、表单、错误提示和弹窗完成英文翻译。
- 新增英文 README：`README.en.md`。

### English

- Bilingual UI: Follow System / Simplified Chinese / English.
- Language can be switched in Settings and takes effect immediately.
- Translated the main UI, forms, errors, and dialogs into English.
- Added an English README: `README.en.md`.

## 1.12 — 2026-11-09

### 中文

- 钥匙串条目标签改为可读名称，例如 `LanRDP: Office-PC`、`LanRDP: Laptop`。
- 钥匙串描述区分共享凭据和单机密码。
- 设置页新增“打开钥匙串访问”。

### English

- Keychain items now have readable labels, such as `LanRDP: Office-PC` and `LanRDP: Laptop`.
- Keychain descriptions distinguish shared credentials from per-PC passwords.
- Added “Open Keychain Access” to Settings.

## 1.11 — 2026-11-09

### 中文

- 全屏切回窗口时按可见桌面恢复，避开 Dock 和菜单栏。
- 同时处理 FreeRDP 快捷键退出和 macOS 原生全屏退出。
- 显式发送 100% DPI，修复远程桌面图标异常放大。
- 新增“使用可见桌面（不含 Dock）”按钮。

### English

- Restoring from full screen now uses the visible desktop, avoiding the Dock and menu bar.
- Handles both FreeRDP's fullscreen shortcut and native macOS fullscreen exit.
- Sends an explicit 100% DPI to fix oversized remote desktop icons.
- Added “Use visible desktop (excluding Dock)”.

## 1.10 — 2026-11-09

### 中文

- PC 增加“管理员会话（/admin）”选项，等价于 `mstsc /admin`。
- 适用于安装了 RDS 角色但没有可用 CAL 的服务器。

### English

- Added an “Admin session (/admin)” option per PC, equivalent to `mstsc /admin`.
- Useful for RDS servers without an available CAL.

## 1.9 — 2026-11-09

### 中文

- 隐藏 FreeRDP 自带的连接进度小窗。
- 主 RDP 窗口先隐藏，等首帧画面绘制完成后再显示，去掉黑屏闪窗。

### English

- Hid FreeRDP's built-in connection progress window.
- Kept the main RDP window hidden until the first frame is painted, removing the black flash.

## 1.8 — 2026-11-09

### 中文

- 增加 RDP 许可/传输阶段失败检测。
- 失败弹窗不再依赖进程退出码。
- 错误提示改为简短分类，原始日志通过“查看日志”打开。

### English

- Added detection for RDP licensing/transport failures.
- Failure alerts no longer depend on the process exit code.
- Error alerts are now short and categorized; raw logs are available via “View log”.

## 1.7 — 2026-11-09

### 中文

- 连接失败提示按登录失败、端口拒绝、超时、证书变化、TLS 失败分类。
- 弹窗不再直接贴大段 FreeRDP 日志。

### English

- Connection errors are categorized as login failure, port refused, timeout, certificate change, or TLS failure.
- Dialogs no longer dump long FreeRDP logs.

## 1.6 — 2026-11-08

### 中文

- 默认证书策略改为“忽略证书错误”，不再弹首次信任提示。
- README 改为“局域网 RDP 的 macOS 小工具”，补充广域网说明。
- 新增 Universal 构建（Apple Silicon + Intel）。

### English

- Changed the default certificate policy to “Ignore certificate errors”; no trust prompt.
- Updated README to describe LAN/WAN use.
- Added a Universal build (Apple Silicon + Intel).

## 1.5 — 2026-11-08

### 中文

- 增加 MIT License，版权人 `xiaodaoatwc`。
- App 和 DMG 内包含许可证。

### English

- Added the MIT License, copyright `xiaodaoatwc`.
- Bundled the license in the app and DMG.

## 1.4 — 2026-11-08

### 中文

- App 内打包第三方许可证和 FreeRDP 修改说明。
- 生成 FreeRDP 修改补丁。
- 初始化本地 Git 仓库和 bare remote。

### English

- Bundled third-party licenses and FreeRDP modification notices.
- Added FreeRDP modification patches.
- Initialized the local Git repository and bare remote.

## 1.3 — 2026-11-08

### 中文

- 修复已保存密码仍被 FreeRDP 多次询问的问题。
- 使用 `FREERDP_ASKPASS` 临时助手在每次认证提示时提供密码。
- 增加 0600 本地密码 fallback，避免钥匙串反复授权。

### English

- Fixed repeated password prompts when a password was already saved.
- Added a temporary `FREERDP_ASKPASS` helper that answers every authentication prompt.
- Added a 0600 local password fallback to avoid repeated Keychain authorization.

## 1.2 — 2026-11-08

### 中文

- 修复窗口模式启动时闪全屏、全屏初始分辨率和任务栏显示异常。
- 增加常用分辨率预设和“使用当前屏幕”。
- 缩放增加 125%、150%、175%、200%。

### English

- Fixed fullscreen flashes, initial fullscreen resolution, and taskbar issues.
- Added common resolution presets and “Use current screen”.
- Added 125%, 150%, 175%, and 200% scaling.

## 1.1 — 2026-11-08

### 中文

- 支持不创建共享凭据，直接输入用户名和密码。
- 修复正常退出远程桌面后误报连接失败。
- 增加证书缓存清理。

### English

- Added direct username/password login without creating a shared credential.
- Fixed false connection errors after closing a remote desktop window normally.
- Added certificate cache clearing.

## 1.0 — 2026-11-08

### 中文

- 初始版本：PC 管理、分组、共享凭据、FreeRDP 连接、显示设置和文件夹共享。

### English

- Initial release: PC management, groups, shared credentials, FreeRDP connections, display settings, and folder sharing.
