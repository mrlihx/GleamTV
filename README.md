# GleamTV

Flutter 电视直播客户端，支持 Android 手机、iPhone 与 Android TV／电视盒子。内置 79 个频道，支持自定义 M3U 源、节目单、回看与时移。

## 界面预览

### 手机

| 首页 | 竖屏播放 | 频道列表 |
|---|---|---|
| <img src="docs/screenshots/mobile-home.png" width="250" /> | <img src="docs/screenshots/mobile-player-portrait.png" width="250" /> | <img src="docs/screenshots/mobile-player-channels.png" width="250" /> |

| 节目单 | 我的 | 自定义源弹窗 |
|---|---|---|
| <img src="docs/screenshots/mobile-epg.png" width="250" /> | <img src="docs/screenshots/mobile-me.png" width="250" /> | <img src="docs/screenshots/mobile-import-dialog.png" width="250" /> |

| 全屏播放 | 全屏节目单 |
|---|---|
| <img src="docs/screenshots/mobile-player-fullscreen.png" width="420" /> | <img src="docs/screenshots/mobile-player-fullscreen-epg.png" width="420" /> |

### Android TV

| 频道墙 | 遥控器焦点 | 播放页 | 频道列表 |
|---|---|---|---|
| <img src="docs/screenshots/android-tv-wall.png" width="420" /> | <img src="docs/screenshots/android-tv-focus.png" width="420" /> | <img src="docs/screenshots/android-tv-player.png" width="420" /> | <img src="docs/screenshots/android-tv-channel-drawer.png" width="420" /> |

## 频道与节目单

- **频道分类**：央视（23 个）/ 卫视（32 个）/ 地方（24 个）/ 收藏（有自定义源时另有自定义）；打开列表自动定位当前频道所属分类并滚动到当前频道。
- **频道台标**：70 个内置频道使用本地 PNG 台标，其余回退文字徽标。
- **节目单**：央视、卫视频道可查看过去 6 天至未来 3 天；自动选中今天并定位正在直播的节目，标出直播中 / 即将播出 / 已播出。
- **回看**：点已播完且官方允许回看的节目，`playbacktime = 节目开始时间`，并追加 `endtime = 节目结束时间` 获取整段 VOD 清单；播放页显示“回看中 · HH:mm 起”和“看直播”。
- **时移**：点正在直播的节目，`playbacktime = 现在 - 5 分钟`，不追加 `endtime`；播放页显示“时移中”。
- 版权保护的加密回看（如 SM4-CBC）会直接提示“该频道回看受版权保护”，不把密文交给播放器。

## 播放链路

### 央视频道（23 个）与卫视频道（32 个）

两类频道共用央视频取流链路；Android 与 iOS 共用纯 Dart 取流实现，不依赖原生库：

1. 用纯 Dart cKey（`lib/data/ysp_live_ckey.dart`）请求 `liveinfo.ysp.cctv.cn`（`defn=fhd`）。
2. 校验清单和首个分片；真直播 CDN 返回 403 时自动改用 10 秒时移 playback CDN（`playbacktime=now-10`）。
3. 回看 / 时移走同一接口并传入节目 `playbacktime`，回看额外追加 `endtime`；不会再退回 10 秒时移或 BK。
4. 本机回环清单网关清洗播放器不支持的 `EXT-X-KEY` 标签、改写绝对地址；签名过期时自动重新取流刷新。
5. 主线路不可用时回退 BK 明文线路（仅直播）。

`tool/probe_sources.dart` 可在桌面命令行运行，用于批量探测内置源（走与 App 相同的完整取流链路，需要网络）。

### 江苏台（9 个）

荔枝 TV：本地计算 `txSecret` 短时签名，带 Referer / User-Agent 请求 HLS。

### 地方直连（15 个）

使用内置公开 HLS 地址；部分上游地址可能已失效或带过期 token。

### 重试与恢复

取流或播放失败后后台自动重试 3 次（0.65s → 1.3s → 1.95s 退避），期间不弹错误框；仍失败才显示“信号暂时不可用”面板并注明“已自动重试 3 次”。手动重试会重新生成签名；回看重试保持同一个 `playbacktime / endtime`。

## 电视端

带 `android.software.leanback` 声明的设备进入电视端入口：

- 打开后自动播放上次成功观看的频道；首次安装进入频道墙。
- 从播放页返回后，频道墙自动滚动并聚焦到刚才播放的频道（含上下换台后的频道）。
- 播放页直接全屏，频道列表默认隐藏，按菜单键从左侧滑出；抽屉收窄，分类竖排在左侧并自动定位当前频道。
- 频道墙顶部分为全部 / 央视 / 卫视 / 地方 / 收藏 / 自定义，右上角可进入设置。

