import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

class TestPaths extends RoadmapNotifier {
  TestPaths(this.items);
  final List<PersistedPathway> items;
  @override
  RoadmapState build() => RoadmapState(pathways: items);
}

PersistedPathway testPath(
  String title,
  String category,
  List<Task> tasks, {
  PathwayStatus status = PathwayStatus.active,
}) => PersistedPathway(
  id: title,
  uid: 'demo',
  source: 'curated',
  status: status,
  createdAt: DateTime.now(),
  updatedAt: DateTime.now(),
  roadmap: Roadmap(
    id: title,
    title: title,
    category: category,
    phases: [Phase(phaseNumber: 1, title: 'Start', tasks: tasks)],
  ),
);
