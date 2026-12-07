import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/secure_app_storage_provider.dart';
import 'package:opennutritracker/features/add_meal/data/voice/speech_to_text_dictation_service.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/resolve_parsed_meals_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/voice/dictation_service.dart';
import 'package:opennutritracker/features/add_meal/presentation/voice/dictation_session.dart';
import 'package:opennutritracker/features/add_meal/util/meal_text_parser.dart';
import 'package:opennutritracker/features/add_meal/util/portion_match.dart';
import 'package:opennutritracker/features/add_meal/util/portion_unit.dart';
import 'package:opennutritracker/features/log_food/domain/food_amount.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/log_food/presentation/kilo_food_routes.dart';
import 'package:url_launcher/url_launcher.dart';

/// Arguments for [VoiceScreen]: the meal and day the foods are logged into.
class VoiceArgs {
  final MealSlotEntity slot;
  final DateTime day;

  const VoiceArgs({required this.slot, required this.day});
}

enum _Phase { idle, listening, matching, results, error }

enum _Problem { microphone, recognizer, offline }

/// One matched food on the review list.
class _VoiceRow {
  final ResolvedMealItem item;
  final int index;
  final double grams;
  final String unit;
  final String sub;
  final bool included;

  const _VoiceRow({
    required this.item,
    required this.index,
    required this.grams,
    required this.unit,
    required this.sub,
    required this.included,
  });

  MealEntity? get meal => item.isResolved ? item.candidates[index] : null;

  double get kcal => meal == null ? 0 : FoodAmount.totals(meal!, grams).kcal;

  _VoiceRow copyWith({
    int? index,
    double? grams,
    String? unit,
    String? sub,
    bool? included,
  }) => _VoiceRow(
    item: item,
    index: index ?? this.index,
    grams: grams ?? this.grams,
    unit: unit ?? this.unit,
    sub: sub ?? this.sub,
    included: included ?? this.included,
  );
}

/// Kilo: say what you ate, confirm the foods that were matched, log them.
/// Dictation, the text parser and the food matching are ONT's.
class VoiceScreen extends StatefulWidget {
  final VoiceArgs args;

  /// Replaced in tests. Defaults to the platform recognizer.
  final DictationService? service;

  /// Replaced in tests. Defaults to the registered use case.
  final ResolveParsedMealsUseCase? resolver;

  const VoiceScreen({
    super.key,
    required this.args,
    this.service,
    this.resolver,
  });

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  static const _languageKey = 'VoiceInputLanguage';
  static final _platformService = SpeechToTextDictationService();

  final _text = TextEditingController();
  late final DictationSession _session = DictationSession(
    widget.service ?? _platformService,
  )..addListener(_onSession);

  DictationLanguage _language = DictationLanguage.english;
  _Phase _phase = _Phase.idle;
  _Problem? _problem;
  List<_VoiceRow> _rows = const [];
  int _pendingCount = 0;
  int _generation = 0;
  String _matchedText = '';
  bool _noItems = false;

  @override
  void initState() {
    super.initState();
    _loadLanguage();
  }

