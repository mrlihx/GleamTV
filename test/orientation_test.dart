import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gleamtv/ui/orientation_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  List<List<String>> orientationCalls() => calls
      .where((call) => call.method == 'SystemChrome.setPreferredOrientations')
      .map((call) => (call.arguments as List).cast<String>())
      .toList();

  test('手机从播放页返回：最后一次方向请求必须是竖屏', () async {
    // 不 await 进入播放的调用，模拟用户很快返回；方向任务仍必须串行、以后一个为准。
    final entering = AppOrientation.enterPlayer();
    final exiting = AppOrientation.exitPlayer(
      largeScreen: false,
      returnOrientation: DeviceOrientation.portraitUp,
    );
    await Future.wait([entering, exiting]);

    final orientations = orientationCalls();
    expect(orientations, hasLength(2));
    expect(orientations.first, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
    expect(orientations.last, ['DeviceOrientation.portraitUp']);
    expect(
      calls
          .where((call) => call.method == 'SystemChrome.setEnabledSystemUIMode')
          .last
          .arguments,
      'SystemUiMode.edgeToEdge',
    );
  });

  test('手机常规页面不允许停留在横屏', () async {
    await AppOrientation.applyBase(largeScreen: false);
    expect(orientationCalls().last, ['DeviceOrientation.portraitUp']);
  });

  test('平板 / 电视退出播放：先恢复原方向，再交还传感器', () async {
    await AppOrientation.enterPlayer();
    await AppOrientation.exitPlayer(
      largeScreen: true,
      returnOrientation: DeviceOrientation.portraitUp,
    );

    final orientations = orientationCalls();
    expect(orientations[1], ['DeviceOrientation.portraitUp']);
    expect(orientations.last, [
      'DeviceOrientation.portraitUp',
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
  });
}
