// providers/notification_provider.dart
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class NotificationProvider extends ChangeNotifier {
  int _unreadCount = 0;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  
  int get unreadCount => _unreadCount;
  
  Future<void> fetchUnreadCount() async {
    try {
      final token = await _storage.read(key: "access_token");
      if (token != null) {
        final response = await http.get(
          Uri.parse("https://okullo.pythonanywhere.com/api/notifications/unread-count/"),
          headers: {'Authorization': 'Bearer $token'},
        );
        
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          _unreadCount = data['unread_count'] ?? 0;
          notifyListeners();
        }
      }
    } catch (e) {
      print("Error fetching unread count: $e");
    }
  }
  
  void decrementCount() {
    if (_unreadCount > 0) {
      _unreadCount--;
      notifyListeners();
    }
  }
}