  @override
  void dispose() {
    _session
      ..removeListener(_onSession)
      ..dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadLanguage() async {
    try {
      final stored = await SecureAppStorageProvider.secureAppStorage.read(
        key: _languageKey,
      );
      if (stored != null && stored.isNotEmpty && mounted) {
        _language = DictationLanguage(stored);
      }
    } catch (_) {
      // English is fine.
    }
  }

  void _onSession() {
    if (!mounted) return;
    if (_session.isListening) {
      final t = _session.text;
      _text.value = TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: t.length),
      );
    }
    setState(() {
      if (_session.isListening) {
        _phase = _Phase.listening;
      } else if (_phase == _Phase.listening) {
        // Ended with nothing heard: back to where it was.
        _phase = _rows.isEmpty && !_noItems ? _Phase.idle : _Phase.results;
      }
    });
  }

  Future<void> _toggleMic() async {
    if (_session.isListening) {
      await _session.stop();
      return;
    }
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    try {
      await _session.start(
        language: _language,
        existingText: '',
        onComplete: (text) {
          if (!mounted) return;
          _text.text = text;
          _match(text);
        },
      );
    } on DictationUnavailableException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _problem = e.reason == DictationUnavailable.permission
            ? _Problem.microphone
            : _Problem.recognizer;
      });
    }
  }

  Future<bool> _online() async {
    try {
      final r = await InternetAddress.lookup(
        'world.openfoodfacts.org',
      ).timeout(const Duration(seconds: 3));
      return r.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _match(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    final token = ++_generation;
    final parsed = parseMealText(text);
    _matchedText = text;
    if (parsed.items.isEmpty) {
      setState(() {
        _rows = const [];
        _noItems = true;
        _phase = _Phase.results;
        _problem = null;
      });
      return;
    }
    setState(() {
      _noItems = false;
      _problem = null;
      _pendingCount = parsed.items.length;
      _phase = _Phase.matching;
    });
    try {
      final resolver = widget.resolver ?? locator<ResolveParsedMealsUseCase>();
      final resolved = await resolver.resolve(parsed.items);
      if (!mounted || token != _generation) return;
      if (resolved.every((r) => !r.isResolved) && !await _online()) {
        if (!mounted || token != _generation) return;
        setState(() {
          _phase = _Phase.error;
          _problem = _Problem.offline;
        });
        return;
      }
      if (!mounted || token != _generation) return;
      setState(() {
        _rows = [for (final r in resolved) _rowFor(r, 0)];
        _phase = _Phase.results;
      });
    } catch (_) {
      if (!mounted || token != _generation) return;
      setState(() {
        _phase = _Phase.error;
        _problem = _Problem.offline;
      });
    }
  }

  /// Works out the amount of [item]'s candidate [index] from what was said.
  static _VoiceRow _rowFor(ResolvedMealItem item, int index) {
    if (!item.isResolved) {
      return _VoiceRow(
        item: item,
        index: 0,
        grams: 0,
        unit: 'g',
        sub: 'No match. Tap to search.',
        included: false,
      );
    }
    final meal = item.candidates[index];
    final p = item.parsed;
    final base = FoodAmount.baseUnit(meal);
    final units = FoodAmount.unitsFor(meal);

    _VoiceRow row(double grams, String unit, String sub) => _VoiceRow(
      item: item,
      index: index,
      grams: grams,
      unit: unit,
      sub: sub,
      included: true,
    );

    // The default: the first serving the food offers, else its base unit.
    _VoiceRow fallback(String why) {
      final u = units.length > 1 && units[1].label != 'package'
          ? units[1]
          : units.first;
      final grams = u.defaultAmount * u.gramsPerUnit;
      return row(
        grams,
        u.storedUnit,
        '$why Using ${KFormat.decimal(grams)} $base.',
      );
    }

    final q = p.quantity;
    if (q == null) return fallback('Amount not stated.');

    final mass = switch (p.unit) {
      'g' || 'ml' || 'g/ml' => q,
      'oz' => q * 28.3495,
      'fl.oz' => q * 29.5735,
      _ => null,
    };
    if (mass != null) {
      return row(mass, base, '${KFormat.decimal(mass)} $base');
    }

    // A count: "2 eggs", "a slice of toast".
    FoodAmountUnit? counted;
    final portions = meal.portions;
    if (portions.isNotEmpty && !meal.portionsUnavailable) {
      final i =
          matchPortionToKey(p.portion, portions) ??
          matchPortionToQuery(p.query, portions);
      if (i != null) {
        final stored = portionUnit(i);
        counted = units.where((u) => u.storedUnit == stored).firstOrNull;
      }
      counted ??= units.length > 1 && units[1].label != 'package'
          ? units[1]
          : null;
    } else {
      counted = units.where((u) => u.storedUnit == 'serving').firstOrNull;
    }
    if (counted == null) return fallback('Amount unclear.');
    final word = counted.label == 'serving' && q != 1
        ? 'servings'
        : counted.label;
    return row(
      q * counted.gramsPerUnit,
      counted.storedUnit,
      '${KFormat.decimal(q)} $word',
    );
  }

  int get _included => _rows.where((r) => r.included).length;

  void _toggle(int i) {
    final r = _rows[i];
    if (!r.item.isResolved) return;
    HapticFeedback.selectionClick();
    setState(() => _rows = [..._rows]..[i] = r.copyWith(included: !r.included));
  }

  Future<void> _edit(int i) async {
    final r = _rows[i];
    if (!r.item.isResolved) {
      await KiloFoodRoutes.addFood(
        context,
        slot: widget.args.slot,
        day: widget.args.day,
      );
      return;
    }
    final base = FoodAmount.baseUnit(r.meal!);
    final amount = TextEditingController(text: KFormat.decimal(r.grams));
    var picked = r.index;
    final result = await showKSheet<({int index, double? grams})>(
      context: context,
      title: 'Change food',
      scrollable: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final candidates = r.item.candidates.take(6).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KList(
                children: [
                  for (var c = 0; c < candidates.length; c++)
                    KRow(
                      title: candidates[c].name ?? 'Food',
                      sub: candidates[c].brands,
                      semanticsId: 'voice-candidate-$c',
                      onTap: () => setSheet(() => picked = c),
                      trailing: picked == c
                          ? Icon(KIcons.check, size: 24, color: ctx.k.ink)
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: KSpace.s4),
              KField(
                label: 'Amount',
                controller: amount,
                numeric: true,
                unit: base,
                semanticsId: 'voice-amount-field',
              ),
              const SizedBox(height: KSpace.s4),
            ],
          );
        },
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          'Save changes',
          block: true,
          semanticsId: 'voice-save-change',
          onPressed: () {
            final g = double.tryParse(amount.text.replaceAll(',', '.'));
            Navigator.of(ctx).pop((
              index: picked,
              grams: g != null && g > 0 && g != r.grams ? g : null,
            ));
          },
        ),
      ),
    );
    amount.dispose();
    if (result == null || !mounted) return;
    var next = result.index == r.index
        ? r
        : _rowFor(r.item, result.index).copyWith(included: r.included);
    final grams = result.grams;
    if (grams != null) {
      final b = FoodAmount.baseUnit(next.meal!);
      next = next.copyWith(
        grams: grams,
        unit: b,
        sub: '${KFormat.decimal(grams)} $b',
      );
    }
    setState(() => _rows = [..._rows]..[i] = next);
  }

  Future<void> _submit() async {
    final chosen = [
      for (final r in _rows)
        if (r.included && r.meal != null)
          FoodToLog(meal: r.meal!, unit: r.unit, amount: r.grams),
    ];
    if (chosen.isEmpty) return;
    final logFood = locator<LogFoodUsecase>();
    final slot = widget.args.slot;
    final day = widget.args.day;
    final navigator = Navigator.of(context);
    final messenger = navigator.context;
    HapticFeedback.lightImpact();
    unawaited(_session.cancel());
    // Optimistic: back to Today at once, write after.
    navigator.popUntil((r) => r.isFirst);
    try {
      final logged = await logFood.logAll(chosen, slot, day);
      if (logged.isNotEmpty && messenger.mounted) {
        final n = logged.length;
        showKToast(
          messenger,
          '$n ${n == 1 ? 'food' : 'foods'} added to ${slot.name}',
          actionLabel: 'Undo',
          onAction: () => logFood.removeAll(logged),
        );
      }
    } catch (_) {
      if (messenger.mounted) {
        showKToast(messenger, 'Foods not added. Try again.');
      }
    }
  }

  ImageProvider? _imageOf(MealEntity? m) {
    if (m == null) return null;
    final own = LocalPhoto.of(m.localImagePath);
    if (own != null) return own;
    final url = m.thumbnailImageUrl ?? m.mainImageUrl;
    if (url != null && url.startsWith('http')) {
      return CachedNetworkImageProvider(url);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final n = _included;
    final micBlocked = _phase == _Phase.error && _problem != _Problem.offline;
    final edited =
        _text.text.trim().isNotEmpty &&
        _text.text.trim() != _matchedText &&
        _phase != _Phase.listening &&
        _phase != _Phase.matching;
    return KPage(
      topBar: const KTopBar(),
      actionBar: KActionBar(
        children: [
          KButton(
            n == 0 ? 'Log foods' : 'Log $n ${n == 1 ? 'food' : 'foods'}',
            block: true,
            semanticsId: 'voice-log',
            onPressed: n > 0 && _phase == _Phase.results ? _submit : null,
          ),
        ],
      ),
      children: [
        const KScreenTitle('Say what you ate'),
        if (micBlocked) ...[_micProblem(context), _typeField()] else _well(),
        if (edited) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: KButton.tonal(
              'Find foods',
              semanticsId: 'voice-find-foods',
              onPressed: () => _match(_text.text),
            ),
          ),
        ],
        ..._body(context),
      ],
    );
  }

  Widget _well() {
    final k = context.k;
    final listening = _phase == _Phase.listening;
    return KWell(
      padding: const EdgeInsets.fromLTRB(
        KSpace.s5,
        KSpace.s3,
        KSpace.s3,
        KSpace.s3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              identifier: 'voice-transcript',
              child: Padding(
                padding: const EdgeInsets.only(top: KSpace.s2),
                child: TextField(
                  controller: _text,
                  readOnly: listening,
                  minLines: 2,
                  maxLines: 6,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  style: KType.body.copyWith(color: k.ink),
                  cursorColor: k.ink,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _match,
                  decoration: InputDecoration.collapsed(
                    hintText: listening
                        ? 'Listening'
                        : 'Say what you ate, for example: two eggs and a '
                              'slice of toast',
                    hintStyle: KType.body.copyWith(color: k.ink3),
                  ).copyWith(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: KSpace.s2),
          _Mic(
            listening: listening,
            again: _phase == _Phase.results || _phase == _Phase.error,
            onPressed: _phase == _Phase.matching ? null : _toggleMic,
          ),
        ],
      ),
    );
  }

  Widget _typeField() => KField(
    label: 'Type it instead',
    controller: _text,
    hint: 'Two eggs and a slice of toast',
    maxLines: 3,
    textInputAction: TextInputAction.done,
    semanticsId: 'voice-type-field',
    onChanged: (_) => setState(() {}),
    onSubmitted: (v) {
      setState(() => _problem = null);
      _match(v);
    },
  );

  Widget _micProblem(BuildContext context) {
    final denied = _problem == _Problem.microphone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KErrorState(
          title: denied ? 'Microphone is off' : 'Speech is not available',
          text: denied
              ? 'Allow the microphone and speech recognition for Kilo in '
                    'Settings, then try again.'
              : 'This phone has no speech recognition to use. Type what you '
                    'ate instead.',
          onRetry: _toggleMic,
        ),
        if (denied)
          KButton.neutral(
            'Open Settings',
            semanticsId: 'voice-open-settings',
            onPressed: () => launchUrl(Uri.parse('app-settings:')),
          ),
      ],
    );
  }

  List<Widget> _body(BuildContext context) {
    switch (_phase) {
      case _Phase.idle:
      case _Phase.listening:
        return const [];
      case _Phase.matching:
        return [
          const KSectionHead('Finding foods'),
          KList(
            children: [
              for (var i = 0; i < _pendingCount; i++)
                const KSkeletonRow(titleWidth: 140),
            ],
          ),
        ];
      case _Phase.error:
        if (_problem != _Problem.offline) return const [];
        return [
          KErrorState(
            title: 'No connection',
            text: 'Matching foods needs the internet. Connect, then try again.',
            onRetry: () => _match(_matchedText),
          ),
        ];
      case _Phase.results:
        if (_noItems || _rows.isEmpty) {
          return const [
            KEmptyState(
              title: 'No foods found',
              text:
                  'Say or type each food with its amount, for example: two '
                  'eggs and a slice of toast.',
            ),
          ];
        }
        final count = _rows.length;
        return [
          KSectionHead('$count ${count == 1 ? 'food' : 'foods'} found'),
          KCascade(
            revealKey: _generation,
            children: [
              KList(
                children: [for (var i = 0; i < _rows.length; i++) _rowView(i)],
              ),
            ],
          ),
        ];
    }
  }

  Widget _rowView(int i) {
    final r = _rows[i];
    final name = r.item.isResolved
        ? (r.meal!.name ?? r.item.parsed.query)
        : r.item.parsed.query;
    return KRow(
      lead: KFoodThumb(image: _imageOf(r.meal)),
      title: name,
      sub: r.sub,
      semanticsId: 'voice-row-$i',
      onTap: () => _edit(i),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (r.item.isResolved)
            KRowValue(KFormat.integer(r.kcal), unit: 'kcal'),
          const SizedBox(width: KSpace.s3),
          _Check(
            on: r.included,
            enabled: r.item.isResolved,
            label: '${r.included ? 'Skip' : 'Log'} $name',
            onTap: () => _toggle(i),
          ),
        ],
      ),
    );
  }
}

