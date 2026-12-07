import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/features/add_meal/domain/meal_photo_interpreter.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_config.dart';
import 'package:opennutritracker/features/label_scan/domain/label_photo_preparer.dart';
import 'package:opennutritracker/features/label_scan/presentation/label_scan_screen.dart';
import 'package:opennutritracker/features/label_scan/presentation/label_scan_settings_screen.dart';

class _Memory implements FlutterSecureStorage {
  final store = <String, String>{};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => store[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => store.remove(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePreparer extends LabelPhotoPreparer {
  @override
  Future<MealPhoto> prepare(
    String sourcePath,
    CropRect crop, {
    required AiProvider provider,
  }) async => MealPhoto(bytes: Uint8List(140 * 1024), mediaType: 'image/webp');
}

Widget _app(Widget home) =>
    MaterialApp(theme: buildKiloTheme(Brightness.light), home: home);

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(1170, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

void main() {
  late _Memory memory;
  late LabelScanSettings settings;

  setUp(() {
    memory = _Memory();
    settings = LabelScanSettings(AiCredentialStorage(memory));
  });

  group('settings screen', () {
    testWidgets('saves a pasted key to the store', (t) async {
      _phone(t);
      await t.pumpWidget(
        _app(
          LabelScanSettingsScreen(
            settings: settings,
            httpClient: MockClient((_) async => http.Response('', 500)),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.descendant(
          of: find.bySemanticsIdentifier('label-settings-key'),
          matching: find.byType(TextField),
        ),
        'test-key-123',
      );
      await t.tap(find.bySemanticsIdentifier('label-settings-save'));
      await t.pumpAndSettle();
      expect(
        await AiCredentialStorage(
          memory,
        ).readApiKey(provider: AiProvider.anthropic),
        'test-key-123',
      );
    });

    testWidgets('test key shows the failure in words', (t) async {
      _phone(t);
      await t.pumpWidget(
        _app(
          LabelScanSettingsScreen(
            settings: settings,
            httpClient: MockClient((_) async => http.Response('{}', 401)),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.descendant(
          of: find.bySemanticsIdentifier('label-settings-key'),
          matching: find.byType(TextField),
        ),
        'k',
      );
      await t.ensureVisible(find.bySemanticsIdentifier('label-settings-test'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsIdentifier('label-settings-test'));
      await t.pumpAndSettle();
      expect(find.textContaining('rejected this key'), findsOneWidget);
    });

    testWidgets('remove asks first, then clears the key', (t) async {
      _phone(t);
      await AiCredentialStorage(
        memory,
      ).writeApiKey('k', provider: AiProvider.anthropic);
      await t.pumpWidget(
        _app(
          LabelScanSettingsScreen(
            settings: settings,
            httpClient: MockClient((_) async => http.Response('', 200)),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(
        find.bySemanticsIdentifier('label-settings-remove'),
      );
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsIdentifier('label-settings-remove'));
      await t.pumpAndSettle();
      expect(find.text('Remove the key?'), findsOneWidget);
      expect(await settings.isReady(), isTrue);
      await t.tap(find.bySemanticsIdentifier('label-settings-remove-confirm'));
      await t.pumpAndSettle();
      expect(await settings.isReady(), isFalse);
      await t.pump(const Duration(seconds: 5));
    });
  });

  group('scan screen', () {
    final args = LabelScanArgs(
      slot: MealSlotEntity.defaults[1],
      day: DateTime(2026),
    );

    testWidgets('without a key it explains and offers settings', (t) async {
      _phone(t);
      await t.pumpWidget(_app(LabelScanScreen(args: args, settings: settings)));
      await t.pumpAndSettle();
      expect(find.text('Label scan needs a key'), findsOneWidget);
      expect(find.text('Open label scan settings'), findsOneWidget);
    });

    testWidgets('a rejected key shows an error with retry; photo is small', (
      t,
    ) async {
      await AiCredentialStorage(
        memory,
      ).writeApiKey('k', provider: AiProvider.anthropic);
      var calls = 0;
      int? sentChars;
      await t.pumpWidget(
        _app(
          LabelScanScreen(
            args: args,
            settings: settings,
            preparer: _FakePreparer(),
            pickPhoto: () async => '/x.jpg',
            httpClient: MockClient((req) async {
              calls++;
              sentChars = req.body.length;
              return http.Response('{}', 401);
            }),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(calls, 1);
      // 140 KB of bytes, base64 inflated, plus the prompt: never a raw photo.
      expect(sentChars, lessThan(300 * 1024 * 4 ~/ 3 + 4096));
      expect(find.textContaining('rejected this key'), findsOneWidget);
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(calls, 2);
    });

    testWidgets('an unreadable reply asks for another photo', (t) async {
      _phone(t);
      await AiCredentialStorage(
        memory,
      ).writeApiKey('k', provider: AiProvider.anthropic);
      await t.pumpWidget(
        _app(
          LabelScanScreen(
            args: args,
            settings: settings,
            preparer: _FakePreparer(),
            pickPhoto: () async => '/x.jpg',
            httpClient: MockClient(
              (_) async => http.Response(
                jsonEncode({
                  'content': [
                    {'type': 'text', 'text': 'I cannot read this.'},
                  ],
                }),
                200,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('The label was not readable'), findsOneWidget);
      expect(find.text('Take another photo'), findsOneWidget);
    });
  });
}
