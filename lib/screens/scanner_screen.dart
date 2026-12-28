import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/exam.dart';
import '../models/sheet_layout.dart';
import '../services/omr_processor.dart';
import 'scan_review_screen.dart';

class _OmrIsolatePayload {
  final Uint8List imageBytes;
  final Exam exam;
  final bool choicesRightToLeft;
  const _OmrIsolatePayload(
    this.imageBytes,
    this.exam,
    this.choicesRightToLeft,
  );
}

OmrScanOutput _runOmrInIsolate(_OmrIsolatePayload payload) {
  return OmrProcessor.processSheet(
    imageBytes: payload.imageBytes,
    exam: payload.exam,
    choicesRightToLeftOverride: payload.choicesRightToLeft,
  );
}

class ScannerScreen extends StatefulWidget {
  final Exam exam;
  const ScannerScreen({super.key, required this.exam});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _cameraReady = false;
  String? _cameraError;
  bool _flashOn = false;
  bool _processing = false;
  late bool _choicesRightToLeft;
  Offset? _focusPoint;

  @override
  void initState() {
    super.initState();
    _choicesRightToLeft = widget.exam.choicesRightToLeft;
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      controller.dispose();
      _controller = null;
      _cameraReady = false;
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _cameraError = 'لم يتم العثور على كاميرا في هذا الجهاز.');
        return;
      }
      final backCam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        backCam,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      await controller.setFocusMode(FocusMode.auto);

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _cameraReady = true;
        _cameraError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraError = 'تعذر تشغيل الكاميرا. تأكد من منح صلاحية الكاميرا.\n($e)';
      });
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || !_cameraReady) return;
    try {
      final next = !_flashOn;
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      setState(() => _flashOn = next);
    } catch (_) {}
  }

  Future<void> _captureAndGrade() async {
    final controller = _controller;
    if (controller == null || !_cameraReady || _processing) return;

    setState(() => _processing = true);
    try {
      final xFile = await controller.takePicture();
      final bytes = await xFile.readAsBytes();
      await _processImageBytes(bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل التقاط الصورة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_processing) return;
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: ImageSource.gallery);
    if (xFile == null) return;

    setState(() => _processing = true);
    try {
      final bytes = await xFile.readAsBytes();
      await _processImageBytes(bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر معالجة الصورة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _onTapFocus(TapDownDetails details, BoxConstraints constraints) async {
    final controller = _controller;
    if (controller == null || !_cameraReady) return;
    final dx = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final dy = (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
    setState(() => _focusPoint = details.localPosition);
    try {
      await controller.setFocusPoint(Offset(dx, dy));
      await controller.setExposurePoint(Offset(dx, dy));
    } catch (_) {}
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _focusPoint = null);
    });
  }

  Future<void> _processImageBytes(Uint8List bytes) async {
    final output = await compute(
      _runOmrInIsolate,
      _OmrIsolatePayload(bytes, widget.exam, _choicesRightToLeft),
    );
    if (!mounted) return;

    final scanNext = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ScanReviewScreen(
          exam: widget.exam,
          scanOutput: output,
        ),
      ),
    );

    if (scanNext != true && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.exam.title),
        actions: [
          IconButton(
            tooltip: 'الفلاش',
            onPressed: _toggleFlash,
            icon: Icon(_flashOn ? Icons.flash_on : Icons.flash_off),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Live Camera Feed (with Tap-to-Focus) or Error Placeholder
          if (_cameraReady && _controller != null)
            LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _onTapFocus(d, constraints),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(child: CameraPreview(_controller!)),
                    if (_focusPoint != null)
                      Positioned(
                        left: _focusPoint!.dx - 28,
                        top: _focusPoint!.dy - 28,
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: const Color(0xFF4ADE80),
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            )
          else if (_cameraError != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off, color: Colors.white70, size: 52),
                    const SizedBox(height: 12),
                    Text(
                      _cameraError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _pickFromGallery,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('اختيار صورة من المعرض'),
                    ),
                  ],
                ),
              ),
            )
          else
            const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),

          // Alignment Guide Overlay matching the 4 fiducial markers
          IgnorePointer(
            child: CustomPaint(
              painter: _SheetGuidePainter(),
            ),
          ),

          // Top instruction pill & RTL/LTR choice order quick toggle
          Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Text(
                    'ضع ورقة الإجابة داخل الإطار واضغط على الشاشة للتركيز ثم التقط الصورة',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () =>
                      setState(() => _choicesRightToLeft = !_choicesRightToLeft),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _choicesRightToLeft
                          ? const Color(0xFF1D4ED8).withValues(alpha: 0.88)
                          : Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.swap_horiz,
                            color: Colors.white, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          _choicesRightToLeft
                              ? 'ترتيب الخيارات: D  C  B  A (يمين لليسار)'
                              : 'ترتيب الخيارات: A  B  C  D (يسار لليمين)',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Bottom capture controls
          Positioned(
            left: 0,
            right: 0,
            bottom: 28,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Gallery button
                IconButton.filledTonal(
                  onPressed: _processing ? null : _pickFromGallery,
                  iconSize: 26,
                  padding: const EdgeInsets.all(14),
                  tooltip: 'اختيار صورة من المعرض',
                  icon: const Icon(Icons.photo_library_outlined),
                ),

                // Main Shutter Button
                GestureDetector(
                  onTap: _processing ? null : _captureAndGrade,
                  child: Container(
                    width: 76,
                    height: 76,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _processing
                            ? Colors.grey
                            : Theme.of(context).colorScheme.primary,
                      ),
                      child: const Icon(
                        Icons.document_scanner_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                ),

                // Spacer / Tips button
                IconButton.filledTonal(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('نصائح للحصول على أدق تصحيح'),
                        content: const Text(
                          '1. ضع الورقة على سطح مستوٍ بلون داكن أو متباين.\n'
                          '2. تأكد من وضوح المربعات السوداء الأربعة في الزوايا.\n'
                          '3. تجنب الظلال القوية واستخدم الفلاش عند الإضاءة الضعيفة.\n'
                          '4. أمسك الهاتف بشكل موازٍ للورقة قدر الإمكان.',
                        ),
                        actions: [
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('فهمت'),
                          ),
                        ],
                      ),
                    );
                  },
                  iconSize: 26,
                  padding: const EdgeInsets.all(14),
                  tooltip: 'نصائح التصوير',
                  icon: const Icon(Icons.help_outline),
                ),
              ],
            ),
          ),

          // Processing Overlay
          if (_processing)
            Container(
              color: Colors.black.withValues(alpha: 0.72),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text(
                      'جارٍ تحليل الورقة وتصحيح الإجابات...',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SheetGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final availableW = size.width * 0.86;
    final availableH = size.height * 0.68;

    double rectW = availableW;
    double rectH = rectW / SheetLayout.frameAspectRatio;
    if (rectH > availableH) {
      rectH = availableH;
      rectW = rectH * SheetLayout.frameAspectRatio;
    }

    final left = (size.width - rectW) / 2;
    final top = (size.height - rectH) / 2 - 20;
    final rect = Rect.fromLTWH(left, top, rectW, rectH);

    // Dim area outside guide frame
    final overlayPaint = Paint()..color = Colors.black.withValues(alpha: 0.42);
    final outerPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final innerPath = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(12)));
    final cutout = Path.combine(PathOperation.difference, outerPath, innerPath);
    canvas.drawPath(cutout, overlayPaint);

    // Thin white border
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)),
      borderPaint,
    );

    // Four bright green corner brackets where the fiducial markers should align
    final bracketPaint = Paint()
      ..color = const Color(0xFF4ADE80)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    const len = 28.0;
    // Top-Left
    canvas.drawLine(rect.topLeft, rect.topLeft + const Offset(len, 0), bracketPaint);
    canvas.drawLine(rect.topLeft, rect.topLeft + const Offset(0, len), bracketPaint);
    // Top-Right
    canvas.drawLine(rect.topRight, rect.topRight + const Offset(-len, 0), bracketPaint);
    canvas.drawLine(rect.topRight, rect.topRight + const Offset(0, len), bracketPaint);
    // Bottom-Left
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + const Offset(len, 0), bracketPaint);
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + const Offset(0, -len), bracketPaint);
    // Bottom-Right
    canvas.drawLine(rect.bottomRight, rect.bottomRight + const Offset(-len, 0), bracketPaint);
    canvas.drawLine(rect.bottomRight, rect.bottomRight + const Offset(0, -len), bracketPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
