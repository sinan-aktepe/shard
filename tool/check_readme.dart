// Checks that every Dart block in README.md compiles exactly as printed.
//
// Run from the package root, after `flutter pub get` in example/:
//
//   dart run tool/check_readme.dart

import 'dart:io';

void main() {
  final readme = File('README.md').readAsStringSync();
  final blocks = [
    for (final match in RegExp(
      r'^```dart\r?\n(.*?)^```',
      multiLine: true,
      dotAll: true,
    ).allMatches(readme))
      match.group(1)!,
  ];
  if (blocks.isEmpty) {
    stderr.writeln('README.md has no Dart blocks to check.');
    exitCode = 1;
    return;
  }

  // Inside example/, because that project has shard and shared_preferences.
  final folder = Directory('example/readme_check');
  try {
    folder.createSync();
    for (final (index, block) in blocks.indexed) {
      File('${folder.path}/block_${index + 1}.dart').writeAsStringSync(block);
    }
    // Fails on errors and warnings, but not on infos.
    final result = Process.runSync(Platform.resolvedExecutable, [
      'analyze',
      folder.path,
    ]);
    if (result.exitCode != 0) {
      stderr.writeln('README.md has Dart blocks that do not compile:');
      stderr.writeln('${result.stdout}${result.stderr}');
      exitCode = 1;
      return;
    }
    stdout.writeln('All ${blocks.length} Dart blocks in README.md compile.');
  } finally {
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }
}
