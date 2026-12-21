import 'package:flutter/services.dart';

/// Opens external HTTP/HTTPS discount links in the device's default browser
/// via Android's native `Intent.ACTION_VIEW`.
abstract final class ExternalLinkLauncher {
  static const MethodChannel _channel =
      MethodChannel('com.example.sms_manager/sms');

  static Future<bool> openUrl(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final lower = trimmed.toLowerCase();
    final hasHttpScheme =
        lower.startsWith('http://') || lower.startsWith('https://');
    // Reject non-HTTP explicit schemes such as javascript:, intent:, tel:, file:.
    if (!hasHttpScheme && RegExp(r'^[a-z][a-z0-9+.\-]*:').hasMatch(lower)) {
      return false;
    }
    final normalized = hasHttpScheme ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return false;
    }
    try {
      final launched = await _channel.invokeMethod<bool>(
        'openUrl',
        {'url': uri.toString()},
      );
      return launched ?? false;
    } on PlatformException {
      return false;
    }
  }
}
