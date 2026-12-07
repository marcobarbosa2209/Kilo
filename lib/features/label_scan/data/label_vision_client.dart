import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/core/utils/plaintext_destination_guard.dart';
import 'package:opennutritracker/features/label_scan/domain/label_reader.dart';

/// Plain-text vision requests to the three wire formats ONT already talks:
/// Anthropic Messages, OpenAI Responses and OpenAI-compatible chat
/// completions (OpenRouter and a user's own server).
///
/// ONT's `MealItemsApi` clients are bound to a meal tool call, so this reuses
/// their endpoints, headers, failure classification and the
/// [MealInterpreterException] type rather than their request bodies.
class HttpLabelVisionClient implements LabelVisionClient {
  static const defaultTimeout = Duration(seconds: 45);
  static const _maxTokens = 600;

  final http.Client _client;
  final AiProvider provider;
  final String model;
  final String? apiKey;
  final String? endpoint;
  final Duration timeout;

  HttpLabelVisionClient(
    http.Client client, {
    required this.provider,
    required this.model,
    this.apiKey,
    this.endpoint,
    this.timeout = defaultTimeout,
  }) : _client = provider == AiProvider.ownServer
           ? GuardedPlaintextClient(client)
           : client;

  @override
  Future<String> read({
    required String mediaType,
    required String base64Data,
    required String prompt,
  }) async {
    final (uri, headers, body) = _request(mediaType, base64Data, prompt);
    final http.Response response;
    try {
      response = await _client
          .post(uri, headers: headers, body: jsonEncode(body))
          .timeout(timeout);
    } on InsecureDestinationException {
      throw const MealInterpreterException(
        'insecure destination',
        failure: MealInterpreterFailure.insecureDestination,
      );
    } catch (_) {
      // Not logging the error: it can carry the request, which is the photo.
      throw const MealInterpreterException('request failed');
    }
    if (response.statusCode != 200) {
      throw MealInterpreterException(
        'provider returned ${response.statusCode}',
        failure: failureFor(response.statusCode),
        statusCode: response.statusCode,
      );
    }
    return textFrom(provider, response.body);
  }

  (Uri, Map<String, String>, Map<String, Object?>) _request(
    String mediaType,
    String data,
    String prompt,
  ) {
    final key = apiKey ?? '';
    switch (provider) {
      case AiProvider.anthropic:
        return (
          Uri.parse('https://api.anthropic.com/v1/messages'),
          {
            'content-type': 'application/json',
            'x-api-key': key,
            'anthropic-version': '2023-06-01',
          },
          {
            'model': model,
            'max_tokens': _maxTokens,
            'messages': [
              {
                'role': 'user',
                'content': [
                  {
                    'type': 'image',
                    'source': {
                      'type': 'base64',
                      'media_type': mediaType,
                      'data': data,
                    },
                  },
                  {'type': 'text', 'text': prompt},
                ],
              },
            ],
          },
        );
      case AiProvider.openai:
        return (
          Uri.parse('https://api.openai.com/v1/responses'),
          {'content-type': 'application/json', 'authorization': 'Bearer $key'},
          {
            'model': model,
            'input': [
              {
                'role': 'user',
                'content': [
                  {
                    'type': 'input_image',
                    'image_url': 'data:$mediaType;base64,$data',
                  },
                  {'type': 'input_text', 'text': prompt},
                ],
              },
            ],
            'store': false,
            'max_output_tokens': _maxTokens,
          },
        );
      case AiProvider.openrouter || AiProvider.ownServer:
        final uri = provider == AiProvider.openrouter
            ? Uri.parse('https://openrouter.ai/api/v1/chat/completions')
            : AiCredentialStorage.resolveEndpoint(endpoint ?? '');
        if (uri == null) {
          throw const MealInterpreterException(
            'bad endpoint',
            failure: MealInterpreterFailure.rejected,
          );
        }
        return (
          uri,
          {
            'content-type': 'application/json',
            if (key.isNotEmpty) 'authorization': 'Bearer $key',
          },
          {
            'model': model,
            'max_tokens': _maxTokens,
            'messages': [
              {
                'role': 'user',
                'content': [
                  {
                    'type': 'image_url',
                    'image_url': {'url': 'data:$mediaType;base64,$data'},
                  },
                  {'type': 'text', 'text': prompt},
                ],
              },
            ],
          },
        );
    }
  }

  static MealInterpreterFailure failureFor(int status) => switch (status) {
    401 || 403 => MealInterpreterFailure.auth,
    400 || 422 => MealInterpreterFailure.rejected,
    402 => MealInterpreterFailure.billing,
    404 => MealInterpreterFailure.unsupported,
    _ => MealInterpreterFailure.transient,
  };

  /// The model's text out of a provider response body.
  static String textFrom(AiProvider provider, String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw const MealInterpreterException('malformed response');
    }
    if (decoded is! Map) {
      throw const MealInterpreterException('malformed response');
    }
    final out = StringBuffer();
    switch (provider) {
      case AiProvider.anthropic:
        final content = decoded['content'];
        if (content is List) {
          for (final b in content) {
            if (b is Map && b['type'] == 'text' && b['text'] is String) {
              out.write(b['text']);
            }
          }
        }
      case AiProvider.openai:
        final output = decoded['output'];
        if (output is List) {
          for (final item in output) {
            if (item is! Map || item['content'] is! List) continue;
            for (final c in item['content'] as List) {
              if (c is Map &&
                  c['type'] == 'output_text' &&
                  c['text'] is String) {
                out.write(c['text']);
              }
            }
          }
        }
      case AiProvider.openrouter || AiProvider.ownServer:
        final choices = decoded['choices'];
        if (choices is List && choices.isNotEmpty && choices.first is Map) {
          final message = (choices.first as Map)['message'];
          if (message is Map && message['content'] is String) {
            out.write(message['content']);
          }
        }
    }
    if (out.isEmpty) {
      throw const MealInterpreterException('response has no text');
    }
    return out.toString();
  }
}
