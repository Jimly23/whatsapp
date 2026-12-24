import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final int statusCode;
  final String message;

  const ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

class ApiClient {
  static const _tokenStorageKey = 'whatsapp_clone_jwt_token';

  final String baseUrl;
  final http.Client _http;
  final FlutterSecureStorage _storage;

  String? _token;

  ApiClient({
    required this.baseUrl,
    http.Client? httpClient,
    FlutterSecureStorage? storage,
  })  : _http = httpClient ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();

  String? get token => _token;

  bool get hasToken => _token != null && _token!.isNotEmpty;

  Future<String?> loadToken() async {
    if (_token != null) return _token;
    try {
      _token = await _storage.read(key: _tokenStorageKey);
    } catch (_) {
      // Fallback to in-memory only when secure storage is unavailable
    }
    return _token;
  }

  Future<void> saveToken(String token) async {
    _token = token;
    try {
      await _storage.write(key: _tokenStorageKey, value: token);
    } catch (_) {
      // Ignore storage failures in test / unsupported environments
    }
  }

  Future<void> clearToken() async {
    _token = null;
    try {
      await _storage.delete(key: _tokenStorageKey);
    } catch (_) {
      // Ignore storage failures
    }
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$normalizedPath');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  Map<String, String> _headers({bool jsonBody = true}) {
    return {
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
      if (_token != null && _token!.isNotEmpty)
        'Authorization': 'Bearer $_token',
    };
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final response = await _http.get(_uri(path, query), headers: _headers(jsonBody: false));
    return _decodeResponse(response);
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) async {
    final response = await _http.post(
      _uri(path),
      headers: _headers(),
      body: body == null ? null : jsonEncode(body),
    );
    return _decodeResponse(response);
  }

  Future<dynamic> patch(String path, {Map<String, dynamic>? body}) async {
    final response = await _http.patch(
      _uri(path),
      headers: _headers(),
      body: body == null ? null : jsonEncode(body),
    );
    return _decodeResponse(response);
  }

  Future<dynamic> delete(String path, {Map<String, String>? query}) async {
    final response = await _http.delete(
      _uri(path, query),
      headers: _headers(jsonBody: false),
    );
    return _decodeResponse(response);
  }

  Future<String> uploadImage(
    Uint8List bytes, {
    String filename = 'image.jpg',
  }) async {
    final request = http.MultipartRequest('POST', _uri('/api/media/upload'));
    if (_token != null && _token!.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $_token';
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: filename,
      ),
    );
    final streamed = await _http.send(request);
    final response = await http.Response.fromStream(streamed);
    final data = _decodeResponse(response) as Map<String, dynamic>;
    final url = data['url'] as String?;
    if (url == null || url.isEmpty) {
      throw const ApiException(500, 'Server tidak mengembalikan URL media.');
    }
    return url;
  }

  dynamic _decodeResponse(http.Response response) {
    final raw = response.body.trim();
    dynamic decoded;
    if (raw.isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        decoded = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    String message = 'Terjadi kesalahan (HTTP ${response.statusCode}).';
    if (decoded is Map<String, dynamic> && decoded['error'] is String) {
      message = decoded['error'] as String;
    }
    throw ApiException(response.statusCode, message);
  }

  void dispose() {
    _http.close();
  }
}
