import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';

/// First screen shown on launch: the Kilo mark settling in, after which it
/// routes on to the main screen (returning user) or onboarding (first run).
///
/// The native launch screen is a blank canvas in the same colour (white, or
/// the dark canvas), so the hand-off from it to this screen is seamless.
class SplashScreen extends StatefulWidget {
  /// Whether the user has already completed onboarding. Decides where the
  /// splash routes once the animation finishes.
  final bool userInitialized;

  const SplashScreen({super.key, required this.userInitialized});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _markSize = 112.0;
  static const _settle = Duration(milliseconds: 500);
  static const _hold = Duration(milliseconds: 450);

  late final AnimationController _controller;
  late final Animation<double> _in;
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _settle);
    _in = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

    // Honour the OS "reduce motion" setting: no animation, just move on.
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduceMotion) {
      _controller.value = 1;
      _timer = Timer(const Duration(milliseconds: 400), _goNext);
    } else {
      _controller.forward();
      _timer = Timer(_settle + _hold, _goNext);
    }
  }

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacementNamed(
      widget.userInitialized
          ? NavigationOptions.mainRoute
          : NavigationOptions.onboardingRoute,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: FadeTransition(
          opacity: _in,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1).animate(_in),
            child: Semantics(
              label: 'Kilo',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_markSize * 0.225),
                child: Image.asset(
                  isDark
                      ? 'assets/icon/kilo_icon_dark_1024.png'
                      : 'assets/icon/kilo_icon_1024.png',
                  width: _markSize,
                  height: _markSize,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
