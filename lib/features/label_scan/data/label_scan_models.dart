import 'package:opennutritracker/core/utils/ai_credential_storage.dart';

/// The vision-capable model each hosted provider is sent, in one place.
///
/// These are the ids ONT's own catalogue already carries for each provider
/// (`AiModelCatalogue`), so they are known to be served. "Your own server"
/// has no default: the user names the model.
const labelScanModels = <AiProvider, String>{
  AiProvider.anthropic: 'claude-haiku-5-5',
  AiProvider.openai: 'gpt-6-luna',
  AiProvider.openrouter: 'anthropic/claude-haiku-5.5',
};

/// The providers offered on the settings screen, in display order.
const labelScanProviders = <AiProvider>[
  AiProvider.anthropic,
  AiProvider.openai,
  AiProvider.openrouter,
  AiProvider.ownServer,
];

String labelScanProviderName(AiProvider p) => switch (p) {
  AiProvider.anthropic => 'Anthropic',
  AiProvider.openai => 'OpenAI',
  AiProvider.openrouter => 'OpenRouter',
  AiProvider.ownServer => 'Your own server',
};
