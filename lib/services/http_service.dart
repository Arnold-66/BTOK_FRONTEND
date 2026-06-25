import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'token_service.dart';
import 'dart:async';

class HttpService {
  static final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const int maxRetries = 3;
  
  static Future<http.Response> getWithAuth(
    String url, {
    Map<String, String>? headers,
    int retryCount = 0,
  }) async {
    String? token = await TokenService.getAccessToken();
    
    final defaultHeaders = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      ...?headers,
    };
    
    try {
      final response = await http.get(
        Uri.parse(url),
        headers: defaultHeaders,
      ).timeout(Duration(seconds: 15));
      
      // If unauthorized, try to refresh token and retry
      if (response.statusCode == 401 && retryCount < maxRetries) {
        print("🔄 Token expired, refreshing...");
        final refreshed = await TokenService.refreshToken();
        
        if (refreshed) {
          print("✅ Token refreshed, retrying request...");
          return await getWithAuth(url, headers: headers, retryCount: retryCount + 1);
        } else {
          // Refresh failed, user needs to login again
          await TokenService.clearTokens();
          throw Exception("Session expired. Please login again.");
        }
      }
      
      return response;
    } on TimeoutException {
      if (retryCount < maxRetries) {
        print("⏱️ Timeout, retrying... (${retryCount + 1}/$maxRetries)");
        await Future.delayed(Duration(seconds: 1));
        return await getWithAuth(url, headers: headers, retryCount: retryCount + 1);
      }
      rethrow;
    }
  }
  
  static Future<http.Response> postWithAuth(
    String url, {
    Object? body,
    Map<String, String>? headers,
    int retryCount = 0,
  }) async {
    String? token = await TokenService.getAccessToken();
    
    final defaultHeaders = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      ...?headers,
    };
    
    try {
      final response = await http.post(
        Uri.parse(url),
        headers: defaultHeaders,
        body: body,
      ).timeout(Duration(seconds: 20));
      
      // If unauthorized, try to refresh token and retry
      if (response.statusCode == 401 && retryCount < maxRetries) {
        print("🔄 Token expired, refreshing...");
        final refreshed = await TokenService.refreshToken();
        
        if (refreshed) {
          print("✅ Token refreshed, retrying request...");
          return await postWithAuth(url, body: body, headers: headers, retryCount: retryCount + 1);
        } else {
          await TokenService.clearTokens();
          throw Exception("Session expired. Please login again.");
        }
      }
      
      return response;
    } on TimeoutException {
      if (retryCount < maxRetries) {
        print("⏱️ Timeout, retrying... (${retryCount + 1}/$maxRetries)");
        await Future.delayed(Duration(seconds: 2));
        return await postWithAuth(url, body: body, headers: headers, retryCount: retryCount + 1);
      }
      rethrow;
    }
  }
  
  static Future<http.Response> putWithAuth(
    String url, {
    Object? body,
    Map<String, String>? headers,
    int retryCount = 0,
  }) async {
    String? token = await TokenService.getAccessToken();
    
    final defaultHeaders = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      ...?headers,
    };
    
    try {
      final response = await http.put(
        Uri.parse(url),
        headers: defaultHeaders,
        body: body,
      ).timeout(Duration(seconds: 15));
      
      if (response.statusCode == 401 && retryCount < maxRetries) {
        final refreshed = await TokenService.refreshToken();
        if (refreshed) {
          return await putWithAuth(url, body: body, headers: headers, retryCount: retryCount + 1);
        }
      }
      return response;
    } on TimeoutException {
      if (retryCount < maxRetries) {
        await Future.delayed(Duration(seconds: 1));
        return await putWithAuth(url, body: body, headers: headers, retryCount: retryCount + 1);
      }
      rethrow;
    }
  }
  
  static Future<http.Response> deleteWithAuth(
    String url, {
    Map<String, String>? headers,
    int retryCount = 0,
  }) async {
    String? token = await TokenService.getAccessToken();
    
    final defaultHeaders = {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      ...?headers,
    };
    
    try {
      final response = await http.delete(
        Uri.parse(url),
        headers: defaultHeaders,
      ).timeout(Duration(seconds: 15));
      
      if (response.statusCode == 401 && retryCount < maxRetries) {
        final refreshed = await TokenService.refreshToken();
        if (refreshed) {
          return await deleteWithAuth(url, headers: headers, retryCount: retryCount + 1);
        }
      }
      return response;
    } on TimeoutException {
      if (retryCount < maxRetries) {
        await Future.delayed(Duration(seconds: 1));
        return await deleteWithAuth(url, headers: headers, retryCount: retryCount + 1);
      }
      rethrow;
    }
  }
}