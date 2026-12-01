import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/theme/app_theme.dart';

class BarcodeScannerScreen extends StatefulWidget {
  final String title;
  final String? subtitle;

  const BarcodeScannerScreen({
    super.key,
    this.title = 'PINDAI BARCODE',
    this.subtitle,
  });

  /// Helper statis untuk membuka scanner dan mendapatkan nilai barcode
  static Future<String?> scan(
    BuildContext context, {
    String title = 'PINDAI BARCODE',
    String? subtitle,
  }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => BarcodeScannerScreen(
          title: title,
          subtitle: subtitle,
        ),
      ),
    );
  }

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen>
    with WidgetsBindingObserver {
  MobileScannerController? _controller;
  bool _isProcessing = false;
  bool _isTorchOn = false;

  bool _isCheckingPermission = true;
  bool _hasPermission = false;
  bool _isPermanentlyDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAndRequestPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Jika pengguna kembali dari menu Pengaturan HP, periksa izin lagi otomatis
    if (state == AppLifecycleState.resumed && !_hasPermission) {
      _checkAndRequestPermission();
    }
  }

  Future<void> _checkAndRequestPermission() async {
    // Di Web, izin kamera ditangani langsung oleh browser melalui MobileScanner.
    if (kIsWeb) {
      _initController();
      if (!mounted) return;
      setState(() {
        _hasPermission = true;
        _isCheckingPermission = false;
        _isPermanentlyDenied = false;
      });
      return;
    }

    setState(() {
      _isCheckingPermission = true;
    });

    final status = await Permission.camera.request();

    if (!mounted) return;

    if (status.isGranted) {
      _initController();
      setState(() {
        _hasPermission = true;
        _isCheckingPermission = false;
        _isPermanentlyDenied = false;
      });
    } else if (status.isPermanentlyDenied) {
      setState(() {
        _hasPermission = false;
        _isCheckingPermission = false;
        _isPermanentlyDenied = true;
      });
    } else {
      setState(() {
        _hasPermission = false;
        _isCheckingPermission = false;
        _isPermanentlyDenied = false;
      });
    }
  }

  void _initController() {
    _controller ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isProcessing) return;

    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.trim().isNotEmpty) {
        setState(() => _isProcessing = true);
        Navigator.of(context).pop(raw.trim());
        break;
      }
    }
  }

  Future<void> _toggleTorch() async {
    if (_controller == null) return;
    try {
      await _controller!.toggleTorch();
      setState(() => _isTorchOn = !_isTorchOn);
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    if (_controller == null) return;
    try {
      await _controller!.switchCamera();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.surface,
        title: Text(
          widget.title,
          style: const TextStyle(
            color: AppColors.surface,
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        actions: [
          if (_hasPermission) ...[
            IconButton(
              tooltip: 'Senter Kamera',
              icon: Icon(
                _isTorchOn ? Icons.flash_on_sharp : Icons.flash_off_sharp,
                color: _isTorchOn ? Colors.amber : AppColors.surface,
              ),
              onPressed: _toggleTorch,
            ),
            IconButton(
              tooltip: 'Ganti Kamera',
              icon: const Icon(
                Icons.flip_camera_ios_sharp,
                color: AppColors.surface,
              ),
              onPressed: _switchCamera,
            ),
          ],
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isCheckingPermission) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.surface),
            SizedBox(height: 16),
            Text(
              'Memeriksa izin kamera...',
              style: TextStyle(color: AppColors.surface, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (!_hasPermission) {
      return _buildPermissionDeniedView();
    }

    final scanWindowSize = MediaQuery.of(context).size.width * 0.75;

    return Stack(
      alignment: Alignment.center,
      children: [
        // 1. Mobile Scanner Viewfinder dengan error builder
        MobileScanner(
          controller: _controller!,
          onDetect: _onDetect,
          errorBuilder: (context, error, child) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_sharp,
                      color: AppColors.signalRed,
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      kIsWeb
                          ? 'Kamera tidak tersedia atau izin ditolak.\nAnda tetap dapat menggunakan pencarian manual di tab KASIR & STOK.'
                          : 'Gagal membuka kamera: ${error.errorCode.name}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.surface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.surface,
                            side: const BorderSide(color: AppColors.surface),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('KEMBALI'),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.surface,
                            side: const BorderSide(color: AppColors.surface),
                          ),
                          onPressed: () {
                            _controller?.dispose();
                            _controller = null;
                            _checkAndRequestPermission();
                          },
                          child: const Text('COBA LAGI'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),

        // 2. Overlay Bingkai Pindai
        ColorFiltered(
          colorFilter: ColorFilter.mode(
            Colors.black.withOpacity(0.55),
            BlendMode.srcOut,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                decoration: const BoxDecoration(
                  color: Colors.black,
                  backgroundBlendMode: BlendMode.dstOut,
                ),
              ),
              Center(
                child: Container(
                  width: scanWindowSize,
                  height: scanWindowSize * 0.7,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.zero,
                  ),
                ),
              ),
            ],
          ),
        ),

        // 3. Garis & Sudut Bidik (Target Box Visual)
        Center(
          child: Container(
            width: scanWindowSize,
            height: scanWindowSize * 0.7,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.signalRed, width: 2),
            ),
            child: Stack(
              children: [
                Center(
                  child: Container(
                    height: 2,
                    color: AppColors.signalRed.withOpacity(0.8),
                  ),
                ),
              ],
            ),
          ),
        ),

        // 4. Petunjuk teks di bawah
        Positioned(
          bottom: 48,
          left: 24,
          right: 24,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.ink, width: 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.subtitle ??
                      'Arahkan kamera ke garis barcode pada kemasan sembako.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Pastikan barcode berada tepat di dalam kotak merah.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionDeniedView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Container(
          padding: const EdgeInsets.all(24),
          color: AppColors.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_sharp,
                size: 54,
                color: AppColors.signalRed,
              ),
              const SizedBox(height: 16),
              const Text(
                'IZIN KAMERA DIBUTUHKAN',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Aplikasi membutuhkan izin akses kamera untuk memindai barcode kemasan barang dagangan.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.inkSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              if (_isPermanentlyDenied) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink,
                  ),
                  icon: const Icon(Icons.settings_sharp),
                  label: const Text('BUKA PENGATURAN HP'),
                  onPressed: () => openAppSettings(),
                ),
              ] else ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink,
                  ),
                  icon: const Icon(Icons.lock_open_sharp),
                  label: const Text('BERIKAN IZIN KAMERA'),
                  onPressed: _checkAndRequestPermission,
                ),
              ],
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('KEMBALI'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
