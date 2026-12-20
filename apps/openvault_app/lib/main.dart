import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/theme/ov_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only (Bùi 2026-12-19): UI is designed for the narrow
  // cover screen; landscape breaks layouts.
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
  // App is light-only even when Android is in dark mode: keep the
  // status/navigation icons dark so they stay visible on #F4F5F7.
  SystemChrome.setSystemUIOverlayStyle(ovLightSurfaceOverlayStyle);
  runApp(const ProviderScope(child: OpenVaultApp()));
}
