import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class StaffSignatureController extends ChangeNotifier {
  final _strokes = <List<Offset>>[];

  bool get hasSignature => _strokes.any((stroke) => stroke.length > 1);

  void _begin(Offset point) {
    _strokes.add([point]);
    notifyListeners();
  }

  void _extend(Offset point) {
    if (_strokes.isEmpty || _strokes.last.last == point) return;
    _strokes.last.add(point);
    notifyListeners();
  }

  void clear() {
    _strokes.clear();
    notifyListeners();
  }

  Future<Uint8List> png() async {
    const size = Size(680, 240);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    _draw(canvas, size);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(
        size.width.toInt(),
        size.height.toInt(),
      );
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('Unable to encode signature');
        return bytes.buffer.asUint8List(
          bytes.offsetInBytes,
          bytes.lengthInBytes,
        );
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  void _draw(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.darkNavy
      ..strokeWidth = size.height / 60
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in _strokes) {
      if (stroke.length < 2) continue;
      final path = Path()
        ..moveTo(stroke.first.dx * size.width, stroke.first.dy * size.height);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx * size.width, point.dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }
}

class StaffChecklistSignaturePad extends StatefulWidget {
  const StaffChecklistSignaturePad({
    super.key,
    required this.controller,
    required this.enabled,
  });

  final StaffSignatureController controller;
  final bool enabled;

  @override
  State<StaffChecklistSignaturePad> createState() =>
      _StaffChecklistSignaturePadState();
}

class _StaffChecklistSignaturePadState
    extends State<StaffChecklistSignaturePad> {
  int? _pointer;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const height = 128.0;
      Offset normalize(Offset point) => Offset(
        (point.dx / constraints.maxWidth).clamp(0.01, 0.99),
        (point.dy / height).clamp(0.02, 0.98),
      );
      return Semantics(
        label: 'Área para dibujar la firma manuscrita',
        child: RawGestureDetector(
          gestures: {
            if (widget.enabled)
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    EagerGestureRecognizer.new,
                    (_) {},
                  ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              if (!widget.enabled || _pointer != null) return;
              _pointer = event.pointer;
              widget.controller._begin(normalize(event.localPosition));
            },
            onPointerMove: (event) {
              if (widget.enabled && _pointer == event.pointer) {
                widget.controller._extend(normalize(event.localPosition));
              }
            },
            onPointerUp: _finish,
            onPointerCancel: _finish,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                ElectroTokens.of(context).chipRadius,
              ),
              child: ColoredBox(
                color: AppColors.lightGray,
                child: SizedBox(
                  width: constraints.maxWidth,
                  height: height,
                  child: CustomPaint(
                    painter: _SignaturePainter(widget.controller),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  void _finish(PointerEvent event) {
    if (_pointer == event.pointer) _pointer = null;
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.controller) : super(repaint: controller);

  final StaffSignatureController controller;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(16, size.height * 0.78),
      Offset(size.width - 16, size.height * 0.78),
      Paint()..color = AppColors.borderLight,
    );
    controller._draw(canvas, size);
  }

  @override
  bool shouldRepaint(_SignaturePainter oldDelegate) =>
      oldDelegate.controller != controller;
}
