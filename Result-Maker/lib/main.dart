import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'providers/app_state_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  final appState = AppStateProvider();
  runApp(
    ChangeNotifierProvider<AppStateProvider>.value(
      value: appState,
      child: const SchoolResultApp(),
    ),
  );
  await appState.init();
}
