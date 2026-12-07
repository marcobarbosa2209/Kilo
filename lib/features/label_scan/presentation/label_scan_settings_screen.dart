import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_config.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_models.dart';

/// Kilo: Label scan settings. Provider, API key, test and remove. The key is
/// kept in the Keychain by ONT's [AiCredentialStorage]; nothing is shown or
/// logged of it beyond the obscured field.
class LabelScanSettingsScreen extends StatefulWidget {
  final LabelScanSettings? settings;
  final http.Client? httpClient;

  const LabelScanSettingsScreen({super.key, this.settings, this.httpClient});

  @override
  State<LabelScanSettingsScreen> createState() =>
      _LabelScanSettingsScreenState();
}

class _LabelScanSettingsScreenState extends State<LabelScanSettingsScreen> {
  static final _log = Logger('LabelScanSettingsScreen');

  late final LabelScanSettings _settings =
      widget.settings ?? locator<LabelScanSettings>();
  late final http.Client _http = widget.httpClient ?? locator<http.Client>();

  final _key = TextEditingController();
  final _endpoint = TextEditingController();
  final _model = TextEditingController();

  AiProvider _provider = AiProvider.anthropic;
  bool _loading = true;
  bool _loadFailed = false;
  bool _reveal = false;
  bool _hasStoredKey = false;
  bool _testing = false;
  bool _saving = false;
  KeyTestResult? _test;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _key.dispose();
    _endpoint.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _load([AiProvider? provider]) async {
    setState(() {
      _loading = provider == null;
      _loadFailed = false;
    });
    try {
      final p = provider ?? await _settings.activeProvider();
      final draft = await _settings.draftFor(p);
      if (!mounted) return;
      setState(() {
        _provider = p;
        _key.text = draft.apiKey ?? '';
        _hasStoredKey = (draft.apiKey ?? '').isNotEmpty;
        _endpoint.text = draft.endpoint ?? '';
        _model.text = draft.model ?? '';
        _test = null;
        _error = null;
        _loading = false;
      });
    } catch (e, s) {
      _log.warning('Could not read the label scan settings', e, s);
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  LabelScanDraft get _draft => LabelScanDraft(
    provider: _provider,
    apiKey: _key.text,
    endpoint: _endpoint.text,
    model: _model.text,
  );

  Future<void> _runTest() async {
    final config = LabelScanSettings.configFrom(_draft);
    if (config == null) {
      setState(
        () => _test = KeyTestResult(
          false,
          _provider == AiProvider.ownServer
              ? 'Enter the server address and model name first.'
              : 'Paste a key first.',
        ),
      );
      return;
    }
    setState(() {
      _testing = true;
      _test = null;
    });
    final result = await testLabelScanKey(config, _http);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _test = result;
    });
  }

