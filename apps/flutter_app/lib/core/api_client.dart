import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiClient {
  ApiClient({required this.baseUrl, required String tenantId, required String token})
      : tenantId = tenantId,
        token = token;

  final String baseUrl;
  String tenantId;
  String token;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (tenantId.isNotEmpty) 'X-Tenant-ID': tenantId,
      };

  Future<dynamic> get(String path) async {
    final response = await http.get(Uri.parse('$baseUrl$path'), headers: _headers);
    return _decode(response);
  }

  Future<DownloadResponse> getDownload(String path, {String accept = 'text/csv'}) async {
    final response = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: {..._headers, 'Accept': accept},
    );

    if (response.statusCode >= 400) {
      throw ApiException(_errorMessage(response), response.statusCode);
    }

    return DownloadResponse(
      bytes: response.bodyBytes,
      contentType: response.headers['content-type'] ?? accept,
      filename: _filenameFromContentDisposition(response.headers['content-disposition']),
    );
  }

  Future<dynamic> post(String path, Map<String, dynamic> body, {String? idempotencyKey}) async {
    final headers = {..._headers};
    if (idempotencyKey != null) headers['Idempotency-Key'] = idempotencyKey;
    final response = await http.post(Uri.parse('$baseUrl$path'), headers: headers, body: jsonEncode(body));
    return _decode(response);
  }

  Future<dynamic> postPublic(String path, Map<String, dynamic> body) async {
    final response = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Future<dynamic> patch(String path, Map<String, dynamic> body) async {
    final response = await http.patch(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body));
    return _decode(response);
  }

  Future<void> delete(String path) async {
    final response = await http.delete(Uri.parse('$baseUrl$path'), headers: _headers);
    if (response.statusCode >= 400) {
      throw ApiException(_errorMessage(response), response.statusCode);
    }
  }

  dynamic _decode(http.Response response) {
    if (response.statusCode >= 400) {
      throw ApiException(_errorMessage(response), response.statusCode);
    }
    return response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
  }

  String _errorMessage(http.Response response) {
    if (response.body.isEmpty) return 'Error ${response.statusCode}';

    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['error'] != null) {
        return body['error']['message'].toString();
      }
      if (body is Map && body['detail'] != null) {
        return body['detail'].toString();
      }
    } catch (_) {
      // La respuesta no es JSON; devolvemos un error genérico.
    }

    return 'Error ${response.statusCode}';
  }

  String? _filenameFromContentDisposition(String? contentDisposition) {
    if (contentDisposition == null || contentDisposition.isEmpty) return null;

    final utf8Match = RegExp(r"filename\*=UTF-8''([^;]+)").firstMatch(contentDisposition);
    if (utf8Match != null) return Uri.decodeComponent(utf8Match.group(1)!);

    final filenameMatch = RegExp(r'filename="?([^";]+)"?').firstMatch(contentDisposition);
    return filenameMatch?.group(1);
  }
}

class DownloadResponse {
  DownloadResponse({required this.bytes, required this.contentType, this.filename});

  final List<int> bytes;
  final String contentType;
  final String? filename;
}

class ApiException implements Exception {
  ApiException(this.message, this.statusCode);
  final String message;
  final int statusCode;

  @override
  String toString() => message;
}
