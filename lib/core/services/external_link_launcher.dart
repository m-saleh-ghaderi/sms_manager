import 'package:flutter/services.dart';

/// Opens external HTTP/HTTPS discount links in the device's default browser
/// via Android's native `Intent.ACTION_VIEW`.
abstract final class ExternalLinkLauncher {
  static const MethodChannel _channel =
      MethodChannel('com.example.sms_manager/sms');

  static Future<bool> openUrl(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final normalized =
        trimmed.startsWith('http://') || trimmed.startsWith('https://')
            ? trimmed
            : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return false;
    }
    try {
      final launched = await _channel.invokeMethod<bool>(
        'openUrl',
        {'url': normalized},
      );
      return launched ?? false;
    } on PlatformException {
      return false;
    }
  }
}
