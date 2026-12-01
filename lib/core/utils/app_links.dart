import 'package:url_launcher/url_launcher.dart';

class AppLinks {
  static final Uri latestApkReleaseUri = Uri.parse(
    'https://github.com/mail96/warungku/releases/latest',
  );

  /// Membuka halaman rilis APK terbaru di browser/aplikasi eksternal.
  static Future<bool> openLatestApkRelease() {
    return launchUrl(
      latestApkReleaseUri,
      mode: LaunchMode.externalApplication,
    );
  }
}
