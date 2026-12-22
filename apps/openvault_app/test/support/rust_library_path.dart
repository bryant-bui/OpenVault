import 'dart:io';

String get rustCoreLibraryFileName {
  if (Platform.isWindows) return 'openvault_core.dll';
  if (Platform.isMacOS) return 'libopenvault_core.dylib';
  if (Platform.isLinux || Platform.isAndroid) {
    return 'libopenvault_core.so';
  }
  throw UnsupportedError('Unsupported platform for openvault_core tests');
}

String resolveRustCoreLibraryPath() {
  final override = Platform.environment['OPENVAULT_CORE_LIBRARY'];
  if (override != null && override.isNotEmpty) return override;

  final separator = Platform.pathSeparator;
  final roots = <String>[
    '${Directory.current.path}$separator..$separator..',
    Directory.current.path,
  ];
  for (final root in roots) {
    for (final profile in const ['release', 'debug']) {
      final file = File(
        [
          root,
          'crates',
          'openvault-core',
          'target',
          profile,
          rustCoreLibraryFileName,
        ].join(separator),
      );
      if (file.existsSync()) return file.absolute.path;
    }
  }
  return rustCoreLibraryFileName;
}
