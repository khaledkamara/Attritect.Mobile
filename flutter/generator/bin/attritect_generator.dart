import 'dart:io';

import 'package:attritect_generator/attritect_generator.dart';

/// `dart run attritect_generator` once, or with `--watch` to run again whenever a model is saved.
Future<void> main(List<String> args) async {
  final ok = _run();
  if (!args.contains('--watch')) exit(ok ? 0 : 1);
  await for (final change in Directory('lib').watch(recursive: true)) {
    if (!change.path.endsWith('.dart') || change.path.endsWith('.g.dart')) continue;
    _run();
  }
}

bool _run() {
  final clock = Stopwatch()..start();
  final files = {
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') && !file.path.endsWith('.g.dart'))
        file.path.replaceAll(r'\', '/').substring('lib/'.length): file.readAsStringSync(),
  };
  try {
    final result = generatePages(files);
    final target = File('lib/crud_pages.g.dart');
    if (!target.existsSync() || target.readAsStringSync() != result.code) target.writeAsStringSync(result.code);
    stdout.writeln('${result.pages} pages in ${clock.elapsedMilliseconds} ms');
    return true;
  } on GeneratorException catch (e) {
    stderr.writeln(e);
    return false;
  }
}
