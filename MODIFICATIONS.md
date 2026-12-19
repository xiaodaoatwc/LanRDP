# FreeRDP 3.33.0 修改说明

LanRDP 分发的 `sdl-freerdp` 基于 FreeRDP 3.33.0，包含以下本地修改。
这些修改仅用于 macOS 桌面兼容性和密码提示行为，不改变 RDP 协议实现。

## 1. `client/SDL/SDL3/sdl_utils.cpp`

- **修改**：把 `SDL_EVENT_WINDOW_SETTINGS_CHANGED`、`SDL_EVENT_GAMEPAD_CAPSENSE_*`、
  `SDL_EVENT_NOTIFICATION_ACTION_INVOKED` 的编译条件从 SDL 3.4.20 改为 SDL 3.5.0。
- **原因**：FreeRDP 3.33.0 假定 SDL 3.5 的事件常量，但当前构建使用 SDL 3.4.20；
  这些事件只用于日志名称映射，不影响连接。

## 2. `client/SDL/SDL3/sdl_window.cpp`

- **修改**：macOS 上 `SdlWindow::query` 和 `SdlWindow::rect` 直接使用
  `SDL_GetDesktopDisplayMode` / `SDL_GetDisplayBounds`，不再创建 64×64 的 dummy
  window 并调用 `SDL_SetWindowFullscreen(true)`。
- **原因**：dummy 窗口在 macOS 上会短暂进入全屏，造成窗口模式“闪一下全屏”，
  并可能让全屏会话拿到错误的初始显示器尺寸。

## 3. `client/SDL/SDL3/dialogs/sdl_dialogs.cpp`

- **修改**：`sdl_authenticate_ex` 在每次密码为空时都允许 `FREERDP_ASKPASS`
  或 `/from-stdin` 提供密码，不再受 `credentialsRead` 标志限制。
- **原因**：NLA 和后续登录阶段可能多次请求凭据。原逻辑只允许第一次从
  askpass/stdin 读取，后续会弹 SDL 密码框，导致用户重复输入。

## 4. `client/SDL/SDL3/sdl_context.cpp`

- **修改**：macOS 上创建主 RDP 窗口时默认隐藏；等待连接完成、并且收到第一帧实际画面后，
  先在隐藏状态下绘制，再调用 `SDL_ShowWindow`。
- **原因**：原来窗口先显示、后绘制，会先出现一个小黑窗/黑屏首帧。
- **配套**：LanRDP 启动参数增加 `-sdl-connection-dialog`，关闭 FreeRDP 自带的连接进度小窗；
  错误改由 LanRDP 自己弹出。

## 5. `client/SDL/SDL3/sdl_window.cpp`（全屏恢复窗口）

- **修改**：macOS 上从全屏切回窗口时，用 `SDL_GetDisplayUsableBounds` 取可见桌面，
  扣除窗口边框后设置窗口大小和位置。
- **原因**：原来的恢复尺寸可能覆盖 Dock（Dock 在左/右/下都会发生）。

## 6. `client/SDL/SDL3/sdl_disp.cpp`

- **修改**：收到 `SDL_EVENT_WINDOW_LEAVE_FULLSCREEN`（包括 macOS 原生全屏退出）时，
  调用 `SdlWindow::fitToUsableBounds()`。
- **原因**：只改 `fullscreen(false)` 覆盖不到 macOS 绿色按钮/原生全屏退出路径，
  这条事件路径同样需要把窗口限制在可见桌面内。

## 7. `client/SDL/SDL3/sdl_window.cpp`（只在实际退出全屏时调整窗口）

- **修改**：`fullscreen(false)` 只在窗口原本处于全屏状态时才调用 `fitToUsableBounds()`。
- **原因**：FreeRDP 初始化窗口模式时也会调用一次 `setFullscreen(false)`；原来的实现会把
  `/w`、`/h` 指定的窗口尺寸直接改成可见桌面大小，导致指定分辨率失效。

## 8. `client/SDL/SDL3/sdl_input.cpp`（客户端快捷键修饰键）

