import 'dart:convert';

import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/services/template_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TemplateService dynamic asset loading', () {
    test('loads all 22 curated templates from the asset manifest', () async {
      final service = TemplateService();
      final templates = await service.loadTemplates();

      expect(templates.length, 22);

      final ids = <String>{};
      for (final roadmap in templates) {
        expect(roadmap.id, isNotEmpty);
        expect(roadmap.title, isNotEmpty);
        expect(roadmap.phases, isNotEmpty);
        expect(roadmap.estimatedDurationWeeks, greaterThan(0));
        expect(roadmap.categoryType, isNot(RoadmapCategory.other));
        expect(exploreCategoryLabels[roadmap.categoryType], isNotNull);
        ids.add(roadmap.id);
      }
      expect(ids.length, 22, reason: 'template ids should be unique');
    });
  });

  group('TemplateService malformed assets', () {
    test(
      'skips invalid JSON without throwing and loads valid templates',
      () async {
        const validKey = 'assets/templates/valid_test_template.json';
        const badKey = 'assets/templates/broken_test_template.json';

        const validJson = '''
{
  "id": "valid-test-template-v1",
  "title": "Valid Test Pathway",
  "category": "fitness",
  "description": "A minimal valid template used by the service test.",
  "estimatedDurationWeeks": 2,
  "safetyDisclaimer": "Test disclaimer.",
  "phases": [
    {
      "phaseNumber": 1,
      "title": "Phase One",
      "tasks": [
        {"taskId": "t1", "title": "Task One", "durationMinutes": 10}
      ]
    }
  ]
}
''';
        const badJson = '{ this is not valid json and should be skipped ';

        final manifest = <Object?, Object?>{
          for (final key in [validKey, badKey])
            key: <Object?>[
              <Object?, Object?>{'asset': key, 'dpr': null},
            ],
        };
        final manifestData = const StandardMessageCodec().encodeMessage(
          manifest,
        )!;

        final files = <String, Uint8List>{
          'AssetManifest.bin': manifestData.buffer.asUint8List(
            manifestData.offsetInBytes,
            manifestData.lengthInBytes,
          ),
          validKey: Uint8List.fromList(utf8.encode(validJson)),
          badKey: Uint8List.fromList(utf8.encode(badJson)),
        };

        final service = TemplateService(bundle: _FakeAssetBundle(files));
        final templates = await service.loadTemplates();

        expect(templates.length, 1);
        expect(templates.single.id, 'valid-test-template-v1');
        expect(templates.single.title, 'Valid Test Pathway');
        expect(templates.single.categoryType, RoadmapCategory.fitness);
        expect(templates.single.phases.single.tasks.single.title, 'Task One');
      },
    );
  });
}

class _FakeAssetBundle extends AssetBundle {
  _FakeAssetBundle(this._files);

  final Map<String, Uint8List> _files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = _files[key];
    if (bytes == null) {
      throw StateError('FakeAssetBundle: unknown asset "$key"');
    }
    return ByteData.sublistView(bytes);
  }
}
