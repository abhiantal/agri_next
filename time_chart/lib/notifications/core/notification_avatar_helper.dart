// lib/notifications/core/notification_avatar_helper.dart
//
// Downloads a remote profile photo and returns it as a circular bitmap
// ready to hand to flutter_local_notifications as a `largeIcon`. This is
// the actual mechanism WhatsApp/Instagram use: the round photo you see on
// a message/like/follow notification is not a special OS feature, it's a
// bitmap the app pre-crops to a circle and attaches as the large icon.

import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../widgets/logger.dart';

class NotificationAvatarHelper {
  NotificationAvatarHelper._();

  // 128px matches Android's recommended large-icon size closely enough
  // while staying cheap to download/decode on a mobile connection.
  static const int _size = 128;

  // In-memory cache so re-notifications from the same sender (e.g. a
  // second chat message arriving 10 seconds later) don't re-download and
  // re-crop the same photo.
  static final Map<String, Uint8List> _cache = {};

  /// Returns a circular [ByteArrayAndroidBitmap] for [avatarUrl], or null if
  /// there's no URL or the download/decode fails — callers should fall back
  /// to the default category icon in that case, never leave this awaited
  /// unguarded in the notification-building critical path.
  static Future<AndroidBitmap<Object>?> getCircularLargeIcon(
    String? avatarUrl,
  ) async {
    if (avatarUrl == null || avatarUrl.isEmpty) return null;

    try {
      final bytes = await _getCircularBytes(
        avatarUrl,
      ).timeout(const Duration(seconds: 4));
      if (bytes == null) return null;
      return ByteArrayAndroidBitmap(bytes);
    } catch (e) {
      logW('⚠️ Avatar large-icon failed for $avatarUrl: $e');
      return null;
    }
  }

  static Future<Uint8List?> _getCircularBytes(String url) async {
    final trimmed = url.trim();
    final cached = _cache[trimmed];
    if (cached != null) return cached;

    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }

    final response = await http.get(uri).timeout(const Duration(seconds: 4));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      return null;
    }

    final codec = await ui.instantiateImageCodec(
      response.bodyBytes,
      targetWidth: _size,
      targetHeight: _size,
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final rect = ui.Rect.fromLTWH(0, 0, _size.toDouble(), _size.toDouble());
    final clipPath = ui.Path()..addOval(rect);

    canvas.clipPath(clipPath);
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      ui.Paint(),
    );

    final circularImage = await recorder.endRecording().toImage(_size, _size);
    final byteData = await circularImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    image.dispose();
    circularImage.dispose();

    if (byteData == null) return null;

    final result = byteData.buffer.asUint8List();
    // Simple unbounded-ish cache guard: keep it from growing forever during
    // a long chat/social session.
    if (_cache.length > 200) _cache.clear();
    _cache[url] = result;
    return result;
  }

  static void clearCache() => _cache.clear();
}
