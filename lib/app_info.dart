import 'package:package_info_plus/package_info_plus.dart';

/// 应用版本信息：运行时读取平台包信息（来源为 pubspec.yaml 的 version）。
abstract final class AppInfo {
  static String version = '';

  static Future<void> load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      version = info.version;
    } catch (_) {
      // 测试环境或平台插件不可用时保持为空，由界面显示占位符。
    }
  }

  static String get versionLabel => version.isEmpty ? '—' : version;
}
