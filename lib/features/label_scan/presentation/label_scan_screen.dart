import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/media_source_sheet.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/meal_photo_interpreter.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_config.dart';
import 'package:opennutritracker/features/label_scan/domain/label_frame.dart';
import 'package:opennutritracker/features/label_scan/domain/label_photo_preparer.dart';
import 'package:opennutritracker/features/label_scan/domain/label_reader.dart';
import 'package:opennutritracker/features/label_scan/presentation/label_scan_settings_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/create_food_screen.dart';

/// Arguments for [LabelScanScreen]: the meal and day the scanned food will be
/// logged into after it has been checked.
class LabelScanArgs {
  final MealSlotEntity slot;
  final DateTime day;

  const LabelScanArgs({required this.slot, required this.day});
}

enum _Phase { idle, preparing, reading, failed }

/// Kilo: Label scan. Always dark. The photo comes from the system camera,
/// library or Files (a source sheet), and is compressed with ONT's encoder
/// before it is sent; the result opens Create food in label mode to be checked.
class LabelScanScreen extends StatefulWidget {
  final LabelScanArgs args;

  // Replaced in tests, which have no camera, Keychain or network.
  final LabelScanSettings? settings;
  final http.Client? httpClient;
  final LabelPhotoPreparer? preparer;
  final Future<String?> Function()? pickPhoto;

  const LabelScanScreen({
    super.key,
    required this.args,
    this.settings,
    this.httpClient,
    this.preparer,
    this.pickPhoto,
  });

  @override
  State<LabelScanScreen> createState() => _LabelScanScreenState();
}

class _LabelScanScreenState extends State<LabelScanScreen> {
  late final LabelScanSettings _settings =
      widget.settings ?? locator<LabelScanSettings>();
  late final http.Client _http = widget.httpClient ?? locator<http.Client>();
  late final LabelPhotoPreparer _preparer =
      widget.preparer ?? LabelPhotoPreparer();

