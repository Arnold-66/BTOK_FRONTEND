import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';

class TokenService {
  static final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static Timer? _refreshTimer;
  
  // Store tokens with expiration
  static Future<void> saveTokens(String accessToken, String refreshToken) async {
    await _storage.write(key: "access_token", value: accessToken);
    await _storage.write(key: "refresh_token", value: refreshToken);
    
    // Calculate expiration (default 5 minutes for access token)
    // Start refresh timer 30 seconds before expiration
    _startAutoRefreshTimer(4 * 60); // Refresh after 4 minutes
  }
  
  static Future<String?> getAccessToken() async {
    return await _storage.read(key: "access_token");
  }
  
  static Future<String?> getRefreshToken() async {
    return await _storage.read(key: "refresh_token");
  }
  
  static Future<void> clearTokens() async {
    await _storage.delete(key: "access_token");
    await _storage.delete(key: "refresh_token");
    _refreshTimer?.cancel();
  }
  
  static void _startAutoRefreshTimer(int seconds) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(Duration(seconds: seconds), () async {
      await refreshToken();
    });
  }
  
  static Future<bool> refreshToken() async {
    try {
      final refreshToken = await getRefreshToken();
      if (refreshToken == null) return false;
      
      final response = await http.post(
        Uri.parse('https://okullo.pythonanywhere.com/api/token/refresh/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': refreshToken}),
      ).timeout(Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final newAccessToken = data['access'];
        await _storage.write(key: "access_token", value: newAccessToken);
        
        // Restart timer
        _startAutoRefreshTimer(4 * 60);
        print("✅ Token refreshed successfully");
        return true;
      } else {
        print("❌ Token refresh failed");
        return false;
      }
    } catch (e) {
      print("❌ Token refresh error: $e");
      return false;
    }
  }
  
  static Future<bool> isTokenValid() async {
    final token = await getAccessToken();
    if (token == null) return false;
    
    // Optional: Check if token is expired by decoding JWT
    // For now, assume valid and let API handle 401
    return true;
  }
}