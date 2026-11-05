import 'dart:convert';
import 'package:http/http.dart' as http;
import '../widgets/logger.dart';

class ApiService {
  static final http.Client _client = http.Client();
  static const Duration _timeout = Duration(seconds: 15);

  static Future<Map<String, dynamic>?> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    try {
      final uri = Uri.parse(url);
      logD('🌐 GET $uri');
      final response = await _client.get(uri, headers: headers).timeout(_timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        logW('⚠️ HTTP ${response.statusCode}: ${response.body}');
        return null;
      }
    } catch (e) {
      logE('❌ ApiService GET error: $e');
      return null;
    }
  }

  static Future<Map<String, dynamic>?> post(
    String url, {
    Map<String, String>? headers,
    dynamic body,
  }) async {
    try {
      final uri = Uri.parse(url);
      logD('🌐 POST $uri');
      final response = await _client
          .post(
            uri,
            headers: headers ?? {'Content-Type': 'application/json'},
            body: body is String ? body : jsonEncode(body),
          )
          .timeout(_timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        logW('⚠️ HTTP ${response.statusCode}: ${response.body}');
        return null;
      }
    } catch (e) {
      logE('❌ ApiService POST error: $e');
      return null;
    }
  }
}