/// The 44 pt include toggle at the end of a row: filled accent when the
/// food will be logged (a done state), an outline when skipped.
class _Check extends StatelessWidget {
  final bool on;
  final bool enabled;
  final String label;
  final VoidCallback onTap;

  const _Check({
    required this.on,
    required this.enabled,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      button: true,
      checked: on,
      enabled: enabled,
      label: label,
      identifier: 'voice-check',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : KMotion.tint,
          width: KSize.tapMin,
          height: KSize.tapMin,
          decoration: BoxDecoration(
            color: on ? k.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(KRadius.md),
            border: Border.all(
              color: on ? k.accent : k.lineControl,
              width: KLayout.hairline,
            ),
          ),
          child: AnimatedOpacity(
            opacity: on ? 1 : 0,
            duration: context.reduceMotion ? Duration.zero : KMotion.tint,
            child: Icon(KIcons.check, size: 24, color: k.onAccent),
          ),
        ),
      ),
    );
  }
}

/// The round filled mic at the right of the transcript. It pulses gently
/// while listening (still under Reduce Motion).
class _Mic extends StatefulWidget {
  final bool listening;
  final bool again;
  final VoidCallback? onPressed;

  const _Mic({
    required this.listening,
    required this.again,
    required this.onPressed,
  });

  @override
  State<_Mic> createState() => _MicState();
}

class _MicState extends State<_Mic> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Mic old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.listening && !context.reduceMotion) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.listening
        ? 'Stop listening'
        : (widget.again ? 'Speak again' : 'Speak');
    return ScaleTransition(
      scale: Tween<double>(
        begin: 1,
        end: 1.12,
      ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: KIconButton(
        icon: widget.listening ? KIcons.stop : KIcons.microphone,
        label: label,
        variant: KIconButtonVariant.filled,
        semanticsId: 'voice-mic',
        onPressed: widget.onPressed,
      ),
    );
  }
}
