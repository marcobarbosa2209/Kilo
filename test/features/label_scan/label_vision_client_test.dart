import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_config.dart';
import 'package:opennutritracker/features/label_scan/data/label_vision_client.dart';
import 'package:opennutritracker/features/label_scan/domain/label_reader.dart';

const _json = '{"basis":"per_100g","energy_kcal":100,"fat_g":1}';

http.Client _fake(int status, Object body, void Function(http.Request)? spy) =>
    MockClient((req) async {
      spy?.call(req);
      return http.Response(jsonEncode(body), status);
    });

void main() {
  test('anthropic: request shape and text extraction', () async {
    late http.Request seen;
    final client = HttpLabelVisionClient(
      _fake(200, {
        'content': [
          {'type': 'text', 'text': _json},
        ],
      }, (r) => seen = r),
      provider: AiProvider.anthropic,
      model: 'm',
      apiKey: 'test-key',
    );
    final result = await LabelReader(
      client,
    ).read(mediaType: 'image/webp', base64Data: 'AAAA');
    expect(result.kcal, 100);
    expect(seen.url.host, 'api.anthropic.com');
    expect(seen.headers['x-api-key'], 'test-key');
    final body = jsonDecode(seen.body) as Map;
    final content =
        ((body['messages'] as List).first as Map)['content'] as List;
    expect((content.first as Map)['type'], 'image');
    expect(body.containsKey('tools'), isFalse);
  });

  test('openai responses and chat shapes parse', () async {
    final openai = HttpLabelVisionClient(
      _fake(200, {
        'output': [
          {
            'content': [
              {'type': 'output_text', 'text': _json},
            ],
          },
        ],
      }, null),
      provider: AiProvider.openai,
      model: 'm',
      apiKey: 'k',
    );
    expect(
      await openai.read(mediaType: 'image/webp', base64Data: 'A', prompt: 'p'),
      _json,
    );

    final router = HttpLabelVisionClient(
      _fake(200, {
        'choices': [
          {
            'message': {'content': _json},
          },
        ],
      }, null),
      provider: AiProvider.openrouter,
      model: 'm',
      apiKey: 'k',
    );
    expect(
      await router.read(mediaType: 'image/webp', base64Data: 'A', prompt: 'p'),
      _json,
    );
  });

  test('failures are classified', () async {
    for (final (status, failure) in [
      (401, MealInterpreterFailure.auth),
      (402, MealInterpreterFailure.billing),
      (400, MealInterpreterFailure.rejected),
      (500, MealInterpreterFailure.transient),
    ]) {
      final client = HttpLabelVisionClient(
        _fake(status, {}, null),
        provider: AiProvider.anthropic,
        model: 'm',
        apiKey: 'k',
      );
      await expectLater(
        client.read(mediaType: 'image/webp', base64Data: 'A', prompt: 'p'),
        throwsA(
          isA<MealInterpreterException>().having(
            (e) => e.failure,
            'failure',
            failure,
          ),
        ),
      );
    }
  });

  test('test key reports ok and a rejected key', () async {
    const config = LabelScanConfig(
      provider: AiProvider.anthropic,
      model: 'm',
      apiKey: 'k',
    );
    final ok = await testLabelScanKey(
      config,
      _fake(200, {
        'content': [
          {'type': 'text', 'text': 'ok'},
        ],
      }, null),
    );
    expect(ok.ok, isTrue);
    final bad = await testLabelScanKey(config, _fake(401, {}, null));
    expect(bad.ok, isFalse);
    expect(bad.message, contains('rejected'));
  });

  test('config needs a key, or an address and model for own server', () {
    expect(
      LabelScanSettings.configFrom(
        const LabelScanDraft(provider: AiProvider.openai),
      ),
      isNull,
    );
    expect(
      LabelScanSettings.configFrom(
        const LabelScanDraft(provider: AiProvider.openai, apiKey: 'k'),
      )?.model,
      isNotEmpty,
    );
    expect(
      LabelScanSettings.configFrom(
        const LabelScanDraft(
          provider: AiProvider.ownServer,
          endpoint: 'http://192.168.1.5:11434',
          model: 'llava',
        ),
      )?.model,
      'llava',
    );
    expect(
      LabelScanSettings.configFrom(
        const LabelScanDraft(
          provider: AiProvider.ownServer,
          endpoint: 'http://x',
        ),
      ),
      isNull,
    );
  });
}