  Future<void> _save() async {
    final own = _provider == AiProvider.ownServer;
    if (LabelScanSettings.configFrom(_draft) == null) {
      setState(
        () => _error = own
            ? 'Enter a server address like http://192.168.1.5:11434 and a '
                  'model name.'
            : 'Paste your API key first.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final ok = await _settings.save(_draft);
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _saving = false;
          _error = 'That server address or model name cannot be used.';
        });
        return;
      }
      final navigator = Navigator.of(context);
      final overlay = Navigator.of(context, rootNavigator: true).context;
      navigator.pop(true);
      // ignore: use_build_context_synchronously
      showKToast(overlay, 'Key saved.');
    } catch (e, s) {
      _log.warning('Saving the label scan key failed', e, s);
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save to the Keychain. Try again.';
        });
      }
    }
  }

  Future<void> _confirmRemove() async {
    final confirmed = await showKSheet<bool>(
      context: context,
      title: 'Remove the key?',
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Remove key',
          block: true,
          semanticsId: 'label-settings-remove-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Label scan stops working until you add a key again.',
            style: KType.body.copyWith(color: ctx.k.ink2),
          ),
          const SizedBox(height: KSpace.s4),
          KButton.neutral(
            'Keep key',
            block: true,
            semanticsId: 'label-settings-remove-cancel',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          const SizedBox(height: KSpace.s3),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _settings.removeKey(_provider);
      if (!mounted) return;
      setState(() {
        _key.clear();
        _endpoint.clear();
        _model.clear();
        _hasStoredKey = false;
        _test = null;
      });
      showKToast(context, 'Key removed.');
    } catch (e, s) {
      _log.warning('Removing the label scan key failed', e, s);
      if (mounted) showKToast(context, 'Could not remove the key. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final own = _provider == AiProvider.ownServer;
    return KPage(
      topBar: const KTopBar(),
      actionBar: KActionBar(
        children: [
          KButton(
            'Save key',
            block: true,
            semanticsId: 'label-settings-save',
            onPressed: (_loading || _loadFailed || _saving) ? null : _save,
          ),
        ],
      ),
      children: [
        const KScreenTitle(
          'Label scan',
          label:
              'Reads a nutrition label from a photo and fills in the values '
              'for you to check.',
        ),
        if (_loadFailed)
          KErrorState(
            title: 'Could not open the settings',
            text: 'The Keychain did not answer. Try again.',
            onRetry: _load,
          )
        else
          KLoadSwitch(
            loading: _loading,
            skeleton: const _SettingsSkeleton(),
            child: KCascade(
              gap: KLayout.section,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const KSectionHead('AI provider'),
                    KList(
                      children: [
                        for (final p in labelScanProviders)
                          KRow(
                            title: labelScanProviderName(p),
                            semanticsId: 'label-settings-provider-${p.name}',
                            trailing: p == _provider
                                ? Icon(
                                    KIcons.check,
                                    size: 24,
                                    color: context.k.ink,
                                  )
                                : const SizedBox(width: 24),
                            onTap: () => _load(p),
                          ),
                      ],
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (own) ...[
                      KField(
                        label: 'Server address',
                        controller: _endpoint,
                        hint: 'http://192.168.1.5:11434',
                        keyboardType: TextInputType.url,
                        textCapitalization: TextCapitalization.none,
                        semanticsId: 'label-settings-endpoint',
                      ),
                      const SizedBox(height: KSpace.s4),
                      KField(
                        label: 'Model name',
                        controller: _model,
                        hint: 'A model that can read images',
                        textCapitalization: TextCapitalization.none,
                        semanticsId: 'label-settings-model',
                      ),
                      const SizedBox(height: KSpace.s4),
                    ],
                    _KeyField(
                      controller: _key,
                      reveal: _reveal,
                      optional: own,
                      onToggle: () => setState(() => _reveal = !_reveal),
                      onChanged: (_) => setState(() => _test = null),
                      help: _hasStoredKey
                          ? 'Stored only on this iPhone.'
                          : 'Paste it here. It is stored only on this iPhone.',
                    ),
                    const SizedBox(height: KSpace.s4),
                    const KBanner(
                      'Photos are cropped to the frame and made smaller, '
                      'about 100 to 200 KB, before they are sent.',
                    ),
                    const SizedBox(height: KSpace.s4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: KButton.tonal(
                        _testing ? 'Testing' : 'Test key',
                        semanticsId: 'label-settings-test',
                        onPressed: _testing ? null : _runTest,
                      ),
                    ),
                    if (_testing || _test != null || _error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: KSpace.s3),
                        child: _Inline(
                          testing: _testing,
                          ok: _test?.ok ?? false,
                          text: _error ?? _test?.message ?? 'Checking the key.',
                          bad: _error != null || (_test != null && !_test!.ok),
                        ),
                      ),
                    const SizedBox(height: KSpace.s6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _RemoveKey(
                        onTap: (_hasStoredKey || _key.text.isNotEmpty)
                            ? _confirmRemove
                            : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The API key box: the Kilo field look, with the text obscured and an eye to
/// reveal it. `KField` has no obscure option and the design system is not
/// edited from a feature, so this uses the same tokens.
class _KeyField extends StatelessWidget {
  final TextEditingController controller;
  final bool reveal;
  final bool optional;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;
  final String help;

  const _KeyField({
    required this.controller,
    required this.reveal,
    required this.optional,
    required this.onToggle,
    required this.onChanged,
    required this.help,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          optional ? 'API key (optional)' : 'API key',
          style: KType.label.copyWith(color: k.ink2),
        ),
        const SizedBox(height: KSpace.s2),
        Container(
          height: KSize.controlH,
          padding: const EdgeInsets.only(left: KSpace.s4, right: 4),
          decoration: BoxDecoration(
            color: k.bgSunken,
            borderRadius: BorderRadius.circular(KRadius.md),
            border: Border.all(color: k.lineControl, width: KLayout.hairline),
          ),
          child: Row(
            children: [
              Icon(KIcons.key, size: 20, color: k.ink2),
              const SizedBox(width: KSpace.s2),
              Expanded(
                child: Semantics(
                  identifier: 'label-settings-key',
                  child: TextField(
                    controller: controller,
                    obscureText: !reveal,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.none,
                    style: KType.body.copyWith(color: k.ink),
                    cursorColor: k.accent,
                    onChanged: onChanged,
                    decoration:
                        InputDecoration.collapsed(
                          hintText: 'Paste your key',
                          hintStyle: KType.body.copyWith(color: k.ink3),
                        ).copyWith(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                  ),
                ),
              ),
              KIconButton(
                icon: reveal ? KIcons.eyeSlash : KIcons.eye,
                label: reveal ? 'Hide key' : 'Show key',
                semanticsId: 'label-settings-reveal',
                onPressed: onToggle,
              ),
            ],
          ),
        ),
        const SizedBox(height: KSpace.s2),
        Text(help, style: KType.caption.copyWith(color: k.ink2)),
      ],
    );
  }
}

class _Inline extends StatelessWidget {
  final bool testing;
  final bool ok;
  final bool bad;
  final String text;

  const _Inline({
    required this.testing,
    required this.ok,
    required this.bad,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      liveRegion: true,
      identifier: 'label-settings-result',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!testing)
            Padding(
              padding: const EdgeInsets.only(right: KSpace.s2),
              child: Icon(
                ok ? KIcons.check : KIcons.warning,
                size: 20,
                color: bad ? k.over : k.ink,
              ),
            ),
          Expanded(
            child: Text(
              text,
              style: KType.callout.copyWith(color: bad ? k.over : k.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoveKey extends StatelessWidget {
  final VoidCallback? onTap;

  const _RemoveKey({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final color = onTap == null ? k.ink3 : k.over;
    return Semantics(
      button: true,
      enabled: onTap != null,
      identifier: 'label-settings-remove',
      child: KPressable(
        onTap: onTap,
        child: SizedBox(
          height: KSize.controlH,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(KIcons.trash, size: 20, color: color),
              const SizedBox(width: KSpace.s2),
              Text(
                'Remove key',
                style: KType.bodyStrong.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSkeleton extends StatelessWidget {
  const _SettingsSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KSkeletonRow(lead: false),
      KSkeletonRow(lead: false),
      KSkeletonRow(lead: false),
      SizedBox(height: KSpace.s6),
      KSkeleton(height: KSize.controlH, radius: KRadius.md),
    ],
  );
}
