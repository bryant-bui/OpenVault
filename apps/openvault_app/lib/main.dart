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
  // Initial overlay only; app.dart resolves light/dark per theme.
  SystemChrome.setSystemUIOverlayStyle(ovLightSurfaceOverlayStyle);
  runApp(const ProviderScope(child: OpenVaultApp()));
}
