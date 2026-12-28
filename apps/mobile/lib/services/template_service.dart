import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:bloompath/models/roadmap.dart';

/// Loads curated [Roadmap] templates from the bundled `assets/templates/` directory.
///
/// File names are never hardcoded: every `.json` key the [AssetManifest] lists
/// under `assets/templates/` is loaded and parsed with [Roadmap.fromJson].
class TemplateService {
  /// Creates a service; inject [bundle] to override [rootBundle] in tests.
  TemplateService({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  static const String _templatePathSegment = 'assets/templates/';

  /// Loads all curated templates, sorted by their asset key.
  ///
  /// Files that cannot be read or parsed are skipped with a [debugPrint] so a
  /// single malformed asset never breaks the Explore feed.
  Future<List<Roadmap>> loadTemplates() async {
    final manifest = await AssetManifest.loadFromAssetBundle(_bundle);
    final keys = manifest.listAssets().where(_isTemplateAsset).toList()..sort();

    final templates = <Roadmap>[];
    for (final key in keys) {
      try {
        final raw = await _bundle.loadString(key);
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) {
          debugPrint('TemplateService: skipping $key (not a JSON object).');
          continue;
        }
        templates.add(Roadmap.fromJson(decoded));
      } catch (error) {
        debugPrint('TemplateService: failed to load $key: $error');
      }
    }
    return templates;
  }

  bool _isTemplateAsset(String key) {
    final normalized = key.replaceAll('\\', '/');
    return normalized.endsWith('.json') &&
        normalized.contains(_templatePathSegment);
  }
}
