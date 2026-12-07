import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_models.dart';
import 'package:opennutritracker/features/label_scan/data/label_vision_client.dart';
import 'package:opennutritracker/features/label_scan/domain/label_reader.dart';

/// Everything a label scan needs to send one request.
class LabelScanConfig {
  final AiProvider provider;
  final String model;
  final String? apiKey;
  final String? endpoint;

  const LabelScanConfig({
    required this.provider,
    required this.model,
    this.apiKey,
    this.endpoint,
  });

  HttpLabelVisionClient client(http.Client http, {Duration? timeout}) =>
      HttpLabelVisionClient(
        http,
        provider: provider,
        model: model,
        apiKey: apiKey,
        endpoint: endpoint,
        timeout: timeout ?? HttpLabelVisionClient.defaultTimeout,
      );
}

/// What the settings screen shows and edits for one provider.
class LabelScanDraft {
  final AiProvider provider;
  final String? apiKey;
  final String? endpoint;
  final String? model;

  const LabelScanDraft({
    required this.provider,
    this.apiKey,
    this.endpoint,
    this.model,
  });
}

/// Label scan's view of [AiCredentialStorage]: the key stays in the Keychain
/// there, the chosen provider next to it. Reads the slots directly rather than
/// through `readSelection`, which is gated on ONT's AI-assist consent flow.
class LabelScanSettings {
  final AiCredentialStorage _storage;

  LabelScanSettings(this._storage);

  Future<AiProvider> activeProvider() async =>
      await _storage.activeProvider() ?? AiProvider.anthropic;

  Future<void> setProvider(AiProvider provider) =>
      _storage.setActiveProvider(provider);

  Future<LabelScanDraft> draftFor(AiProvider provider) async => LabelScanDraft(
    provider: provider,
    apiKey: await _storage.readApiKey(provider: provider),
    endpoint: await _storage.readEndpoint(provider: provider),
    model: await _storage.readModel(provider: provider),
  );

  /// A config ready to send with, or null when something is missing.
  Future<LabelScanConfig?> current() async {
    final provider = await activeProvider();
    return configFrom(await draftFor(provider));
  }

  static LabelScanConfig? configFrom(LabelScanDraft d) {
    final key = d.apiKey?.trim();
    final hasKey = key != null && key.isNotEmpty;
    if (d.provider == AiProvider.ownServer) {
      final endpoint = d.endpoint?.trim() ?? '';
      final model = d.model?.trim() ?? '';
      if (AiCredentialStorage.resolveEndpoint(endpoint) == null ||
          model.isEmpty) {
        return null;
      }
      return LabelScanConfig(
        provider: d.provider,
        model: model,
        endpoint: endpoint,
        apiKey: hasKey ? key : null,
      );
    }
    if (!hasKey) return null;
    return LabelScanConfig(
      provider: d.provider,
      model: labelScanModels[d.provider]!,
      apiKey: key,
    );
  }

  Future<bool> isReady() async => await current() != null;

  /// Saves the provider and its credentials. Returns false when the input
  /// cannot be saved (own server without a usable address or model).
  Future<bool> save(LabelScanDraft d) async {
    await _storage.setActiveProvider(d.provider);
    if (d.provider == AiProvider.ownServer) {
      final ok = await _storage.writeOwnServerConfiguration(
        endpoint: d.endpoint ?? '',
        model: d.model ?? '',
        provider: d.provider,
      );
      // `false` also means "nothing changed"; check the stored result.
      final stored = await _storage.readEndpoint(provider: d.provider);
      if (!ok && (stored == null || (d.model ?? '').trim().isEmpty)) {
        return false;
      }
    }
    final key = d.apiKey?.trim() ?? '';
    if (key.isNotEmpty) await _storage.writeApiKey(key, provider: d.provider);
    return true;
  }

  Future<void> removeKey(AiProvider provider) =>
      _storage.clear(provider: provider);
}

/// Result of "Test key".
class KeyTestResult {
  final bool ok;
  final String message;

  const KeyTestResult(this.ok, this.message);
}

/// Sends a tiny image and a one-word instruction through the same client a
/// scan uses, and says in words what happened.
Future<KeyTestResult> testLabelScanKey(
  LabelScanConfig config,
  http.Client httpClient,
) async {
  final tiny = base64Encode(img.encodePng(img.Image(width: 8, height: 8)));
  try {
    await config
        .client(httpClient, timeout: const Duration(seconds: 25))
        .read(
          mediaType: 'image/png',
          base64Data: tiny,
          prompt: 'Reply with the single word: ok',
        );
    return const KeyTestResult(true, 'The key works.');
  } on MealInterpreterException catch (e) {
    return KeyTestResult(false, describeLabelFailure(e, forTest: true));
  } catch (_) {
    return const KeyTestResult(false, 'The test did not complete.');
  }
}

/// A plain-words explanation of a failed provider call.
String describeLabelFailure(
  MealInterpreterException e, {
  bool forTest = false,
}) {
  return switch (e.failure) {
    MealInterpreterFailure.auth =>
      'The provider rejected this key. Check it was copied in full.',
    MealInterpreterFailure.billing =>
      'The account has no credit. Add credit with the provider.',
    MealInterpreterFailure.unsupported =>
      'The provider does not know this model or address.',
    MealInterpreterFailure.rejected =>
      forTest
          ? 'The provider refused the request. Check the address and model.'
          : 'The provider could not read this photo. Try another.',
    MealInterpreterFailure.timeout => 'The provider took too long to answer.',
    MealInterpreterFailure.insecureDestination =>
      'Plain http is only allowed to a server on your own network.',
    MealInterpreterFailure.transient =>
      e.statusCode == null
          ? 'No connection. Check you are online.'
          : 'The provider had a problem (${e.statusCode}). Try again soon.',
  };
}
