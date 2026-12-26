import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Mengubah string data URL (`data:image/png;base64,...`) menjadi bytes PNG.
Uint8List? decodeSignatureDataUrl(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  try {
    if (trimmed.startsWith('data:image/')) {
      final commaIndex = trimmed.indexOf(',');
      if (commaIndex == -1) return null;
      return base64Decode(trimmed.substring(commaIndex + 1));
    }
    return null;
  } catch (_) {
    return null;
  }
}

/// Mengubah bytes PNG menjadi string data URL untuk disimpan ke Supabase.
String encodeSignatureBytes(Uint8List bytes) {
  return 'data:image/png;base64,${base64Encode(bytes)}';
}

/// Widget tanda tangan digital interaktif yang dapat ditandatangani langsung
/// menggunakan sentuhan/mouse/stylus (inline) maupun mode diperbesar.
class SignaturePadField extends StatefulWidget {
  const SignaturePadField({
    super.key,
    required this.roleLabel,
    required this.signerName,
    this.initialSignatureDataUrl,
    required this.onChanged,
    this.height = 132,
    this.nameWidget,
  });

  final String roleLabel;
  final String signerName;
  final String? initialSignatureDataUrl;
  final ValueChanged<String?> onChanged;
  final double height;
  final Widget? nameWidget;

  @override
  State<SignaturePadField> createState() => _SignaturePadFieldState();
}

class _SignaturePadFieldState extends State<SignaturePadField> {
  static const Color _inkColor = Color(0xFF111827);
  static const double _strokeWidth = 2.6;

  final List<List<Offset>> _strokes = [];
  Uint8List? _savedBytes;
  Size _canvasSize = const Size(320, 132);
  bool _isExporting = false;

  bool get _hasSignature => _strokes.isNotEmpty || _savedBytes != null;

  @override
  void initState() {
    super.initState();
    _savedBytes = decodeSignatureDataUrl(widget.initialSignatureDataUrl);
  }

