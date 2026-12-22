import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// Talks to the ContainerFlow backend and keeps the login token on the phone.
// The iOS Simulator reaches the Mac through localhost.
class Api {
  static const baseUrl = 'http://localhost:5050/api';
  static const _tokenKey = 'cf_token';
  static String? _token;

  static Future<bool> hasSavedLogin() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
    return _token != null;
  }

  static Future<void> _saveToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  static Future<void> logout() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  static Future<Map<String, dynamic>> _send(String method, String path, [Map<String, dynamic>? body]) async {
    final headers = {
      'Content-Type': 'application/json',
      if (_token != null) 'Authorization': 'Bearer $_token',
    };
    final uri = Uri.parse('$baseUrl$path');
    late http.Response res;
    try {
      res = switch (method) {
        'POST' => await http.post(uri, headers: headers, body: jsonEncode(body ?? {})),
        'PATCH' => await http.patch(uri, headers: headers, body: jsonEncode(body ?? {})),
        _ => await http.get(uri, headers: headers),
      };
    } catch (_) {
      throw ApiException('Cannot reach the server. Is the backend running?');
    }

    final data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 401 && _token != null) await logout();
    if (res.statusCode >= 400) throw ApiException(data['error'] ?? 'Request failed (${res.statusCode})');
    return data;
  }

  // Returns the signed-in user (id, full_name, role, ...)
  static Future<Map<String, dynamic>> login(String email, String password) async {
    final data = await _send('POST', '/auth/login', {'email': email, 'password': password});
    await _saveToken(data['token']);
    return data['user'];
  }

  static Future<Map<String, dynamic>> registerDriver(Map<String, dynamic> details) async {
    final data = await _send('POST', '/auth/register', {...details, 'role': 'driver'});
    await _saveToken(data['token']);
    return data['user'];
  }

  // Current user with driver verification status
  static Future<Map<String, dynamic>> me() => _send('GET', '/auth/me');

  // ---------- Driver ----------
  // Profile with avg_rating and completed_trips
  static Future<Map<String, dynamic>> driver(int driverId) => _send('GET', '/drivers/$driverId');

  static Future<void> setAvailable(bool available) =>
      _send('PATCH', '/drivers/me/availability', {'is_available': available});

  // status: active (assigned → delayed), assigned, completed …
  static Future<List<Map<String, dynamic>>> jobs(String status) async {
    final data = await _send('GET', '/jobs?status=$status&limit=50');
    return List<Map<String, dynamic>>.from(data['data']);
  }

  // accepted, declined, on_the_way, picked_up, delayed, delivered
  static Future<void> setJobStatus(int jobId, String status, [Map<String, dynamic>? extra]) =>
      _send('PATCH', '/jobs/$jobId/status', {'status': status, ...?extra});

  // One job with its timeline (events) and incidents
  static Future<Map<String, dynamic>> job(int jobId) => _send('GET', '/jobs/$jobId');

  static Future<void> sendLocation(int jobId, double latitude, double longitude, double? speedKmh) =>
      _send('POST', '/jobs/$jobId/location', {'latitude': latitude, 'longitude': longitude, 'speed_kmh': speedKmh});

  // type: accident, breakdown, delay, load_issue, other
  static Future<void> reportIncident(Map<String, dynamic> details) => _send('POST', '/incidents', details);

  // ---------- Notifications ----------
  static Future<Map<String, dynamic>> notifications() => _send('GET', '/notifications');

  static Future<void> markNotificationsRead() => _send('PATCH', '/notifications/read');
}

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}
