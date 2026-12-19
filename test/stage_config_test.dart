import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:peace_break/domain/stage_config.dart';

void main() {
  Map<String, dynamic> stage(List<String> grid) =>
      {'id': 1, 'name': 'Test', 'grid': grid};

  test('parses grid and computes limits (docs/04 §2)', () {
    final c = StageConfig.fromJson(stage(['1.2', '3.1']));
    expect(c.rows, 2);
    expect(c.columns, 3);
    expect(c.brickCount, 4);
    expect(c.maxScore, 100 + 250 + 500 + 100);
    expect(c.maxCoins, 5 + 15 + 30 + 5);
    expect(c.ballSpeed, 1.0); // default
  });

  test('rejects broken files loudly', () {
    expect(() => StageConfig.fromJson(stage(['11', '111'])),
        throwsFormatException); // different widths
    expect(() => StageConfig.fromJson(stage(['1x1'])), throwsFormatException);
    expect(() => StageConfig.fromJson(stage(['14'])), throwsFormatException);
    expect(() => StageConfig.fromJson(stage(['...'])),
        throwsFormatException); // no bricks
    expect(() => StageConfig.fromJson({'id': 1, 'grid': ['1']}),
        throwsFormatException); // no name
  });

  test('every stage file in assets/ is valid and difficulty grows (R-STG-1)',
      () {
    final dir = Directory('assets/stages');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    expect(files, isNotEmpty);

    final configs = [
      for (final f in files)
        StageConfig.fromJson(
            jsonDecode(f.readAsStringSync()) as Map<String, dynamic>),
    ];
    for (final (i, c) in configs.indexed) {
      expect(c.id, i + 1, reason: '${files[i].path}: ids must be 1..N in order');
    }
    for (var i = 1; i < configs.length; i++) {
      expect(configs[i].ballSpeed, greaterThanOrEqualTo(configs[i - 1].ballSpeed),
          reason: 'stage ${i + 1} must not be slower than stage $i');
    }
  });
}