手机 / 平板使用底部导航外壳（宽屏平板自动切换侧边栏）；无 Leanback 声明的 AOSP 盒子使用宽屏响应式界面，不自动播放上次频道。

## 运行与构建

环境：Flutter 3.47.6（Dart 3.13.5）、Xcode 27+、Android SDK 36、JDK 17+。

```bash
flutter pub get
flutter run                          # 连接手机 / 模拟器后运行
flutter test                         # 本地测试
dart run tool/probe_sources.dart all # 用 BK 备用线路探测内置源（需要网络）
dart run tool/epg_probe.dart         # 查看当前 EPG 数据（需要网络）

flutter build apk --release
flutter build ios --no-codesign     # 真机安装需配置自己的开发团队签名
```

调试参数：`--route=/me` 直达“我的”；`--route=/watch/zjws --dart-define=GLEAMTV_CONTROLS_SECONDS=120` 延长控制条显示；`--dart-define=GLEAMTV_FORCE_TV=true` 在平板上预览电视端频道墙（旧的 `LIUGUANG_*` 变量名仍兼容）。

## 平台与限制

- Android 最低 7.0（API 24）；发布包包名 `com.gleam.tv`，使用长期固定的 release 签名。模拟器用 x86_64，电视盒子主要是 ARM，已包含 32 位 ARM。
- iOS 最低 15.0；真机安装需配置自己的开发团队签名，iPhone / iPad 与 iOS 模拟器均可运行，部分依赖 Referer 或运营商网络的直播源在 iOS 上可能不可用。
- 手机常规页面固定竖屏；进入播放默认竖屏，全屏后横屏沉浸，退出全屏回到竖屏播放页，退出播放恢复进入前方向。
- 播放页保持屏幕常亮，离开后恢复；应用级亮度也会复位；切到后台再回来会重新获取有效线路。
- 支持 `gleamtv://watch/<频道 id>` 深链（同时兼容旧的 `liuguang://`）；Android 会把链接路径交给 Flutter 路由处理。
- 节目单依赖央视频接口；接口不可用时显示“节目单暂时无法获取”，可点“重新获取”。
- 节目单与回看 / 时移仅覆盖央视、卫视频道（共 55 个）；江苏台、地方直连和自定义源没有节目单数据，也不支持回看 / 时移。
- 不支持 UDP / RTP 组播、RTSP、RTMP、录制、下载、后台音频、投屏、账号或会员。
- CCTV-4K、CCTV-8K 目前通常以 1080p 播放；江苏卫视 4K 走荔枝 4K 线路。

## 目录

```text
lib/
  app.dart / main.dart            应用入口与路由
  app_info.dart                   运行时版本信息（package_info_plus）
  data/
    models.dart                   频道模型（cnlid / bkCnlid 分开保存）
    builtin_channels.dart         内置频道表解析
    m3u_parser.dart               M3U 文本 / 订阅解析
    epg.dart                      央视频 EPG protobuf 解码、回看请求模型
    ysp_ckey.dart                 BK cKey
    ysp_live_info.dart            liveinfo 取流链（直播 / 回看 / 时移）
    ysp_live_ckey.dart            纯 Dart cKey（跨平台）
    live_manifest_gateway.dart    本机回环清单清洗 / 刷新网关
    stream_resolver.dart          多路取流、回退与重试
    app_state.dart                收藏、历史、自定义源、持久化
  ui/
    app_shell.dart                手机 / 平板应用外壳
    home_page.dart / channels_page.dart / favorites_page.dart  首页、频道库与收藏
    tv_home_page.dart             电视端入口与频道墙
    player_page.dart              播放页：竖屏 / 全屏、手势、遥控器状态机
    program_guide.dart            节目单面板（日期、当前节目、回看 / 时移）
    settings_page.dart            我的（频道库双卡片 + M3U 导入对话框）
    widgets.dart / theme.dart     通用组件与视觉规范
    channel_style.dart / channel_logo_assets.dart  频道配色、字标与本地台标索引
    orientation_controller.dart   屏幕方向与系统栏切换队列
assets/data/builtin_channels.json
assets/data/channel_logos/        本地台标 PNG
assets/branding/                  应用图标源文件（1024 / 2048 PNG）
test/                             本地测试
integration_test/                 联网方向 / 截图回归测试
tool/probe_sources.dart           BK 备用源探测脚本
tool/epg_probe.dart               当前 EPG 数据探测脚本
```

## 许可与声明

本项目采用 [GPL-3.0](LICENSE) 许可，仅用于个人用途，不提供或存储任何视频内容，也不绕过付费或 DRM 内容。频道、节目与商标权利归原权利人所有，内置台标不在本项目许可范围内。

BK cKey 算法来自 [fqw000/CCTV](https://github.com/fqw000/CCTV)（MIT，与 GPL-3.0 兼容）；完整说明见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。
