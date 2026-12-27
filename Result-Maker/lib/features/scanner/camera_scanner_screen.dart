import 'dart:async';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_state_provider.dart';
import 'document_editor_screen.dart';

class CameraScannerScreen extends StatefulWidget {
  const CameraScannerScreen({
    super.key,
    this.initialStudentId,
    this.initialSubjectId,
    this.initialTerm,
    this.initialExamType,
  });

  final int? initialStudentId;
  final int? initialSubjectId;
  final ExamTerm? initialTerm;
  final ExamType? initialExamType;

  @override
  State<CameraScannerScreen> createState() => _CameraScannerScreenState();
}

class _CameraScannerScreenState extends State<CameraScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  FlashMode _flashMode = FlashMode.off;

  bool _initializing = true;
  bool _capturing = false;
  bool _pickingGallery = false;
  String? _cameraError;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (controller != null && controller.value.isInitialized) {
        _controller = null;
        controller.dispose();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && !_capturing && !_pickingGallery) {
        _initCamera();
      }
    }
  }

  Future<void> _initCamera() async {
    if (!mounted) return;
    setState(() {
      _initializing = true;
      _cameraError = null;
    });

    try {
      final cameras = await availableCameras();
      _cameras = cameras;
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _initializing = false;
          _cameraError = 'no_camera';
        });
        return;
      }

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final previous = _controller;
      _controller = null;
      await previous?.dispose();

      final controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {
        _flashMode = FlashMode.off;
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
        _cameraError = null;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final isDenied = e.code.toLowerCase().contains('denied') ||
          e.code.toLowerCase().contains('permission');
      setState(() {
        _initializing = false;
        _cameraError = isDenied ? 'permission_denied' : (e.description ?? e.code);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _cameraError = e.toString();
      });
    }
  }

  Future<void> _cycleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final nextMode = switch (_flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.torch,
      _ => FlashMode.off,
    };

    try {
      await controller.setFlashMode(nextMode);
      if (mounted) setState(() => _flashMode = nextMode);
    } catch (_) {
      if (!mounted) return;
      final isBn = context.read<AppStateProvider>().isBn;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? 'এই ডিভাইসে ফ্ল্যাশ সমর্থিত নয়'
                : 'Flash mode is not supported on this device',
          ),
        ),
      );
    }
  }

  Future<void> _captureImage() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _capturing ||
        _pickingGallery) {
      return;
    }

    setState(() => _capturing = true);
    try {
      if (_flashMode == FlashMode.torch) {
        // Keep torch on during capture; reset after leaving preview
      }
      final xFile = await controller.takePicture();
      if (!mounted) return;
      await _openEditor(xFile.path);
    } on CameraException catch (e) {
      if (!mounted) return;
      final isBn = context.read<AppStateProvider>().isBn;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? 'ছবি তোলা যায়নি: ${e.description ?? e.code}'
                : 'Failed to capture image: ${e.description ?? e.code}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_capturing || _pickingGallery) return;
    setState(() => _pickingGallery = true);
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 95,
      );
      if (picked == null || !mounted) return;
      await _openEditor(picked.path);
    } catch (e) {
      if (!mounted) return;
      final isBn = context.read<AppStateProvider>().isBn;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn ? 'গ্যালারি থেকে ছবি নেওয়া যায়নি' : 'Could not pick image from gallery',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingGallery = false);
    }
  }

  Future<void> _openEditor(String path) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => DocumentEditorScreen(
          imagePath: path,
          initialStudentId: widget.initialStudentId,
          initialSubjectId: widget.initialSubjectId,
          initialTerm: widget.initialTerm,
          initialExamType: widget.initialExamType,
        ),
      ),
    );
    if (saved == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  IconData get _flashIcon => switch (_flashMode) {
        FlashMode.auto => Icons.flash_auto_rounded,
        FlashMode.torch => Icons.flashlight_on_rounded,
        _ => Icons.flash_off_rounded,
      };

  String _flashLabel(bool isBn) => switch (_flashMode) {
        FlashMode.auto => isBn ? 'অটো' : 'Auto',
        FlashMode.torch => isBn ? 'টর্চ' : 'Torch',
        _ => isBn ? 'বন্ধ' : 'Off',
      };

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: isBn ? 'বন্ধ করুন' : 'Close',
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isBn ? 'কাগজ স্ক্যান করুন' : 'Document Scanner',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          isBn
                              ? 'A4 ফ্রেমের ভেতরে কাগজটি রাখুন'
                              : 'Align paper inside the A4 frame',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (ready)
                    TextButton.icon(
                      onPressed: _cycleFlash,
                      style: TextButton.styleFrom(
                        foregroundColor: _flashMode == FlashMode.off
                            ? Colors.white
                            : AppTheme.accentLight,
                        backgroundColor: Colors.white.withValues(alpha: 0.12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: Icon(_flashIcon, size: 18),
                      label: Text(
                        _flashLabel(isBn),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ),

            // Camera preview / fallback
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (ready)
                      _buildPreview(controller)
                    else if (_initializing)
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(color: AppTheme.primaryLight),
                            const SizedBox(height: 14),
                            Text(
                              isBn ? 'ক্যামেরা চালু হচ্ছে...' : 'Starting camera...',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      )
                    else
                      _buildFallback(isBn),
                    if (ready)
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _A4GuidePainter(
                            accentColor: const Color(0xFF5EEAD4),
                          ),
                        ),
                      ),
                    if (ready)
                      Positioned(
                        bottom: 14,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              isBn
                                  ? 'পর্যাপ্ত আলোতে স্থির হয়ে ছবি তুলুন'
                                  : 'Hold steady in good lighting',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Bottom shutter controls
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Gallery picker fallback
                  SizedBox(
                    width: 84,
                    child: InkWell(
                      onTap: _pickingGallery ? null : _pickFromGallery,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                              child: _pickingGallery
                                  ? const Padding(
                                      padding: EdgeInsets.all(14),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.photo_library_outlined,
                                      color: Colors.white,
                                    ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isBn ? 'গ্যালারি' : 'Gallery',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Capture shutter button
                  GestureDetector(
                    onTap: ready && !_capturing ? _captureImage : null,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: ready ? 1.0 : 0.35,
                      child: Container(
                        width: 78,
                        height: 78,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _capturing
                                ? AppTheme.primary
                                : Colors.white,
                          ),
                          child: _capturing
                              ? const Center(
                                  child: SizedBox(
                                    width: 26,
                                    height: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.8,
                                      color: Colors.white,
                                    ),
                                  ),
                                )
                              : const Icon(
                                  Icons.document_scanner_rounded,
                                  color: AppTheme.primaryDark,
                                  size: 30,
                                ),
                        ),
                      ),
                    ),
                  ),

                  // Retry / Camera count badge
                  SizedBox(
                    width: 84,
                    child: InkWell(
                      onTap: !ready && !_initializing ? _initCamera : null,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Icon(
                                ready
                                    ? Icons.verified_user_outlined
                                    : Icons.refresh_rounded,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              ready
                                  ? (isBn ? 'অফলাইন' : 'Offline')
                                  : (isBn ? 'পুনরায়' : 'Retry'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(CameraController controller) {
    final previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return CameraPreview(controller);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final deviceRatio = constraints.maxWidth / constraints.maxHeight;
        // Android reports previewSize in landscape orientation
        final cameraRatio = previewSize.height / previewSize.width;
        final scale = deviceRatio > cameraRatio
            ? deviceRatio / cameraRatio
            : cameraRatio / deviceRatio;
        return ClipRect(
          child: Transform.scale(
            scale: scale,
            child: Center(
              child: AspectRatio(
                aspectRatio: cameraRatio,
                child: CameraPreview(controller),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFallback(bool isBn) {
    final isDenied = _cameraError == 'permission_denied';
    final isNoCamera = _cameraError == 'no_camera';

    final title = isDenied
        ? (isBn ? 'ক্যামেরা অনুমতি প্রয়োজন' : 'Camera Permission Needed')
        : isNoCamera
            ? (isBn ? 'ক্যামেরা পাওয়া যায়নি' : 'No Camera Detected')
            : (isBn ? 'ক্যামেরা চালু করা যায়নি' : 'Unable to Start Camera');

    final subtitle = isDenied
        ? (isBn
            ? 'অনুগ্রহ করে সেটিংস থেকে ক্যামেরা অনুমতি দিন অথবা গ্যালারি থেকে ছবি নির্বাচন করুন।'
            : 'Please allow camera permission in settings, or pick a document image from your gallery.')
        : isNoCamera
            ? (isBn
                ? 'এই ডিভাইসে কোনো ক্যামেরা পাওয়া যায়নি। গ্যালারি থেকে ছবি নিয়ে স্ক্যান সম্পাদনা করুন।'
                : 'No camera was found on this device. Pick an image from gallery to edit and save.')
            : (_cameraError ?? (isBn ? 'অজানা ত্রুটি' : 'Unknown error'));

    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.all(28),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.no_photography_outlined,
                  color: Color(0xFF5EEAD4),
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _pickFromGallery,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(
                  isBn ? 'গ্যালারি থেকে ছবি নিন' : 'Pick from Gallery',
                ),
              ),
              const SizedBox(height: 10),
              if (_cameras.isNotEmpty || isDenied)
                TextButton.icon(
                  onPressed: _initCamera,
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(isBn ? 'ক্যামেরা পুনরায় চেষ্টা করুন' : 'Retry Camera'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _A4GuidePainter extends CustomPainter {
  _A4GuidePainter({required this.accentColor});

  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    // A4 ratio = 1 : 1.414
    const a4Ratio = 1 / 1.4142;
    final maxWidth = size.width * 0.84;
    final maxHeight = size.height * 0.82;

    double rectWidth = maxWidth;
    double rectHeight = rectWidth / a4Ratio;
    if (rectHeight > maxHeight) {
      rectHeight = maxHeight;
      rectWidth = rectHeight * a4Ratio;
    }

    final frame = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: rectWidth,
      height: rectHeight,
    );

    // Subtle darkened surround
    final overlayPath = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(frame, const Radius.circular(10)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.34),
    );

    // Subtle inner border
    canvas.drawRRect(
      RRect.fromRectAndRadius(frame, const Radius.circular(10)),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Crisp corner brackets
    final cornerLen = rectWidth * 0.11;
    final cornerPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    final l = frame.left;
    final r = frame.right;
    final t = frame.top;
    final b = frame.bottom;

    // Top-left
    canvas.drawLine(Offset(l, t + cornerLen), Offset(l, t), cornerPaint);
    canvas.drawLine(Offset(l, t), Offset(l + cornerLen, t), cornerPaint);
    // Top-right
    canvas.drawLine(Offset(r - cornerLen, t), Offset(r, t), cornerPaint);
    canvas.drawLine(Offset(r, t), Offset(r, t + cornerLen), cornerPaint);
    // Bottom-left
    canvas.drawLine(Offset(l, b - cornerLen), Offset(l, b), cornerPaint);
    canvas.drawLine(Offset(l, b), Offset(l + cornerLen, b), cornerPaint);
    // Bottom-right
    canvas.drawLine(Offset(r - cornerLen, b), Offset(r, b), cornerPaint);
    canvas.drawLine(Offset(r, b), Offset(r, b - cornerLen), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant _A4GuidePainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}
