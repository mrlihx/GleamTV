import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'app_info.dart';
import 'data/app_state.dart';
import 'data/builtin_channels.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await AppInfo.load();

  final preferences = await SharedPreferences.getInstance();
  final catalog = await rootBundle.loadString(
    'assets/data/builtin_channels.json',
  );
  final state = AppState(
    preferences,
    builtInChannels: parseBuiltInChannels(catalog),
  );
  await state.load();

  runApp(GleamTvApp(state: state));
}
