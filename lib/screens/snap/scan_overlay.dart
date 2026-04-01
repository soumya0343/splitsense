import 'package:flutter/material.dart';

class ScanOverlay extends StatefulWidget {
  final bool isScanning;
  const ScanOverlay({super.key, required this.isScanning});

  @override
  State<ScanOverlay> createState() => _ScanOverlayState();
}

class _ScanOverlayState extends State<ScanOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scanLine;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _scanLine = Tween<double>(begin: 0.05, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isScanning) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: _scanLine,
      builder: (ctx, _) => CustomPaint(
        painter: _ScanPainter(_scanLine.value),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ScanPainter extends CustomPainter {
  final double scanPos;
  _ScanPainter(this.scanPos);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const margin = 40.0;
    const cornerLen = 24.0;
    const strokeWidth = 3.0;

    final borderPaint = Paint()
      ..color = Colors.greenAccent
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Corner brackets
    final corners = [
      Offset(margin, margin),
      Offset(w - margin, margin),
      Offset(margin, h - margin),
      Offset(w - margin, h - margin),
    ];
    final dirs = [
      [const Offset(cornerLen, 0), const Offset(0, cornerLen)],
      [const Offset(-cornerLen, 0), const Offset(0, cornerLen)],
      [const Offset(cornerLen, 0), const Offset(0, -cornerLen)],
      [const Offset(-cornerLen, 0), const Offset(0, -cornerLen)],
    ];
    for (var i = 0; i < corners.length; i++) {
      final c = corners[i];
      canvas.drawLine(c, c + dirs[i][0], borderPaint);
      canvas.drawLine(c, c + dirs[i][1], borderPaint);
    }

    // Scan line
    final y = margin + (h - margin * 2) * scanPos;
    final linePaint = Paint()
      ..color = Colors.greenAccent.withAlpha(200)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(margin, y), Offset(w - margin, y), linePaint);

    // Semi-transparent overlay outside scan area
    final overlayPaint = Paint()..color = Colors.black38;
    canvas.drawRect(Rect.fromLTRB(0, 0, w, margin), overlayPaint);
    canvas.drawRect(Rect.fromLTRB(0, h - margin, w, h), overlayPaint);
    canvas.drawRect(Rect.fromLTRB(0, margin, margin, h - margin), overlayPaint);
    canvas.drawRect(
        Rect.fromLTRB(w - margin, margin, w, h - margin), overlayPaint);
  }

  @override
  bool shouldRepaint(_ScanPainter old) => old.scanPos != scanPos;
}