- **修改**：`SDL_KeyModMask` 的默认值从 `KMOD_RSHIFT` 改为 `KMOD_LCTRL` + `KMOD_LALT`。
- **原因**：FreeRDP 默认把单独的右 Shift 当作客户端快捷键修饰键，导致右 Shift 无法用于
  输入大写字母：右 Shift+D 会直接断开连接（`SDL_Disconnect`），右 Shift+G / 右 Shift+R
  被 `SDL_Grab` / `SDL_Resizeable` 截获所以打不出字母，右 Shift+M 会最小化窗口
  （`SDL_Minimize`）。改成左 Ctrl+左 Alt 后，正常打字不会再触发客户端快捷键。
- **注意**：快捷键判断是 `(mod & mask) == mask`，不能写聚合的 `KMOD_CTRL` / `KMOD_ALT`
  （它们同时包含左右两侧的位，真实按键永远匹配不上）；必须写左右具体的 `KMOD_LCTRL`、
  `KMOD_LALT`。因此右 Ctrl / 右 Alt 不会触发快捷键，会正常发送到远程桌面。

## 9. `client/SDL/SDL3/sdl_freerdp.cpp`（视频播放时窗口卡死）

- **修改**：`SDL_EVENT_USER_UPDATE` 每次事件只绘制一帧；如果同一事件期间已经堆积了更多
  damage，就把它们合并成一个外接矩形一次画完。
- **原因**：原来的实现用 `do { pop(); draw(); } while (!empty)` 把队列画空。服务器持续发帧
  （视频播放）时，主线程长期停在这个事件处理里，SDL 的鼠标/窗口事件得不到分发：远程画面还在动，
  但点击无效而且出现转菊花。改成“一事件一帧”后主线程能回到事件循环处理输入。

## 10. `client/common/cmdline.c`（`/bpp` 不应关闭图形管线）

- **修改**：`prepare_default_settings` 里解析 `/bpp` 时不再把 `garg` 置为 TRUE。
- **原因**：一旦命令行出现 `/gfx`、`/rfx` 或 `/bpp`，FreeRDP 就跳过“自动启用图形管线、
  H.264/AVC444 和 RemoteFX”的默认逻辑。LanRDP 的画质档总会传 `/bpp`，于是 **GFX 和 H.264
  被静默关掉**：服务器只能退回位图/Progressive，表现为任务管理器图表不刷新、视频卡顿撕裂；
  即使构建里带了 FFmpeg H.264 也用不到。`/bpp` 只是色深选项，不应算作“显式选择了编解码器”。

补丁文件位于 `patches/`，可在 FreeRDP 源码根目录执行：

```bash
patch -p1 < patches/0001-sdl-utils-sdl3420.patch
patch -p1 < patches/0002-macos-display-query.patch
patch -p1 < patches/0003-askpass-repeated.patch
patch -p1 < patches/0004-sdl-context-hidden-window.patch
patch -p1 < patches/0005-sdl-window-usable-bounds.patch
patch -p1 < patches/0006-sdl-disp-native-fullscreen-exit.patch
patch -p1 < patches/0007-sdl-window-fullscreen-only.patch
patch -p1 < patches/0008-sdl-input-hotkey-modifier.patch
patch -p1 < patches/0009-sdl-bounded-frame-draw.patch
patch -p1 < patches/0010-bpp-keeps-gfx-defaults.patch
patch -p1 < patches/0011-sdl-coalescing-yuv-overlay-vt-hw.patch
patch -p1 < patches/0012-logical-resolution-fullscreen-space.patch
```

## 11. SDL 渲染合并、VideoToolbox 硬件解码提示、可选 YUV 叠加

- **修改**：
  - `client/SDL/SDL3/sdl_context.cpp`、`sdl_window.cpp/.hpp`：一次更新内的脏矩形超过 32 个时
    合并成包围盒，一次 `SDL_UpdateTexture` 代替几十次小调用；仅在还有未处理更新时才合并 present；
  - `libfreerdp/codec/h264_videotoolbox.c`：显式请求硬件解码
    （`kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder`），并在建会话时记录
    一次是否使用硬件解码；
  - 可选的 AVC420 YUV 叠加渲染（`avc420_decompress_yuv` / `rdpGdi::avcYuvOverlay`），
    **默认关闭**，需环境变量 `LANRDP_AVC_YUV=1` 才启用；实验特性，未验证稳定。
