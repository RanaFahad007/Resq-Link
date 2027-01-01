import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../../domain/repositories/repositories.dart';

/// Talks to the ResQLink API and turns every problem into a [Failure].
class ApiClient {
  ApiClient(this.baseUrl, {http.Client? client}) : _http = client ?? http.Client();

  final String baseUrl;
  final http.Client _http;
  String? token;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);
  Map<String, String> get _headers => {
    'Accept': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<http.Response> _run(Future<http.Response> Function() send) async {
    final http.Response response;
    try {
      response = await send().timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const Failure(
        'The server is slow to answer. Check your connection and try again.',
        code: 'offline',
      );
    } on http.ClientException {
      throw const Failure('Cannot reach ResQLink. Check your internet connection.', code: 'offline');
    }
    if (response.statusCode < 400) return response;
    Object? body;
    try {
      body = jsonDecode(response.body);
    } on FormatException {
      body = null;
    }
    final error = body is Map ? body['error'] : null;
    final details = error is Map ? error['details'] : null;
    final first = details is List && details.isNotEmpty ? details.first : null;
    throw Failure(
      (first is Map ? first['message'] as String? : null) ??
          (error is Map ? error['message'] as String? : null) ??
          'Something went wrong (${response.statusCode}). Try again.',
      code: error is Map ? '${error['code']}' : 'error',
      status: response.statusCode,
    );
  }

  dynamic _decode(http.Response r) => r.body.isEmpty ? null : jsonDecode(r.body);

  Future<dynamic> get(String path, [Map<String, String>? query]) async =>
      _decode(await _run(() => _http.get(_uri(path, query), headers: _headers)));

  Future<dynamic> post(String path, [Object body = const {}]) => _send('POST', path, body);
  Future<dynamic> patch(String path, Object body) => _send('PATCH', path, body);

  Future<dynamic> _send(String method, String path, Object body) async => _decode(
    await _run(() async {
      final request = http.Request(method, _uri(path))
        ..headers.addAll({..._headers, 'Content-Type': 'application/json'})
        ..body = jsonEncode(body);
      return http.Response.fromStream(await _http.send(request));
    }),
  );

  Future<dynamic> upload(String path, String name, Uint8List bytes, String mime) async => _decode(
    await _run(() async {
      final request = http.MultipartRequest('POST', _uri(path))
        ..headers.addAll(_headers)
        ..files.add(
          http.MultipartFile.fromBytes('file', bytes, filename: name, contentType: MediaType.parse(mime)),
        );
      return http.Response.fromStream(await _http.send(request));
    }),
  );

  Future<({Uint8List bytes, String mime})> file(String path) async {
    final r = await _run(() => _http.get(_uri(path), headers: _headers));
    return (bytes: r.bodyBytes, mime: r.headers['content-type'] ?? '');
  }
}
