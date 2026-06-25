import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'authservice.dart';
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String baseUrl = "https://okullo.pythonanywhere.com/api";
  
  // Cache user data persistently
  static Map<String, dynamic>? _cachedUser;

  // Helper method to get valid token
  static Future<String?> _getValidToken() async {
    final token = await AuthService.getToken();
    if (token == null) return null;
    
    // Check if token is expired
    final isExpired = await AuthService.isTokenExpired();
    if (isExpired) {
      print("Token expired, logging out...");
      await AuthService.logout();
      return null;
    }
    
    return token;
  }

  // ================= GET PROFILE =================
  static Future<Map<String, dynamic>> getProfile({bool forceRefresh = false}) async {
    // Try to load from memory cache first
    if (!forceRefresh && _cachedUser != null) {
      print("✅ Using cached profile data");
      return Future.value(_cachedUser!);
    }

    // Try to load from persistent storage
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUser = prefs.getString('cached_user');
      if (savedUser != null && !forceRefresh) {
        _cachedUser = jsonDecode(savedUser);
        print("✅ Loaded user from persistent storage");
        return _cachedUser!;
      }
    } catch (e) {
      print("⚠️ Error loading from persistent storage: $e");
    }

    final token = await _getValidToken();
    if (token == null) {
      print("❌ No valid token found");
      if (_cachedUser != null) {
        print("⚠️ Returning cached user data");
        return _cachedUser!;
      }
      throw Exception("No authentication token found. Please login again.");
    }

    print("🌐 Fetching fresh profile data from API...");
    
    try {
      final response = await http.get(
        Uri.parse("$baseUrl/profile/"),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
        },
      ).timeout(const Duration(seconds: 15));

      print("📡 Profile response status: ${response.statusCode}");

      if (response.statusCode == 200) {
        final userData = jsonDecode(response.body);
        
        // Ensure profile picture URL is absolute
        if (userData['profile_picture'] != null && userData['profile_picture'].toString().isNotEmpty) {
          String picUrl = userData['profile_picture'];
          if (!picUrl.startsWith('http')) {
            userData['profile_picture'] = 'https://okullo.pythonanywhere.com$picUrl';
          }
        }
        
        print("✅ Profile data received: ${userData['profile_picture']}");
        
        _cachedUser = userData;
        
        // Save to persistent storage
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('cached_user', jsonEncode(userData));
          print("💾 Saved user data to persistent storage");
        } catch (e) {
          print("⚠️ Error saving to persistent storage: $e");
        }
        
        return userData;
      } else if (response.statusCode == 401) {
        print("🔑 Token invalid/expired");
        await AuthService.logout();
        throw Exception("Session expired. Please login again.");
      } else {
        print("❌ API error: ${response.statusCode}");
        if (_cachedUser != null) {
          print("⚠️ Returning cached user data due to API error");
          return _cachedUser!;
        }
        throw Exception("Failed to load profile: ${response.statusCode}");
      }
    } catch (e) {
      print("❌ Network error: $e");
      if (_cachedUser != null) {
        print("⚠️ Returning cached user data due to network error");
        return _cachedUser!;
      }
      throw Exception("Network error: Unable to connect to server. Please check your internet connection.");
    }
  }

  // ================= UPDATE PROFILE =================
  static Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data, {File? image}) async {
    final token = await _getValidToken();
    if (token == null) {
      throw Exception("No valid token found. Please login again.");
    }

    print("=== UPDATE PROFILE ===");
    print("Updating with data: $data");
    print("Has image: ${image != null}");

    var request = http.MultipartRequest(
      'PUT',
      Uri.parse("$baseUrl/profile/update/"),
    );

    request.headers['Authorization'] = "Bearer $token";

    // Add all text fields
    data.forEach((key, value) {
      if (value != null && value.toString().isNotEmpty) {
        request.fields[key] = value.toString();
        print("Added field: $key = ${value.toString()}");
      }
    });

    // Add image if selected
    if (image != null) {
      // Read image bytes
      final bytes = await image.readAsBytes();
      
      // Determine content type based on file extension
      String contentType = 'image/jpeg';
      if (image.path.toLowerCase().endsWith('.png')) {
        contentType = 'image/png';
      } else if (image.path.toLowerCase().endsWith('.jpg') || image.path.toLowerCase().endsWith('.jpeg')) {
        contentType = 'image/jpeg';
      }
      
      final multipartFile = http.MultipartFile.fromBytes(
        'profile_picture',
        bytes,
        filename: 'profile_${DateTime.now().millisecondsSinceEpoch}.jpg',
        contentType: MediaType.parse(contentType),
      );
      
      request.files.add(multipartFile);
      print("Added image file: ${image.path}");
    }

    try {
      final streamedResponse = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      print("📡 Update response status: ${response.statusCode}");
      print("📡 Update response body: ${response.body}");

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        
        // Ensure profile picture URL is absolute
        if (responseData['profile_picture'] != null && responseData['profile_picture'].toString().isNotEmpty) {
          String picUrl = responseData['profile_picture'];
          if (!picUrl.startsWith('http')) {
            responseData['profile_picture'] = 'https://okullo.pythonanywhere.com$picUrl';
          }
        }
        
        print("✅ Update successful. Profile picture: ${responseData['profile_picture']}");
        
        // Update cache
        _cachedUser = responseData;
        
        // Save to persistent storage
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('cached_user', jsonEncode(responseData));
          print("💾 Updated cached user data");
        } catch (e) {
          print("⚠️ Error saving to persistent storage: $e");
        }
        
        return responseData;
      } else if (response.statusCode == 401) {
        print("🔑 Token expired during update");
        await AuthService.logout();
        throw Exception("Session expired. Please login again.");
      } else {
        print("❌ Update failed with status: ${response.statusCode}");
        final errorBody = jsonDecode(response.body);
        throw Exception(errorBody.toString());
      }
    } catch (e) {
      print("❌ Error updating profile: $e");
      throw Exception("Network error: $e");
    }
  }

  // Clear cache method
  static Future<void> clearCache() async {
    _cachedUser = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cached_user');
      print("🗑️ Cache cleared");
    } catch (e) {
      print("⚠️ Error clearing cache: $e");
    }
  }
}