- **原因**：窗口视频时每秒 1000+ 次小矩形上传，每次调用开销把有效带宽从 ~4.8GB/s 拖到 ~2.6GB/s；
  Apple Silicon 的 H.264 硬解需要显式提示才更有保障。
- **效果**：窗口视频上传耗时 72 → 43 ms/s（-40%），全屏 52 → 42 ms/s（-20%）。

## 12. 逻辑分辨率显示、原生全屏 Space、动态分辨率换算

- **修改**：
  - `client/SDL/SDL3/sdl_context.cpp`：全屏窗口改为先创建普通可缩放窗口、显示第一帧后再进全屏，
    让 macOS 使用**原生全屏 Space**（Dock / Mission Control 可以切换过去）；
  - 逻辑分辨率模式（`LANRDP_LOGICAL_MONITOR=1`）：强制本地缩放，缩放时保持宽高比、居中，
    并把窗口偏移同时用于绘制和输入换算；
  - `client/SDL/SDL3/sdl_disp.cpp`：Display Control 上报的显示器尺寸按 SDL 的窗口显示缩放
    换算成逻辑分辨率（Retina 2x → 除以 2），系统分辨率变化时原地调整会话分辨率。
- **原因**：高分屏上让远程桌面按 macOS 逻辑分辨率显示（Windows 截图 ≈ 逻辑尺寸、带宽低），
  同时支持 mstsc 那样的“不重连原地改分辨率”。
- **兼容性**：仅在该模式开启时生效，默认行为不变。

## 13. 证书提示交给主 App、窗口缩放跟随、全屏退出还原、DPI 缩放全模式生效

- **修改**：
  - `client/SDL/SDL3/dialogs/sdl_dialogs.cpp/.hpp`：证书校验失败时把主机、端口、主题、颁发者、
    指纹写入 `LANRDP_CERT_FILE` 并中止连接（由主 App 弹原生警告）；SDL 对话框文本与按钮
    按 `LANRDP_LANG` 本地化；显示前激活 App；
  - `client/SDL/SDL3/sdl_disp.cpp`：新增 1 秒尺寸轮询（macOS 全屏 Space 在系统分辨率变化时
    可能不产生窗口事件）；离开全屏时不再强制拉成可用区域，交给 SDL 恢复进入全屏前的尺寸；
  - `client/SDL/SDL3/sdl_context.cpp`：动态分辨率开启时跳过 `resizeToScale()`，避免窗口尺寸
    被拉回初始值导致会话分辨率回弹；
  - 主 App：证书警告改为 `NSAlert`（置顶），接受后保存 `sha256:` 指纹并在后续连接传入
    `/cert:fingerprint:sha256:<指纹>`；DPI 缩放（100/125/140…）在 HiDPI 模式下同样生效。
- **原因**：SDL 证书对话框是独立进程窗口，无法可靠置顶；拖动窗口时 `resizeToScale()` 会把窗口
  弹回初始尺寸；HiDPI 模式曾写死 `/scale:100`，导致缩放设置无效。
- **效果**：证书警告始终前置并可记住选择；窗口/全屏尺寸变化会同步远程分辨率；缩放档位生效。

## 14. 缩放滤波、固定分辨率窗口缩放、更新入口

- **修改**：
  - `client/SDL/SDL3/sdl_window.cpp`：按 `LANRDP_FILTER` 选择画面放大滤镜（线性/最近邻）；
    固定分辨率时用 `SDL_SetWindowAspectRatio` 锁定窗口宽高比，避免缩放后出现黑边；
  - `client/SDL/SDL3/sdl_disp.cpp`：按 `LANRDP_FIXED_SIZE` 把 Display Control 上报的布局
    固定为设置的分辨率，窗口缩放只做本地放大；
  - `client/SDL/SDL3/sdl_context.cpp`：`LANRDP_SCALE_TO_WINDOW` 下允许窗口缩放、强制本地缩放，
    并跳过 `resizeToScale()` 以免窗口被拉回初始尺寸；
  - 主 App：显示设置新增「缩放滤波」；固定分辨率不再乘显示倍数；设置新增「查找新版本」
    （打开 GitHub 发布页）；凭据列表新增行内删除按钮，删除后引用它的电脑回退为默认直接登录。
