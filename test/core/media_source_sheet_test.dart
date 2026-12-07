import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/presentation/widgets/media_source_sheet.dart';

void main() {
  late BuildContext ctx;

  Future<void> open(WidgetTester t) => t.pumpWidget(
    MaterialApp(
      theme: buildKiloTheme(Brightness.light),
      home: Builder(
        builder: (c) {
          ctx = c;
          return const Scaffold();
        },
      ),
    ),
  );

  testWidgets('photo sheet shows three sources', (t) async {
    await open(t);
    final f = MediaSourceSheet.pick(ctx, MediaKind.photo);
    await t.pumpAndSettle();
    expect(find.text('Take photo'), findsOneWidget);
    expect(find.text('Photo library'), findsOneWidget);
    expect(find.text('Choose file'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(await f, isNull);
  });

  testWidgets('video sheet words the options for video', (t) async {
    await open(t);
    unawaited(MediaSourceSheet.pick(ctx, MediaKind.video));
    await t.pumpAndSettle();
    expect(find.text('Record video'), findsOneWidget);
    expect(find.text('Video library'), findsOneWidget);
    expect(find.text('Choose file'), findsOneWidget);
  });

  testWidgets('the override returns its path without a sheet', (t) async {
    await open(t);
    MediaSourceSheet.overridePick = (_, kind) async => '/clip.mov';
    addTearDown(() => MediaSourceSheet.overridePick = null);
    expect(await MediaSourceSheet.pick(ctx, MediaKind.video), '/clip.mov');
  });
}
