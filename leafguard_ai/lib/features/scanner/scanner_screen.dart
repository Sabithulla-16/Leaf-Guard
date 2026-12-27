import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/providers/app_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key});

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _initializing = true;
  bool _permissionDenied = false;
  bool _permanentlyDenied = false;
  String? _errorMsg;
  FlashMode _flashMode = FlashMode.off;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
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
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      ctrl.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _initializing = true;
      _permissionDenied = false;
      _permanentlyDenied = false;
      _errorMsg = null;
    });

    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (mounted) {
          setState(() {
            _initializing = false;
            _permissionDenied = true;
            _permanentlyDenied = status.isPermanentlyDenied;
          });
        }
        return;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _initializing = false;
            _errorMsg = 'No camera detected on this device.';
          });
        }
        return;
      }

      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final ctrl = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await ctrl.initialize();
      await ctrl.setFlashMode(_flashMode);

      if (mounted) {
        setState(() {
          _controller = ctrl;
          _initializing = false;
        });
      } else {
        ctrl.dispose();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _initializing = false;
          _errorMsg = 'Camera initialization failed: $e';
        });
      }
    }
  }

  Future<void> _toggleFlash() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final next =
        _flashMode == FlashMode.off ? FlashMode.torch : FlashMode.off;
    try {
      await ctrl.setFlashMode(next);
      setState(() => _flashMode = next);
    } catch (_) {}
  }

  Future<void> _capture() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      final haptics = ref.read(preferencesProvider).value?.hapticsEnabled ?? true;
      if (haptics) HapticFeedback.mediumImpact();

      final file = await ctrl.takePicture();
      if (!mounted) return;
      context.push(
        '/preview',
        extra: PreviewArgs(imagePath: file.path, source: 'camera'),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Capture failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _pickGallery() async {
    try {
      final picker = ImagePicker();
      final xfile = await picker.pickImage(source: ImageSource.gallery);
      if (xfile == null || !mounted) return;
      context.push(
        '/preview',
        extra: PreviewArgs(imagePath: xfile.path, source: 'gallery'),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  void _showHelpDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leaf Photo Guidelines'),
        content: const Text(
          '• Use natural, even lighting.\n'
          '• Place a single tomato leaf on a plain background.\n'
          '• Hold steady so leaf spots and veins are sharp.\n'
          '• Avoid harsh glare or heavy shadows.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Leaf Scanner'),
        actions: [
          IconButton(
            tooltip: 'Scanning guidelines',
            icon: const Icon(Icons.help_outline),
            onPressed: _showHelpDialog,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            // Camera Viewfinder
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: double.infinity,
                  color: AppColors.deepForest,
                  child: _buildViewfinder(),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Controls Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton.outlined(
                  tooltip: 'Choose from gallery',
                  onPressed: _pickGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  iconSize: 26,
                  padding: const EdgeInsets.all(14),
                ),
                GestureDetector(
                  onTap: _capture,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColors.botanicalGreen,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.softLime,
                        width: 4,
                      ),
                    ),
                    child: _capturing
                        ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: CircularProgressIndicator(
                              color: AppColors.pureWhite,
                              strokeWidth: 3,
                            ),
                          )
                        : const Icon(
                            Icons.camera_alt,
                            color: AppColors.pureWhite,
                            size: 30,
                          ),
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Toggle flash',
                  onPressed: _toggleFlash,
                  icon: Icon(
                    _flashMode == FlashMode.torch
                        ? Icons.flash_on
                        : Icons.flash_off_outlined,
                  ),
                  iconSize: 26,
                  padding: const EdgeInsets.all(14),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Image Guidelines compact card
            const LeafCard(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _GuideChip(icon: Icons.wb_sunny_outlined, label: 'Natural light'),
                  _GuideChip(icon: Icons.crop_free, label: 'Leaf centered'),
                  _GuideChip(icon: Icons.center_focus_strong_outlined, label: 'In focus'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewfinder() {
    if (_initializing) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.softLime),
      );
    }
    if (_permissionDenied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                color: AppColors.softLime,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                _permanentlyDenied
                    ? 'Camera permission is permanently denied.'
                    : 'Camera permission is needed to scan leaves.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.pureWhite, fontSize: 15),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (_permanentlyDenied) {
                    openAppSettings();
                  } else {
                    _initCamera();
                  }
                },
                child: Text(
                  _permanentlyDenied ? 'Open Settings' : 'Grant Permission',
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _pickGallery,
                child: const Text(
                  'Use Gallery Instead',
                  style: TextStyle(color: AppColors.softLime),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_errorMsg != null || _controller == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.videocam_off_outlined,
                color: AppColors.softLime,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMsg ?? 'Camera unavailable.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.pureWhite),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _pickGallery,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Upload from Gallery'),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(_controller!),
        // Corner framing guide
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              border: Border.all(
                color: AppColors.softLime.withValues(alpha: 0.8),
                width: 2,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        Positioned(
          top: 14,
          left: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.deepForest.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, color: AppColors.freshEmerald, size: 8),
                SizedBox(width: 6),
                Text(
                  'LIVE CAMERA',
                  style: TextStyle(
                    color: AppColors.pureWhite,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          bottom: 14,
          left: 16,
          right: 16,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.deepForest.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'Position the leaf inside the frame',
                style: TextStyle(color: AppColors.pureWhite, fontSize: 12),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GuideChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _GuideChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.botanicalGreen),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
