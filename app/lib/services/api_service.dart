import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models.dart';

class ApiException implements Exception {
  final int status;
  final String code;
  final String message;
  ApiException(this.status, this.code, this.message);
  @override
  String toString() => message;
}

/// Client for our in-house Flask API on Render.
class ApiService {
  // Render's free plan sleeps; the first request after a nap can take ~1 minute.
  static const _timeout = Duration(seconds: 90);

  static Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('${AppConfig.apiBaseUrl}$path').replace(queryParameters: query);

  static Future<Map<String, String>> _headers() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw ApiException(401, 'unauthenticated', 'Please log in again.');
    return {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};
  }

  /// Fire-and-forget request that wakes the Render server early.
  static Future<void> wakeUp() async {
    try {
      await http.get(_uri('/health')).timeout(_timeout);
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> _send(String method, String path, {Object? body}) async {
    final req = http.Request(method, _uri(path))..headers.addAll(await _headers());
    if (body != null) req.body = jsonEncode(body);
    late http.Response res;
    try {
      res = await http.Response.fromStream(await req.send().timeout(_timeout));
    } on SocketException {
      throw ApiException(0, 'network', 'Cannot reach the server. Check your internet connection.');
    } on Exception {
      throw ApiException(0, 'timeout', 'The server did not respond. Try again in a moment.');
    }
    Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(res.statusCode, 'bad_response', 'Unexpected server response (${res.statusCode}).');
    }
    if (res.statusCode >= 400 || data['ok'] != true) {
      throw ApiException(res.statusCode, (data['error'] ?? 'error') as String,
          (data['message'] ?? 'Request failed') as String);
    }
    return data;
  }

  static Future<Map<String, dynamic>> startSession({
    required String classId,
    required double lat,
    required double lng,
    int durationMinutes = AppConfig.defaultSessionMinutes,
  }) async {
    final data = await _send('POST', '/session/start', body: {
      'classId': classId,
      'lat': lat,
      'lng': lng,
      'durationMinutes': durationMinutes,
    });
    await FirebaseAnalytics.instance.logEvent(name: 'session_started');
    return data;
  }

  static Future<void> endSession(String classId, String sessionId) =>
      _send('POST', '/session/end', body: {'classId': classId, 'sessionId': sessionId});

  static Future<Map<String, dynamic>> verifyAttendance({
    required String qrData,
    required double lat,
    required double lng,
  }) async {
    try {
      final data = await _send('POST', '/attendance/verify', body: {'qrData': qrData, 'lat': lat, 'lng': lng});
      await FirebaseAnalytics.instance.logEvent(name: 'attendance_checkin', parameters: {'result': 'present'});
      return data;
    } on ApiException catch (e) {
      await FirebaseAnalytics.instance.logEvent(name: 'attendance_checkin', parameters: {'result': e.code});
      rethrow;
    }
  }

  /// Lecturer sets one student's attendance by hand.
  static Future<void> markAttendance({
    required String classId,
    required String sessionId,
    required String uid,
    required AttendanceStatus status,
    String reason = '',
  }) =>
      _send('POST', '/attendance/mark', body: {
        'classId': classId,
        'sessionId': sessionId,
        'uid': uid,
        'status': status.name,
        'reason': reason,
      });

  static Future<Map<String, dynamic>> report(String classId) =>
      _send('GET', '/class/$classId/report');

  static Future<int> setRadius(String classId, int radius) async {
    final data = await _send('PUT', '/class/$classId/radius', body: {'radius': radius});
    return (data['radius'] as num).toInt();
  }

  /// Downloads the export file. Returns (filename, bytes).
  static Future<(String, Uint8List)> export(String classId, {String format = 'csv'}) async {
    final res = await http
        .get(_uri('/class/$classId/export', {'format': format}), headers: await _headers())
        .timeout(_timeout);
    if (res.statusCode != 200) {
      String msg = 'Export failed (${res.statusCode}).';
      try {
        msg = (jsonDecode(res.body) as Map)['message'] as String;
      } catch (_) {}
      throw ApiException(res.statusCode, 'export_failed', msg);
    }
    final cd = res.headers['content-disposition'] ?? '';
    final match = RegExp(r'filename="([^"]+)"').firstMatch(cd);
    return (match?.group(1) ?? 'attendance.$format', res.bodyBytes);
  }
}