- **原因**：用户需要自行选择放大滤镜；固定分辨率此前会被 HiDPI 放大成 2 倍会话尺寸；
  凭据只能通过右键菜单删除、不易发现。
- **效果**：固定分辨率 1280×720 与窗口模式一致；窗口等比缩放无黑边；删除凭据有明确入口。

## 15. 全屏转场安全、HiDPI 首帧逻辑分辨率

- **修改**：
  - `client/SDL/SDL3/sdl_window.cpp`：不再用 `SDL_SetWindowAspectRatio(0, 0)` 清空宽高比
    （SDL 会转成 `setContentAspectRatio:NSMakeSize(0,0)`，macOS 在退出全屏转场中会 trap）；
    新增 `LANRDP_WINDOW_SIZE`，把窗口的点尺寸与初始桌面尺寸解耦；
  - `client/SDL/SDL3/sdl_disp.cpp/.hpp`：进入/退出全屏时不再立即操作窗口，
    记录事件时间并等待 Space 转场结束（2 秒冷却），由主线程空闲轮询再更新布局；
  - `client/SDL/SDL3/sdl_freerdp.cpp`：主事件循环空闲时调用显示轮询（替代定时器线程）；
  - 主 App：HiDPI 窗口/固定模式连接时用逻辑尺寸作为初始桌面，窗口点尺寸单独传入，
    首帧即为目标分辨率。
- **原因**：固定分辨率的宽高比约束在非固定窗口上也被设置，触发 AppKit 全屏转场 trap；
  HiDPI 先用物理像素建会话再由 Display Control 切换，启动时可见一次分辨率跳变。
- **效果**：全屏进出不再卡死/崩溃；HiDPI 窗口模式启动无高分辨率闪动。

## 16. RDP UDP 传输、自适应呈现合并、HiDPI 全屏首帧

- **修改**：
  - 构建：启用 `WITH_RDPEUDP=ON`，客户端支持 MS-RDPEUDP/MS-RDPEMT 的可靠 UDP 隧道；
  - `libfreerdp/core/multitransport.c`：记录 UDP 请求/建立/就绪/失败日志，便于确认实际传输方式；
  - `client/SDL/SDL3/sdl_context.cpp`：HiDPI 模式下连接前把初始桌面尺寸设为逻辑尺寸
    （窗口/固定用 `LANRDP_WINDOW_SIZE`，全屏用 SDL 显示 bounds），首帧即为目标分辨率；
    自适应呈现合并：按积压的待处理更新数量决定是否跳过中间呈现（≥2 时 8ms、≥8 时 33ms）；
  - `client/SDL/SDL3/sdl_window.cpp/.hpp`：呈现间隔可配置（默认 8ms，积压时 33ms）；
  - 主 App：新增 UDP 传输模式选择（关闭 / 仅动态通道 / 全部通道）、「极低带宽」画质、
    移除常用分辨率里的 HiDPI 50%/75% 预设。
- **原因**：中转 VPN/高延迟链路上 TCP 受队头阻塞影响，UDP 可降低操作延迟；HiDPI 全屏
  首帧按物理像素建立会先高分辨率再切换；早期 HiDPI 预设已与逻辑分辨率模式重复。
- **效果**：UDP 可用时优先走 UDP 并自动回退 TCP；全屏启动不再闪一次分辨率；积压时减少呈现次数。

## 17. 缩放渲染的细线条纹修复

