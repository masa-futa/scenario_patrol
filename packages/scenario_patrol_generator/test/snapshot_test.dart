// Snapshot tests: each directory under test/fixtures is a small project.
// Its generated files are committed next to its YAML and are the expected
// output. Run with UPDATE_GOLDENS=1 to rewrite them after an intended change.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:scenario_patrol_generator/scenario_patrol_generator.dart';
import 'package:test/test.dart';

final _update = Platform.environment['UPDATE_GOLDENS'] == '1';

void main() {
  final fixtures =
      Directory('test/fixtures').listSync().whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final fixture in fixtures) {
    test('fixture ${p.basename(fixture.path)}', () {
      final root = fixture.absolute.path;
      final result = runPipeline(root);
      final problems = [
        for (final d in result.diags.sorted)
          formatDiagnostic(d, didYouMean: 'did you mean'),
      ];
      expect(result.ok, isTrue, reason: problems.join('\n'));

      final outputs = {...result.tests, result.config.idsDart: result.ids!};
      for (final MapEntry(key: path, value: content) in outputs.entries) {
        final file = File(p.join(root, path));
        if (_update) {
          file.parent.createSync(recursive: true);
          file.writeAsStringSync(content);
          continue;
        }
        expect(file.existsSync(), isTrue, reason: '$path is missing');
        expect(content, file.readAsStringSync(), reason: path);
      }
    });
  }

  test('the same YAML always yields the same code', () {
    final root = Directory('test/fixtures/all_steps').absolute.path;
    final first = runPipeline(root);
    final second = runPipeline(root);
    expect(second.tests, first.tests);
    expect(second.ids, first.ids);
  });
}