  _Phase _phase = _Phase.idle;
  MealPhoto? _photo;
  String? _errorTitle;
  String? _errorText;
  bool _errorResend = false;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _first());
  }

  /// On open: check the key, then go straight to the source sheet. Dismissing
  /// it on this first open leaves the screen.
  Future<void> _first() async {
    if (!await _ensureKey() || !mounted) return;
    if (!await _pick() && mounted && _phase == _Phase.idle) {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  /// Without a key there is nothing to send to: say so, and offer settings.
  Future<bool> _ensureKey() async {
    if (await _settings.isReady()) return true;
    if (!mounted || _sheetOpen) return false;
    _sheetOpen = true;
    final open = await showKSheet<bool>(
      context: context,
      title: 'Label scan needs a key',
      primary: Builder(
        builder: (ctx) => KButton(
          'Open label scan settings',
          block: true,
          semanticsId: 'label-scan-open-settings',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Label scan sends a small photo of the label to an AI provider '
            'you choose, using your own API key.',
            style: KType.body.copyWith(color: ctx.k.ink2),
          ),
          const SizedBox(height: KSpace.s4),
          KButton.neutral(
            'Not now',
            block: true,
            semanticsId: 'label-scan-not-now',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          const SizedBox(height: KSpace.s3),
        ],
      ),
    );
    _sheetOpen = false;
    if (!mounted) return false;
    if (open == true) {
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => const LabelScanSettingsScreen(),
        ),
      );
      if (!mounted) return false;
      return _ensureKey();
    }
    unawaited(Navigator.of(context).maybePop());
    return false;
  }

  /// Shows the source sheet and reads the photo. False when nothing was
  /// chosen.
  Future<bool> _pick() async {
    if (_phase != _Phase.idle && _phase != _Phase.failed) return false;
    if (!await _ensureKey() || !mounted) return false;
    try {
      final path = widget.pickPhoto != null
          ? await widget.pickPhoto!()
          : await MediaSourceSheet.pick(context, MediaKind.photo);
      if (path == null || !mounted) return false;
      // The preparer still crops (here: whole) and compresses the photo.
      await _process(path, const CropRect(0, 0, 1, 1));
      return true;
    } catch (e) {
      _fail('Could not open the photo', 'Choose another photo.');
      return true;
    }
  }

  Future<void> _retake() async {
    _reset();
    await _pick();
  }

  Future<void> _process(String path, CropRect crop) async {
    setState(() => _phase = _Phase.preparing);
    final config = await _settings.current();
    if (config == null) {
      if (mounted) setState(() => _phase = _Phase.idle);
      await _ensureKey();
      return;
    }
    try {
      _photo = await _preparer.prepare(path, crop, provider: config.provider);
    } on LabelPhotoTooLarge {
      _fail(
        'The photo is too large to send',
        'It could not be made small enough. Take it again closer to the label.',
      );
      return;
    } catch (_) {
      _fail('Could not read that photo', 'Take another photo of the label.');
      return;
    }
    await _send(config);
  }

  Future<void> _send([LabelScanConfig? known]) async {
    final photo = _photo;
    if (photo == null) return _reset();
    final config = known ?? await _settings.current();
    if (config == null) return _reset();
    setState(() => _phase = _Phase.reading);
    try {
      final result = await LabelReader(
        config.client(_http),
      ).read(mediaType: photo.mediaType, base64Data: _base64(photo));
      if (!mounted) return;
      _open(result);
    } on MealInterpreterException catch (e) {
      _fail('Could not read the label', describeLabelFailure(e), resend: true);
    } on LabelParseException {
      _fail(
        'The label was not readable',
        'No values could be read. Fit the whole nutrition table in the photo '
            'and take it again.',
      );
    } catch (_) {
      _fail('Could not read the label', 'Try again.', resend: true);
    }
  }

  void _open(LabelResult r) {
    final navigator = Navigator.of(context);
    final host = Navigator.of(context, rootNavigator: true).context;
    final args = widget.args;
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => CreateFoodScreen(
          args: CreateFoodArgs(
            slot: args.slot,
            day: args.day,
            fromLabel: true,
            servingG: r.servingG,
            perServing: r.perServing,
            kcal: r.kcal,
            fat: r.fatG,
            saturatedFat: r.saturatedFatG,
            carbs: r.carbsG,
            sugars: r.sugarsG,
            fibre: r.fibreG,
            protein: r.proteinG,
            saltG: r.saltG,
          ),
        ),
      ),
    );
    if (r.energyFromKj) {
      showKToast(host, 'Energy was printed in kJ and converted to kcal.');
    }
  }

  void _fail(String title, String text, {bool resend = false}) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.failed;
      _errorTitle = title;
      _errorText = text;
      _errorResend = resend && _photo != null;
    });
  }

  void _reset() {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.idle;
      _photo = null;
    });
  }

  static String _base64(MealPhoto photo) => base64Encode(photo.bytes);

  @override
  Widget build(BuildContext context) {
    // Always dark, whatever the app theme: the tokens resolve to dark here.
    return Theme(
      data: buildKiloTheme(Brightness.dark),
      child: Builder(builder: _body),
    );
  }

  Widget _body(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final k = context.k;
    final busy = _phase == _Phase.preparing || _phase == _Phase.reading;
    return Scaffold(
      backgroundColor: KiloPrimitives.grey1000,
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          KLayout.margin,
          top < KLayout.statusBar ? KLayout.statusBar : top,
          KLayout.margin,
          (bottom > 0 ? bottom : KSpace.s3) + KSpace.s3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: const Offset(-10, 0),
                child: KIconButton(
                  icon: KIcons.x,
                  label: 'Close',
                  color: KiloPrimitives.grey0,
                  semanticsId: 'label-scan-close',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: LayoutBuilder(
                  builder: (context, c) {
                    var w = c.maxWidth - 2 * KSpace.s12;
                    var h = w / labelFrameAspect;
                    final room = c.maxHeight - KSpace.s16 * 1.5;
                    if (h > room) {
                      h = room;
                      w = h * labelFrameAspect;
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_phase != _Phase.failed) ...[
                          _Frame(width: w, height: h, busy: busy),
                          const SizedBox(height: KSpace.s4),
                        ],
                        _Caption(
                          phase: _phase,
                          bytes: _photo?.bytes.length,
                          title: _errorTitle,
                          text: _errorText,
                          onRetry: _errorResend ? _send : _retake,
                          retryLabel: _errorResend
                              ? 'Try again'
                              : 'Take another photo',
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            KButton(
              'Take photo of the label',
              icon: KIcons.camera,
              block: true,
              semanticsId: 'label-scan-shutter',
              onPressed: busy ? null : _pick,
            ),
            const SizedBox(height: KSpace.s3),
            Text(
              'Works when there is no barcode. The photo is made smaller, '
              'then read by your AI provider.',
              textAlign: TextAlign.center,
              style: KType.label.copyWith(color: k.ink2),
            ),
          ],
        ),
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  final double width;
  final double height;
  final bool busy;

  const _Frame({required this.width, required this.height, required this.busy});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    Widget inner;
    if (busy) {
      inner = Padding(
        padding: const EdgeInsets.all(KSpace.s6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            KSkeleton.line(width: 140, height: 16),
            SizedBox(height: KSpace.s4),
            KSkeleton.line(height: 12),
            SizedBox(height: KSpace.s3),
            KSkeleton.line(height: 12),
            SizedBox(height: KSpace.s3),
            KSkeleton.line(width: 180, height: 12),
            SizedBox(height: KSpace.s3),
            KSkeleton.line(height: 12),
          ],
        ),
      );
    } else {
      inner = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(KIcons.scan, size: 40, color: KiloPrimitives.grey0),
          const SizedBox(height: KSpace.s2),
          Text(
            'Fit the whole nutrition table in the photo',
            style: KType.callout.copyWith(color: k.ink),
          ),
        ],
      );
    }
    return Semantics(
      identifier: 'label-scan-frame',
      label: 'Nutrition label photo',
      child: Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KRadius.xl),
          border: Border.all(
            color: KiloPrimitives.grey0,
            width: KSize.hairline * 2,
          ),
        ),
        child: inner,
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  final _Phase phase;
  final int? bytes;
  final String? title;
  final String? text;
  final VoidCallback onRetry;
  final String retryLabel;

  const _Caption({
    required this.phase,
    required this.bytes,
    required this.title,
    required this.text,
    required this.onRetry,
    required this.retryLabel,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    switch (phase) {
      case _Phase.failed:
        return KErrorState(
          title: title ?? 'Something went wrong',
          text: text ?? '',
          onRetry: onRetry,
          retryLabel: retryLabel,
        );
      case _Phase.preparing:
        return Semantics(
          liveRegion: true,
          child: Text(
            'Shrinking the photo',
            style: KType.body.copyWith(color: k.ink),
          ),
        );
      case _Phase.reading:
        return Semantics(
          liveRegion: true,
          child: Column(
            children: [
              Text(
                'Reading the label',
                style: KType.body.copyWith(color: k.ink),
              ),
              if (bytes != null)
                Text(
                  'Sending a ${(bytes! / 1024).round()} KB photo',
                  style: KType.label.copyWith(color: k.ink2),
                ),
            ],
          ),
        );
      case _Phase.idle:
        return Text(
          'Take a clear photo of the nutrition table',
          style: KType.body.copyWith(color: k.ink),
        );
    }
  }
}