- **修改**：
  - `client/SDL/SDL3/sdl_window.cpp/.hpp`：缩放模式下改为**整帧一次绘制**（一个四边形），
    纹理仍只上传脏区域；脏矩形目标边界按绝对边缘取整，源区域外扩 1 像素；
  - `client/SDL/SDL3/sdl_context.cpp`：缩放绘制调用改为 `drawScaledFull`；
  - `libfreerdp/codec/h264.c`：AVC420/AVC444 局部更新的解码区域四周各扩 1 像素后再复制，
    避免服务器矩形未覆盖完整变化区域时留下旧行/旧列。
- **原因**：线性放大在脏矩形边缘会采样到未上传的旧纹理像素，局部更新后表现为一条细横/纵线，
  下一次重绘才消失；AVC 局部解码复制也有同样的边缘问题。
- **效果**：HiDPI 与固定分辨率缩放下不再出现细条纹；脏区域上传量不变，仅多一次全屏绘制。

## 18. 失焦释放按键、AVC 区域外扩回退

- **修改**：
  - `client/SDL/SDL3/sdl_input.cpp/.hpp`：记录当前按下的键，窗口失去焦点时逐个发送 key-up；
  - `client/SDL/SDL3/sdl_context.cpp`：在 `SDL_EVENT_WINDOW_FOCUS_LOST` 时调用上述释放；
  - `libfreerdp/codec/h264.c`：撤销第 17 项中对 AVC420/AVC444 解码区域的外扩。
- **原因**：macOS 在 Cmd（映射为 Windows 键）按下时切换焦点，key-up 不会送到远端，
  Windows 认为 Win 键一直按着，随后输入 `l` 触发 Win+L 锁屏；AVC420 色度 2×2 下采样，
  区域外扩 1 像素后 `left/top` 变奇数，色度偏移取整错位，局部更新边缘出现绿色线条。
- **效果**：切走再切回后修饰键不再卡住；视频画面不再出现绿线，细条纹仍由整帧绘制修复。

## 19. 剪贴板文件方向限制

- **修改**：主 App 在启用剪贴板时传入 `/clipboard:files-to:remote`：
  文本双向，文件仅允许本机 → 远程；不再把远端文件作为 file promise 放到 macOS 剪贴板。
- **原因**：全屏远程复制大文件后切回 macOS，系统/客户端自身的剪贴板同步会解析远端文件
  promise 并开始下载，占满带宽导致会话假死；该行为无法在不改 FreeRDP 文件 promise 实现
  （NSFilePromiseProvider）的情况下完全消除。
- **效果**：远端内部复制/粘贴不再触发任何文件传输；文本双向正常；本机文件可粘贴到远端；
  远端文件需通过共享文件夹传输。

## 20. File Provider 剪贴板：远端文件按需传输

- **修改**：
  - `client/SDL/SDL3/sdl_clip.cpp/.hpp`：新增与主 App 的 Unix socket IPC
    （`LANRDP_CLIPBOARD_SOCKET`），发送文件列表（`FILES/ITEM`）与会话标记（`SESSION`），
    接收 `FETCH` 按需下载后回 `PATH`；远端文件 offer 改为空闲循环延迟重试（`poll()`，最多 60 次），
    不再阻塞主线程；文件类 MIME 在 App 托管剪贴板时不写入 SDL 剪贴板；
  - `client/SDL/SDL3/sdl_freerdp.cpp`：空闲循环调用 `sdlClip::poll()`；
  - `client/common/client_cliprdr_file.c`：`cliprdr_file_context_set_local_clipboard_data`
    在 `LANRDP_CLIPBOARD_SOCKET` 设置时只解析文件列表、不写 macOS 剪贴板（由主 App 托管）；
    新增文件树入口 API（`entry_count` / `entry_info` / `fetch_entry`）与 pasteboard marker 查询；
  - `client/common/client_cliprdr_file_apple.m/.h`：自有 offer 时 `get_file_urls` / `get_uri_list`
    跳过读取，新增 pasteboard 会话标记检查；
  - `include/freerdp/client/client_cliprdr_file.h`：导出文件树入口 API。
- **原因**：需要对齐微软远程桌面「复制时不传输、粘贴时才传输」的行为。主 App 用 File Provider
  扩展把远端文件暴露为无数据占位文件，客户端只在复制时取文件列表、粘贴时才按需下载，
  因此要通过 socket 与主 App 协作，并让客户端不提前写 macOS 剪贴板。
