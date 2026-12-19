// Loads the 10 stage files from assets once, at startup.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/rules.dart';
import '../domain/stage_config.dart';

class StageCatalog {
  StageCatalog(Map<int, StageConfig> stages) : _stages = Map.unmodifiable(stages);

  final Map<int, StageConfig> _stages;

  Iterable<StageConfig> get all => _stages.values;
  int get count => _stages.length;

  /// Null when the stage does not exist (e.g. a wrong id in a URL).
  StageConfig? operator [](int id) => _stages[id];

  /// Reads assets/stages/stage_01.json … stage_10.json. A broken file throws
  /// a FormatException here, at startup, instead of in the middle of a game.
  static Future<StageCatalog> load(AssetBundle bundle) async {
    final stages = <int, StageConfig>{};
    for (var i = 1; i <= Rules.stageCount; i++) {
      final name = 'assets/stages/stage_${i.toString().padLeft(2, '0')}.json';
      final raw = await bundle.loadString(name);
      final config =
          StageConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      stages[config.id] = config;
    }
    return StageCatalog(stages);
  }
}
