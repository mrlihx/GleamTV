# 第三方组件与许可说明

本项目自身采用 GNU General Public License v3.0（见 [`LICENSE`](LICENSE)）。以下第三方内容按各自许可使用。

## fqw000/CCTV

- 项目：<https://github.com/fqw000/CCTV>
- 版权：Copyright (c) 2026 CCTV H5E Research contributors
- 许可：MIT License，原文见 [`licenses/FQW_CCTV_LICENSE.txt`](licenses/FQW_CCTV_LICENSE.txt)
- 使用内容：`src/fetch/bk.py` 中的央视频 BK cKey 构造、请求参数和播放地址筛选规则，已移植为 Dart（`lib/data/ysp_ckey.dart`、`lib/data/stream_resolver.dart`）。
- 修改：移植为 Dart；加入 403 / 连接中断重试、清单跟随和更短的失败反馈；未使用其 H5E 解密内核。

## Flutter 与 pub.dev 依赖

Flutter 及 `video_player`、`http`、`shared_preferences`、`device_info_plus`、`wakelock_plus`、`crypto`、`screen_brightness`、`volume_controller` 等依赖的许可随依赖包分发，详见各包仓库与 `flutter pub deps`。应用图标、TV Banner 与无台标频道的字标均为本项目自绘。

## 内容与使用声明

本项目不存储、不转发、不上传视频内容；频道流由上游服务直接提供，频道、节目与商标的权利归原权利人所有。软件不得用于侵权传播、商业转售、规避付费内容或规避技术保护措施。
