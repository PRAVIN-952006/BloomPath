import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/services/template_service.dart';

/// Provides the [TemplateService] that loads and parses curated templates.
final templateServiceProvider = Provider<TemplateService>((ref) {
  return TemplateService();
});

/// All curated [Roadmap] templates bundled from `content/templates/`.
final curatedTemplatesProvider = FutureProvider<List<Roadmap>>((ref) async {
  final service = ref.watch(templateServiceProvider);
  return service.loadTemplates();
});

/// Selected category filter for the Explore screen; `null` means All.
final templateCategoryFilterProvider = StateProvider<RoadmapCategory?>(
  (ref) => null,
);

/// Free-text search query for the Explore screen.
final templateSearchQueryProvider = StateProvider<String>((ref) => '');

/// Category filter chips shown on Explore, in display order (All is implicit).
///
/// [RoadmapCategory.other] is omitted because no curated template uses it.
const List<RoadmapCategory> exploreCategories = <RoadmapCategory>[
  RoadmapCategory.fitness,
  RoadmapCategory.sleep,
  RoadmapCategory.skincare,
  RoadmapCategory.haircare,
  RoadmapCategory.nutrition,
  RoadmapCategory.hydration,
  RoadmapCategory.ergonomics,
  RoadmapCategory.mental,
  RoadmapCategory.study,
  RoadmapCategory.eyecare,
  RoadmapCategory.wellness,
];

/// Human-readable labels for every [RoadmapCategory], including `other`.
const Map<RoadmapCategory, String> exploreCategoryLabels =
    <RoadmapCategory, String>{
      RoadmapCategory.fitness: 'Fitness',
      RoadmapCategory.sleep: 'Sleep',
      RoadmapCategory.skincare: 'Skincare',
      RoadmapCategory.haircare: 'Haircare',
      RoadmapCategory.nutrition: 'Nutrition',
      RoadmapCategory.hydration: 'Hydration',
      RoadmapCategory.ergonomics: 'Ergonomics',
      RoadmapCategory.mental: 'Mental',
      RoadmapCategory.study: 'Study',
      RoadmapCategory.eyecare: 'Eyecare',
      RoadmapCategory.wellness: 'Wellness',
      RoadmapCategory.other: 'Other',
    };

/// Curated templates after applying the active category and search filters.
///
/// Emits loading/error states until templates load, then the filtered list as
/// data so the UI can render each state directly.
final filteredTemplatesProvider = Provider<AsyncValue<List<Roadmap>>>((ref) {
  final templates = ref.watch(curatedTemplatesProvider);
  final category = ref.watch(templateCategoryFilterProvider);
  final query = ref.watch(templateSearchQueryProvider).trim().toLowerCase();

  return templates.whenData((all) {
    return all.where((roadmap) {
      if (category != null && roadmap.categoryType != category) {
        return false;
      }
      if (query.isNotEmpty) {
        final haystack = <String>[
          roadmap.title,
          roadmap.description,
          roadmap.category,
          roadmap.targetAudience,
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) {
          return false;
        }
      }
      return true;
    }).toList();
  });
});
