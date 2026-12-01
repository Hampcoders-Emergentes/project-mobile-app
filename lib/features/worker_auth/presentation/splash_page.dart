import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/worker_theme.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key, required this.destination});

  final Widget destination;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 0.6,
    end: 1,
  ).chain(CurveTween(curve: Curves.easeOutBack)).animate(_controller);
  late final Animation<double> _fade = _controller.drive(
    CurveTween(curve: const Interval(0, 0.6)),
  );
  bool _started = false;
  Timer? _hold;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    } else {
      _animate();
    }
  }

  Future<void> _animate() async {
    try {
      await _controller.forward().orCancel;
      if (mounted) _hold = Timer(const Duration(milliseconds: 400), _open);
    } on TickerCanceled {
      // The splash was removed before the animation ended.
    }
  }

  void _open() {
    if (!mounted) return;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 700);
    Navigator.of(context).pushReplacement<void, void>(
      PageRouteBuilder<void>(
        transitionDuration: duration,
        pageBuilder: (_, _, _) => widget.destination,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _hold?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FadeTransition(
        opacity: _fade,
        child: ScaleTransition(
          scale: _scale,
          child: Image.asset(
            WorkerTheme.logoAsset,
            width: 128,
            height: 128,
            semanticLabel: 'ElectroLink',
          ),
        ),
      ),
    ),
  );
}