- **效果**：远端 → macOS 的文件/文件夹复制按需传输；文本双向；粘贴出的文件/文件夹权限正常。
  已知限制：两个远程窗口之间粘贴多个文件夹暂不支持。

## 21. 跨窗口多文件夹剪贴板

- **修改**：
  - `Sources/FileProviderBridge.swift`：发布远端文件 offer 前，按层级递归枚举并等待所有
    File Provider 目录的子项物化（`materializeChildren`），让 POSIX `readdir` 能看到完整目录树；
    另在 App Group 的 `clipboard/mirror/<generation>` 下创建一棵**真实目录 + 指向 File Provider
    占位文件的符号链接**的镜像树，并通过原子切换的 `mirror/current` 暴露；旧 generation 延迟清理；
  - `Sources/Store.swift`：启动会话时传入 `LANRDP_CLIPBOARD_MIRROR` 指向上述 `mirror/current`；
  - `patches/0020-clipboard-cross-session-folders.patch`：
    - `client/SDL/SDL3/sdl_clip.cpp`：本机 → 远端的文件列表改用
      `cliprdr_file_context_get_transfer_uri_list`，而不是直接读取占位目录；
    - `client/common/client_cliprdr_file.c` 与
      `include/freerdp/client/client_cliprdr_file.h`：新增 transfer URI list API；
    - `client/common/client_cliprdr_file_apple.m/.h`：当 macOS 剪贴板带 LanRDP 会话标记时，
      把 pasteboard 的顶层文件名映射到镜像树，并将 `current` 解析到具体 generation（同一顶层
      名称的新 offer 也会触发列表更新）；镜像缺失或不匹配时回退到原始 File Provider 路径；
      同时去掉目录 URL 末尾的 `/`（WinPR 的 `FindFirstFile` 按路径查找时会把尾部斜杠当成
      空文件名，Finder 或 Microsoft Remote Desktop 复制出的文件夹因此无法生成文件列表）。
- **原因**：File Provider 占位目录是「按需枚举」的，另一个窗口用 POSIX `readdir` 读取多个顶层
  文件夹时可能拿到不完整或顺序不一致的目录列表；而生成文件描述符列表与生成文件内容列表是
  两次独立遍历，顺序不一致会让远端按错误索引取文件。真实目录加符号链接的镜像树可稳定枚举，
  符号链接仍把内容读取交给 File Provider，因此不会提前下载。
- **效果**：两个远程窗口之间可以复制/粘贴多个文件夹（含子目录）；文件内容仍在远端请求时才传输；
  单个文件夹、文件、文本的跨窗口复制以及远端 → macOS 的按需粘贴保持原有行为。

## 附：SDL3 3.4.20 修改

- **修改**：`src/video/cocoa/SDL_cocoaclipboard.m` 的 `GetMimeTypes` 先把剪贴板每个 item 的类型
  快照到 `NSMutableArray`，再统一计数和拷贝，不再分两次读取 `[item types]`
  （`patches/sdl-0001-clipboard-mime-snapshot.patch`）。
- **原因**：`NSPasteboardItem` 可能由 lazy provider 支撑，类型列表在两次遍历之间变化时，
  按第一次计数分配的数组会在第二次填充时留下 NULL，随后 `SDL_SaveClipboardMimeTypes`
  对 NULL 调用 `SDL_strdup` 崩溃（切换回远程窗口触发 `windowDidBecomeKey` 时发生）。
- **效果**：切回远程窗口时不再因剪贴板类型解析崩溃；对外的剪贴板类型内容不变。

修改日期：2026-11-08，2026-11-13 增补第 8 项，2026-11-15 增补第 9、10、11 项，
2026-11-17 增补第 12 项，2026-11-19 增补第 13 项，2026-11-20 增补第 14 项，
2026-11-24 增补第 15 项，2026-11-30 增补第 16 项，2026-12-07 增补第 17、18 项，
2026-12-14 增补第 19 项，2026-12-18 增补第 20 项，2026-12-19 增补第 21 项。
