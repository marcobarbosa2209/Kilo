import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/exercise_reorder.dart';

class _Repo extends TrainRepository {
  _Repo() : super(HiveDBProvider());

  @override
  Future<Exercise?> exerciseById(String id) async => null;
}

void main() {
  setUp(() => locator.registerSingleton<TrainRepository>(_Repo()));
  tearDown(() => locator.reset());

  const entries = [
    ReorderEntry(exerciseId: 'a', title: 'Squat', detail: '3 sets'),
    ReorderEntry(exerciseId: 'b', title: 'Leg press', detail: '3 sets'),
    ReorderEntry(exerciseId: 'c', title: 'Leg curl', detail: '3 sets'),
  ];

  Future<List<(int, int)>> pump(WidgetTester t) async {
    final moves = <(int, int)>[];
    await t.pumpWidget(
      MaterialApp(
        theme: buildKiloTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              for (var i = 0; i < entries.length; i++)
                ExerciseReorderHold(
                  index: i,
                  entries: entries,
                  onReorder: (from, to) => moves.add((from, to)),
                  child: SizedBox(
                    height: 200,
                    child: Text('Block ${entries[i].title}'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return moves;
  }

  testWidgets('hold folds the list; drag and release moves it', (t) async {
    final moves = await pump(t);
    final g = await t.startGesture(t.getCenter(find.text('Block Squat')));
    await t.pump(
      ExerciseReorderHold.holdDelay + const Duration(milliseconds: 50),
    );
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('Drag to reorder'), findsOneWidget);
    // Compact rows are 64 pt: two rows down puts Squat last.
    await g.moveBy(const Offset(0, 70));
    await t.pump();
    await g.moveBy(const Offset(0, 70));
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await t.pumpAndSettle();
    expect(moves, [(0, 2)]);
    expect(find.text('Drag to reorder'), findsNothing);
  });

  testWidgets('a hold without moving changes nothing', (t) async {
    final moves = await pump(t);
    final g = await t.startGesture(t.getCenter(find.text('Block Leg press')));
    await t.pump(const Duration(milliseconds: 400));
    await g.up();
    await t.pumpAndSettle();
    expect(moves, isEmpty);
  });

  testWidgets('a quick tap does not open the reorder layer', (t) async {
    await pump(t);
    await t.tap(find.text('Block Squat'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Drag to reorder'), findsNothing);
  });
}
