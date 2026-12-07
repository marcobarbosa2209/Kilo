import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/presentation/scanner_orientation_mixin.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/presentation/kilo_food_routes.dart';
import 'package:opennutritracker/features/scanner/presentation/scanner_bloc.dart';
import 'package:opennutritracker/features/scanner/util/barcode_check_digit.dart';

/// Arguments for [BarcodeScreen]: the meal and day a found food is logged
/// into.
class BarcodeArgs {
  final MealSlotEntity slot;
  final DateTime day;

  const BarcodeArgs({required this.slot, required this.day});
}

/// Kilo: scan a barcode to find a packaged food. An always-dark camera
/// screen. A found food opens Food detail in place of this screen; one that
/// is not found offers Create food. The number can be typed instead.
class BarcodeScreen extends StatefulWidget {
  final BarcodeArgs args;

  /// Replaced in tests, which have no camera.
  final ScannerBloc? bloc;

  const BarcodeScreen({super.key, required this.args, this.bloc});

  @override
  State<BarcodeScreen> createState() => _BarcodeScreenState();
}

class _BarcodeScreenState extends State<BarcodeScreen>
    with WidgetsBindingObserver, ScannerOrientationMixin {
  static final _log = Logger('BarcodeScreen');

  late final ScannerBloc _bloc = widget.bloc ?? locator<ScannerBloc>();
  MobileScannerController? _camera;

  /// Latch: one lookup at a time, and one navigation per found food.
  String? _code;
  String? _foundName;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    if (widget.bloc == null) _camera = MobileScannerController();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final camera = _camera;
    if (camera != null) unawaited(camera.dispose());
    if (widget.bloc == null) unawaited(_bloc.close());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    if (camera == null || !camera.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        unawaited(camera.stop());
      case AppLifecycleState.resumed:
        unawaited(camera.start());
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_code != null) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || barcode.type != BarcodeType.product) continue;
      _lookUp(raw);
      return;
    }
  }

  void _lookUp(String code) {
    _log.fine('Looking up barcode $code');
    setState(() {
      _code = code;
      _foundName = null;
    });
    _bloc.add(ScannerLoadProductEvent(barcode: code));
  }

  void _scanAgain() => setState(() {
    _code = null;
    _foundName = null;
  });

  Future<void> _onState(BuildContext _, ScannerState state) async {
    if (state is ScannerLoadedState) {
      HapticFeedback.mediumImpact();
      setState(() => _foundName = state.product.name ?? 'Food found');
      // A beat to read the name, then Food detail replaces this screen.
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      final navigator = Navigator.of(context);
      final args = widget.args;
      navigator.pop();
      await KiloFoodRoutes.openFood(
        navigator.context,
        meal: state.product,
        slot: args.slot,
        day: args.day,
      );
    } else if (state is ScannerFailedState) {
      HapticFeedback.heavyImpact();
      await _showFailure(state.type);
    }
  }

  Future<void> _showFailure(ScannerFailedStateType type) async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    final code = _code ?? '';
    final notFound = type == ScannerFailedStateType.productNotFound;
    final action = await showKSheet<_FailAction>(
      context: context,
      title: notFound ? 'Food not found' : 'Could not look it up',
      primary: Builder(
        builder: (ctx) => KButton(
          notFound ? 'Create food' : 'Try again',
          block: true,
          semanticsId: notFound ? 'barcode-create-food' : 'barcode-retry',
          onPressed: () => Navigator.of(
            ctx,
          ).pop(notFound ? _FailAction.create : _FailAction.retry),
        ),
      ),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            notFound
                ? 'No food with barcode $code.'
                : 'Check your connection, then try barcode $code again.',
            style: KType.body.copyWith(color: ctx.k.ink2),
          ),
          const SizedBox(height: KSpace.s4),
          KButton.neutral(
            'Scan again',
            block: true,
            semanticsId: 'barcode-scan-again',
            onPressed: () => Navigator.of(ctx).pop(_FailAction.scanAgain),
          ),
          const SizedBox(height: KSpace.s3),
        ],
      ),
    );
    _sheetOpen = false;
    if (!mounted) return;
    switch (action) {
      case _FailAction.create:
        final navigator = Navigator.of(context);
        final args = widget.args;
        navigator.pop();
        await KiloFoodRoutes.createFood(
          navigator.context,
          slot: args.slot,
          day: args.day,
        );
      case _FailAction.retry:
        _bloc.add(ScannerLoadProductEvent(barcode: code));
      case _FailAction.scanAgain || null:
        _scanAgain();
    }
  }

  Future<void> _typeNumber() async {
    final controller = TextEditingController();
    String? error;
    final submitted = await showKSheet<String>(
      context: context,
      title: 'Type the number',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void submit() {
            final v = controller.text.trim();
            if (!isValidBarcodeCheckDigit(v)) {
              setSheet(
                () => error =
                    'That is not a valid barcode. Check the digits under '
                    'the bars.',
              );
              return;
            }
            Navigator.of(ctx).pop(v);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KField(
                label: 'Barcode number',
                controller: controller,
                hint: '5000159484695',
                keyboardType: TextInputType.number,
                autofocus: true,
                error: error,
                help: error == null
                    ? 'The 8 to 14 digits under the bars'
                    : null,
                semanticsId: 'barcode-number-field',
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(14),
                ],
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => submit(),
              ),
              const SizedBox(height: KSpace.s4),
              KButton(
                'Find food',
                block: true,
                semanticsId: 'barcode-find-food',
                onPressed: submit,
              ),
              const SizedBox(height: KSpace.s3),
            ],
          );
        },
      ),
    );
    controller.dispose();
    if (submitted != null && mounted) _lookUp(submitted);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return BlocListener<ScannerBloc, ScannerState>(
      bloc: _bloc,
      listener: _onState,
      child: Scaffold(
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
                    semanticsId: 'barcode-close',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
              const Spacer(),
              _Frame(camera: _camera, onDetect: _onDetect),
              const SizedBox(height: KSpace.s4),
              _Caption(
                code: _code,
                foundName: _foundName,
                cameraBlocked: false,
              ),
              const Spacer(),
              Center(child: _TypePill(onTap: _typeNumber)),
            ],
          ),
        ),
      ),
    );
  }
}