  @override
  void didUpdateWidget(covariant SignaturePadField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSignatureDataUrl != widget.initialSignatureDataUrl) {
      // Sinkronkan ketika form di-reset atau memuat order lain untuk di-edit.
      _strokes.clear();
      _savedBytes = decodeSignatureDataUrl(widget.initialSignatureDataUrl);
    }
  }

  void _onPanStart(DragStartDetails details) {
    // Jika mulai menggambar di atas tanda tangan tersimpan, bersihkan preview lama
    // sehingga goresan baru menggantikannya dengan jelas.
    setState(() {
      if (_savedBytes != null) {
        _savedBytes = null;
      }
      _strokes.add([details.localPosition]);
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_strokes.isEmpty) return;
    final clamped = Offset(
      details.localPosition.dx.clamp(0.0, _canvasSize.width),
      details.localPosition.dy.clamp(0.0, _canvasSize.height),
    );
    setState(() {
      _strokes.last.add(clamped);
    });
  }

  Future<void> _onPanEnd(DragEndDetails details) async {
    if (_strokes.isEmpty) return;
    await _exportAndNotify();
  }

  Future<void> _exportAndNotify() async {
    if (_strokes.isEmpty || _canvasSize.width <= 0 || _canvasSize.height <= 0) {
      return;
    }
    if (_isExporting) return;
    _isExporting = true;
    try {
      final bytes = await _renderStrokesToPng(
        strokes: _strokes,
        sourceSize: _canvasSize,
        outputWidth: 420,
        outputHeight: 168,
        inkColor: _inkColor,
        strokeWidth: _strokeWidth,
      );
      if (bytes != null) {
        widget.onChanged(encodeSignatureBytes(bytes));
      }
    } finally {
      _isExporting = false;
    }
  }

  void _clear() {
    setState(() {
      _strokes.clear();
      _savedBytes = null;
    });
    widget.onChanged(null);
  }

  Future<void> _openExpandedPad() async {
    final result = await showDialog<String?>(
      context: context,
      builder: (_) => _ExpandedSignatureDialog(
        roleLabel: widget.roleLabel,
        signerName: widget.signerName,
        existingBytes: _savedBytes,
        existingStrokes: _strokes,
        sourceSize: _canvasSize,
      ),
    );

    if (result == null) return;
    if (result.isEmpty) {
      _clear();
      return;
    }
    setState(() {
      _strokes.clear();
      _savedBytes = decodeSignatureDataUrl(result);
    });
    widget.onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.roleLabel,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E3A5F),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Perbesar area tanda tangan',
                visualDensity: VisualDensity.compact,
                onPressed: _openExpandedPad,
                icon: const Icon(Icons.open_in_full_rounded, size: 17),
              ),
              IconButton(
                tooltip: 'Hapus tanda tangan',
                visualDensity: VisualDensity.compact,
                onPressed: _hasSignature ? _clear : null,
                icon: Icon(
                  Icons.clear_rounded,
                  size: 18,
                  color: _hasSignature
                      ? const Color(0xFFC62828)
                      : Colors.grey.shade400,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              _canvasSize = Size(constraints.maxWidth, widget.height);
              return Container(
                height: widget.height,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFD1D5DB)),
                ),
                clipBehavior: Clip.antiAlias,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: _onPanStart,
                  onPanUpdate: _onPanUpdate,
                  onPanEnd: _onPanEnd,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_savedBytes != null)
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: Image.memory(
                            _savedBytes!,
                            fit: BoxFit.contain,
                          ),
                        ),
                      CustomPaint(
                        painter: _SignaturePainter(
                          strokes: _strokes,
                          color: _inkColor,
                          strokeWidth: _strokeWidth,
                        ),
                      ),
                      if (!_hasSignature)
                        const IgnorePointer(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.draw_outlined,
                                  size: 22,
                                  color: Color(0xFF9CA3AF),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Tanda tangan di sini',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF9CA3AF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Garis tanda tangan tipis di bawah
                      const Positioned(
                        left: 16,
                        right: 16,
                        bottom: 14,
                        child: IgnorePointer(
                          child: Divider(
                            height: 1,
                            thickness: 1,
                            color: Color(0xFFE5E7EB),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          widget.nameWidget ??
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Text(
                  widget.signerName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _ExpandedSignatureDialog extends StatefulWidget {
  const _ExpandedSignatureDialog({
    required this.roleLabel,
    required this.signerName,
    this.existingBytes,
    required this.existingStrokes,
    required this.sourceSize,
  });

  final String roleLabel;
  final String signerName;
  final Uint8List? existingBytes;
  final List<List<Offset>> existingStrokes;
  final Size sourceSize;

  @override
  State<_ExpandedSignatureDialog> createState() =>
      _ExpandedSignatureDialogState();
}

class _ExpandedSignatureDialogState extends State<_ExpandedSignatureDialog> {
  static const Color _inkColor = Color(0xFF111827);
  static const double _strokeWidth = 3.2;

  final List<List<Offset>> _strokes = [];
  Uint8List? _existingBytes;
  Size _canvasSize = const Size(520, 240);
  bool _cleared = false;

  @override
  void initState() {
    super.initState();
    _existingBytes = widget.existingBytes;
  }

  void _onPanStart(DragStartDetails details) {
    setState(() {
      _existingBytes = null;
      _cleared = false;
      _strokes.add([details.localPosition]);
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_strokes.isEmpty) return;
    final clamped = Offset(
      details.localPosition.dx.clamp(0.0, _canvasSize.width),
      details.localPosition.dy.clamp(0.0, _canvasSize.height),
    );
    setState(() {
      _strokes.last.add(clamped);
    });
  }

  Future<void> _save() async {
    if (_strokes.isNotEmpty) {
      final bytes = await _renderStrokesToPng(
        strokes: _strokes,
        sourceSize: _canvasSize,
        outputWidth: 500,
        outputHeight: 200,
        inkColor: _inkColor,
        strokeWidth: _strokeWidth,
      );
      if (!mounted) return;
      Navigator.of(context).pop(bytes != null ? encodeSignatureBytes(bytes) : '');
      return;
    }

    if (_cleared) {
      Navigator.of(context).pop('');
      return;
    }

    if (_existingBytes != null) {
      Navigator.of(context).pop(encodeSignatureBytes(_existingBytes!));
      return;
    }

    Navigator.of(context).pop(null);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: const Color(0xFF1E3A5F),
              child: Row(
                children: [
                  const Icon(Icons.draw_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tanda Tangan ${widget.roleLabel} (${widget.signerName})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _canvasSize = Size(constraints.maxWidth, 240);
                  return Container(
                    height: 240,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: _onPanStart,
                      onPanUpdate: _onPanUpdate,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_existingBytes != null)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Image.memory(
                                _existingBytes!,
                                fit: BoxFit.contain,
                              ),
                            ),
                          CustomPaint(
                            painter: _SignaturePainter(
                              strokes: _strokes,
                              color: _inkColor,
                              strokeWidth: _strokeWidth,
                            ),
                          ),
                          if (_strokes.isEmpty && _existingBytes == null)
                            const IgnorePointer(
                              child: Center(
                                child: Text(
                                  'Goreskan tanda tangan di sini',
                                  style: TextStyle(color: Color(0xFF9CA3AF)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _strokes.clear();
                        _existingBytes = null;
                        _cleared = true;
                      });
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Hapus'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1E3A5F),
                    ),
                    onPressed: _save,
                    child: const Text('Simpan TTD'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter({
    required this.strokes,
    required this.color,
    required this.strokeWidth,
  });

  final List<List<Offset>> strokes;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(
          stroke.first,
          strokeWidth / 2,
          Paint()..color = color,
        );
        continue;
      }

      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        final prev = stroke[i - 1];
        final curr = stroke[i];
        final mid = Offset((prev.dx + curr.dx) / 2, (prev.dy + curr.dy) / 2);
        path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
      }
      path.lineTo(stroke.last.dx, stroke.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}

Future<Uint8List?> _renderStrokesToPng({
  required List<List<Offset>> strokes,
  required Size sourceSize,
  required int outputWidth,
  required int outputHeight,
  required Color inkColor,
  required double strokeWidth,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  final sx = outputWidth / sourceSize.width;
  final sy = outputHeight / sourceSize.height;
  final scale = sx < sy ? sx : sy;
  final offsetX = (outputWidth - sourceSize.width * scale) / 2;
  final offsetY = (outputHeight - sourceSize.height * scale) / 2;

  canvas.translate(offsetX, offsetY);
  canvas.scale(scale, scale);

  final paint = Paint()
    ..color = inkColor
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  for (final stroke in strokes) {
    if (stroke.isEmpty) continue;
    if (stroke.length == 1) {
      canvas.drawCircle(
        stroke.first,
        strokeWidth / 2,
        Paint()..color = inkColor,
      );
      continue;
    }

    final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
    for (var i = 1; i < stroke.length; i++) {
      final prev = stroke[i - 1];
      final curr = stroke[i];
      final mid = Offset((prev.dx + curr.dx) / 2, (prev.dy + curr.dy) / 2);
      path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    path.lineTo(stroke.last.dx, stroke.last.dy);
    canvas.drawPath(path, paint);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(outputWidth, outputHeight);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return byteData?.buffer.asUint8List();
}
