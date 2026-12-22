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
    final headers = {'Content-Type': 'application/json', if (_token != null) 'Authorization': 'Bearer $_token'};
    final uri = Uri.parse('$baseUrl$path');
    late http.Response res;
    try {
      res = switch (method) {
        'POST' => await http.post(uri, headers: headers, body: jsonEncode(body ?? {})),
        'PATCH' => await http.patch(uri, headers: headers, body: jsonEncode(body ?? {})),
        'PUT' => await http.put(uri, headers: headers, body: jsonEncode(body ?? {})),
        'DELETE' => await http.delete(uri, headers: headers),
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

  // role: driver or manager (a manager also registers the company)
  static Future<Map<String, dynamic>> register(String role, Map<String, dynamic> details) async {
    final data = await _send('POST', '/auth/register', {...details, 'role': role});
    await _saveToken(data['token']);
    return data['user'];
  }

  // Current user with driver verification status
  static Future<Map<String, dynamic>> me() => _send('GET', '/auth/me');

  // ---------- Profile ----------
  static Future<void> updateProfile({String? fullName, String? phone}) =>
      _send('PATCH', '/auth/me', {'full_name': ?fullName, 'phone': ?phone});

  static Future<void> changePassword(String current, String next) =>
      _send('PATCH', '/auth/password', {'current_password': current, 'new_password': next});

  static Future<void> removePhoto() => _send('DELETE', '/auth/me/photo');

  // Profile photo address; the version (photo_updated_at) makes a new photo load instead of the cached one
  static String photoUrl(int userId, String version) => '$baseUrl/auth/photo/$userId?v=${Uri.encodeComponent(version)}';

  static Map<String, String> get authHeaders => {if (_token != null) 'Authorization': 'Bearer $_token'};

  // JPG or PNG, max 5 MB
  static Future<void> uploadPhoto(String filePath, String fileName) =>
      _sendFile('PUT', '/auth/me/photo', 'photo', filePath, fileName);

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

  // ---------- Manager ----------
  // Approved drivers who are available now (own company + independent)
  static Future<Map<String, dynamic>> availableDrivers() =>
      _send('GET', '/drivers?status=approved&available=true&limit=50');

  // Drivers ranked for a job by the recommendation service: data (score, strengths, concerns),
  // not_eligible (who was left out and why), weights and required_licence
  static Future<Map<String, dynamic>> recommendations(int jobId, int? truckId) =>
      _send('GET', '/jobs/$jobId/recommendations${truckId == null ? '' : '?truck_id=$truckId'}');

  static Future<Map<String, dynamic>> createJob(Map<String, dynamic> details) => _send('POST', '/jobs', details);

  static Future<void> assignJob(int jobId, int driverId, int? truckId) =>
      _send('PATCH', '/jobs/$jobId/assign', {'driver_id': driverId, 'truck_id': ?truckId});

  // The company's trucks; status: available, on_trip, maintenance (empty = all)
  static Future<List<Map<String, dynamic>>> trucks([String status = '']) async {
    final data = await _send('GET', '/trucks?status=$status');
    return List<Map<String, dynamic>>.from(data['data']);
  }

  // Approved drivers the manager can use: own company drivers and independent drivers
  static Future<List<Map<String, dynamic>>> fleetDrivers() async {
    final data = await _send('GET', '/drivers?status=approved&limit=100');
    return List<Map<String, dynamic>>.from(data['data']);
  }

  // body: plate_number, model, container_capacity_ft (20/40/45), required_licence_class
  static Future<void> addTruck(Map<String, dynamic> details) => _send('POST', '/trucks', details);

  // Any of: model, container_capacity_ft, required_licence_class, status
  static Future<void> updateTruck(int truckId, Map<String, dynamic> changes) =>
      _send('PATCH', '/trucks/$truckId', changes);

  // Active jobs with each driver's latest position (live map)
  static Future<List<Map<String, dynamic>>> liveJobs() async {
    final data = await _send('GET', '/jobs/live');
    return List<Map<String, dynamic>>.from(data['data']);
  }

  // completed (after delivery) or cancelled
  static Future<void> managerJobStatus(int jobId, String status) =>
      _send('PATCH', '/jobs/$jobId/status', {'status': status});

  // Rate the driver of a delivered or completed job (1–5 stars); calling again changes the rating
  static Future<void> rateDriver(int jobId, int score, String comment) =>
      _send('PUT', '/jobs/$jobId/rating', {'score': score, 'comment': comment});

  // status: open (not resolved yet) or resolved
  static Future<List<Map<String, dynamic>>> incidents(String status) async {
    final data = await _send('GET', '/incidents?status=$status&limit=50');
    return List<Map<String, dynamic>>.from(data['data']);
  }

  static Future<List<Map<String, dynamic>>> openIncidents() => incidents('open');

  // open, in_progress or resolved
  static Future<void> setIncidentStatus(int incidentId, String status) =>
      _send('PATCH', '/incidents/$incidentId/status', {'status': status});

  // ---------- Documents ----------
  // The driver's own documents (or the manager's company documents) and the list the app asks for
  static Future<Map<String, dynamic>> myDocuments() => _send('GET', '/documents/mine');

  // Uploads a PDF, JPG or PNG (max 5 MB). expiryDate as YYYY-MM-DD for licences and passes.
  static Future<void> uploadDocument(String type, String filePath, String fileName, {String? expiryDate}) =>
      _sendFile('POST', '/documents', 'file', filePath, fileName, {'type': type, 'expiry_date': ?expiryDate});

  // Multipart upload of one file with optional text fields
  static Future<void> _sendFile(
    String method,
    String path,
    String field,
    String filePath,
    String fileName, [
    Map<String, String> fields = const {},
  ]) async {
    final request = http.MultipartRequest(method, Uri.parse('$baseUrl$path'))
      ..fields.addAll(fields)
      ..headers.addAll(authHeaders)
      ..files.add(await http.MultipartFile.fromPath(field, filePath, filename: fileName));

    late http.Response res;
    try {
      res = await http.Response.fromStream(await request.send());
    } catch (_) {
      throw ApiException('Cannot reach the server. Is the backend running?');
    }
    if (res.statusCode >= 400) {
      final data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(res.body) as Map<String, dynamic>;
      throw ApiException(data['error'] ?? 'Upload failed (${res.statusCode})');
    }
  }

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