enum _FailAction { create, retry, scanAgain }

/// The scan frame: a white 2 px rounded border with the live preview
/// inside it.
class _Frame extends StatelessWidget {
  final MobileScannerController? camera;
  final void Function(BarcodeCapture) onDetect;

  const _Frame({required this.camera, required this.onDetect});

  @override
  Widget build(BuildContext context) {
    const stroke = KSize.hairline * 2;
    final shape = BorderRadius.circular(KRadius.lg);
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth - 2 * KSpace.s6;
        return Center(
          child: Semantics(
            identifier: 'barcode-scan-area',
            label: 'Camera view for scanning a barcode',
            child: Container(
              width: width,
              height: width * 3 / 5,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: shape,
                border: Border.all(color: KiloPrimitives.grey0, width: stroke),
              ),
              child: camera == null
                  ? const SizedBox.shrink()
                  : MobileScanner(
                      controller: camera,
                      onDetect: onDetect,
                      errorBuilder: (context, error) =>
                          _CameraOff(denied: _isDenied(error)),
                    ),
            ),
          ),
        );
      },
    );
  }

  static bool _isDenied(MobileScannerException e) =>
      e.errorCode == MobileScannerErrorCode.permissionDenied;
}

class _CameraOff extends StatelessWidget {
  final bool denied;

  const _CameraOff({required this.denied});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(KSpace.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(KIcons.cameraSlash, size: 24, color: KiloPrimitives.grey0),
          const SizedBox(height: KSpace.s2),
          Text(
            denied ? 'Camera access is off' : 'Camera not available',
            style: KType.headline.copyWith(color: KiloPrimitives.grey0),
          ),
          const SizedBox(height: KSpace.s1),
          Text(
            denied
                ? 'Allow the camera for Kilo in Settings, or type the number.'
                : 'Type the number under the bars instead.',
            style: KType.callout.copyWith(color: KiloPrimitives.grey50),
          ),
        ],
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  final String? code;
  final String? foundName;
  final bool cameraBlocked;

  const _Caption({
    required this.code,
    required this.foundName,
    required this.cameraBlocked,
  });

  @override
  Widget build(BuildContext context) {
    final style = KType.body.copyWith(color: KiloPrimitives.grey0);
    final Widget child;
    if (foundName != null) {
      child = Text(foundName!, style: style, textAlign: TextAlign.center);
    } else if (code != null) {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: KSpace.s4,
            height: KSpace.s4,
            child: CircularProgressIndicator(
              strokeWidth: KSize.hairline * 2,
              color: KiloPrimitives.grey0,
            ),
          ),
          const SizedBox(width: KSpace.s2),
          Text('Looking up $code', style: style),
        ],
      );
    } else {
      child = Text(
        'Point the camera at the barcode',
        style: style,
        textAlign: TextAlign.center,
      );
    }
    return Semantics(liveRegion: true, child: Center(child: child));
  }
}

/// The neutral pill under the frame: grey 50 with dark text, in both themes.
class _TypePill extends StatelessWidget {
  final VoidCallback onTap;

  const _TypePill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      identifier: 'barcode-type-number',
      excludeSemantics: true,
      label: 'Type the number',
      child: KPressable(
        onTap: onTap,
        child: Container(
          height: KSize.controlH,
          padding: const EdgeInsets.symmetric(horizontal: KSpace.s6),
          decoration: BoxDecoration(
            color: KiloPrimitives.grey50,
            borderRadius: BorderRadius.circular(KRadius.full),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                KIcons.keyboard,
                size: 20,
                color: KiloPrimitives.grey1000,
              ),
              const SizedBox(width: KSpace.s3),
              Text(
                'Type the number',
                style: KType.headline.copyWith(color: KiloPrimitives.grey1000),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
