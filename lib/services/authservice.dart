import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import "api_service.dart";

class AuthService {
  static final _storage = FlutterSecureStorage();
  static const String baseUrl = "https://okullo.pythonanywhere.com/api";

  static Future<void> saveToken(String token) async {
    await _storage.write(key: "access_token", value: token);
    // Save timestamp when token was saved
    await _storage.write(key: "token_saved_at", value: DateTime.now().millisecondsSinceEpoch.toString());
  }

  static Future<String?> getToken() async {
    return await _storage.read(key: "access_token");
  }

  static Future<void> logout() async {
    await _storage.delete(key: "access_token");
    await _storage.delete(key: "token_saved_at");
    // Clear cache from ApiService as well
    await ApiService.clearCache();
  }

  static Future<bool> isTokenExpired() async {
    final token = await getToken();
    if (token == null) return true;
    
    // You can decode the JWT token to check expiration
    // For now, we'll assume token expires after 24 hours
    final savedAtStr = await _storage.read(key: "token_saved_at");
    if (savedAtStr != null) {
      final savedAt = int.parse(savedAtStr);
      final now = DateTime.now().millisecondsSinceEpoch;
      // Token expires after 24 hours (86400000 milliseconds)
      if (now - savedAt > 86400000) {
        return true;
      }
    }
    return false;
  }

  // Optional: Implement token refresh if your backend supports it
  static Future<String?> refreshToken() async {
    // This would require a refresh token endpoint
    // For now, we'll just logout
    await logout();
    return null;
  }
}