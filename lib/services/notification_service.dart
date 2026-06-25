import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class NotificationService {
  static final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications = 
      FlutterLocalNotificationsPlugin();
  static final FlutterSecureStorage _storage = const FlutterSecureStorage();
  
  static String? _cachedFcmToken;
  static bool _isInitialized = false;
  
  static final StreamController<Map<String, dynamic>> _notificationStream = 
      StreamController<Map<String, dynamic>>.broadcast();
  static Stream<Map<String, dynamic>> get notificationStream => _notificationStream.stream;
  
  static final StreamController<int> _unreadCountStream = 
      StreamController<int>.broadcast();
  static Stream<int> get unreadCountStream => _unreadCountStream.stream;
  
  static AndroidNotificationChannel? channel;
  
  static Future<void> initialize() async {
    if (_isInitialized) return;
    
    // Create Android notification channel
    channel = const AndroidNotificationChannel(
      'notifications',
      'App Notifications',
      description: 'Channel for app notifications',
      importance: Importance.high,
      playSound: true,
    );
    
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );
    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    
    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );
    
    if (channel != null) {
      await _localNotifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(channel!);
    }
    
    // Request permissions
    NotificationSettings permissions = await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    
    print('📱 User granted permission: ${permissions.authorizationStatus}');
    
    // Get and cache FCM token
    _cachedFcmToken = await _firebaseMessaging.getToken();
    print('📱 FCM Token obtained: ${_cachedFcmToken?.substring(0, _cachedFcmToken!.length > 20 ? 20 : _cachedFcmToken!.length)}...');
    
    // CRITICAL: Try to save token if user is already logged in
    await _trySaveTokenIfLoggedIn();
    
    // Listen for messages
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);
    
    RemoteMessage? initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      _handleMessageOpenedApp(initialMessage);
    }
    
    // Listen for token refresh
    _firebaseMessaging.onTokenRefresh.listen((newToken) async {
      print('🔄 FCM Token refreshed: $newToken');
      _cachedFcmToken = newToken;
      await _trySaveTokenIfLoggedIn();
    });
    
    _isInitialized = true;
  }
  
  static Future<void> _trySaveTokenIfLoggedIn() async {
    try {
      final accessToken = await _storage.read(key: "access_token");
      if (accessToken != null && _cachedFcmToken != null) {
        print('📱 User is logged in, saving FCM token...');
        await saveTokenToServer(_cachedFcmToken);
      } else if (accessToken == null) {
        print('📱 User not logged in yet, token will be saved on login');
      }
    } catch (e) {
      print('❌ Error checking login status: $e');
    }
  }
  
  static Future<void> saveTokenToServer(String? token) async {
    if (token == null) {
      print('❌ Cannot save null token');
      return;
    }
    
    try {
      final accessToken = await _storage.read(key: "access_token");
      if (accessToken == null) {
        print('⚠️ No access token available, will retry on login');
        return;
      }
      
      print('📤 Sending FCM token to server...');
      print('📤 Token preview: ${token.substring(0, token.length > 20 ? 20 : token.length)}...');
      
      final response = await http.post(
        Uri.parse("https://okullo.pythonanywhere.com/api/save-fcm-token/"),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'token': token}),
      ).timeout(Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        print('✅ FCM token saved to server successfully!');
        final responseData = jsonDecode(response.body);
        print('✅ Server response: ${responseData['status']}');
      } else {
        print('❌ Failed to save FCM token. Status: ${response.statusCode}');
        print('❌ Response: ${response.body}');
      }
    } catch (e) {
      print('❌ Error saving FCM token: $e');
    }
  }
  
  static Future<void> removeTokenFromServer() async {
    try {
      final accessToken = await _storage.read(key: "access_token");
      if (accessToken == null) return;
      
      await http.post(
        Uri.parse("https://okullo.pythonanywhere.com/api/remove-fcm-token/"),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
      );
      print('✅ FCM token removed from server');
    } catch (e) {
      print('❌ Error removing FCM token: $e');
    }
  }
  
  static void _handleForegroundMessage(RemoteMessage message) {
    print('📨 Foreground message received!');
    print('📨 Title: ${message.notification?.title}');
    print('📨 Body: ${message.notification?.body}');
    print('📨 Data: ${message.data}');
    
    if (message.data['action'] == 'refresh_token' || message.data['action'] == 'token_request') {
      print('🔄 Token refresh requested by server!');
      _refreshAndSendToken();
    }
    
    final title = message.notification?.title ?? 'Notification';
    final body = message.notification?.body ?? '';
    
    _showLocalNotification(title, body, message.data);
    _notificationStream.add(message.data);
    _updateUnreadCount();
  }

  static Future<void> _refreshAndSendToken() async {
    print('🔄 Refreshing FCM token...');
    try {
      await FirebaseMessaging.instance.deleteToken();
      final newToken = await FirebaseMessaging.instance.getToken();
      print('📱 New token: $newToken');
      _cachedFcmToken = newToken;
      if (newToken != null) {
        await saveTokenToServer(newToken);
        print('✅ New token sent to server');
      }
    } catch (e) {
      print('❌ Error refreshing token: $e');
    }
  }

  static Future<void> setupBackgroundHandler() async {
    FirebaseMessaging.onBackgroundMessage(_backgroundMessageHandler);
  }

  @pragma('vm:entry-point')
  static Future<void> _backgroundMessageHandler(RemoteMessage message) async {
    print('📨 Background message received');
    if (message.data['action'] == 'refresh_token') {
      await Firebase.initializeApp();
      await _refreshAndSendToken();
    }
  }
  
  static Future<void> _handleMessageOpenedApp(RemoteMessage message) async {
    print('📱 App opened from notification!');
    print('📱 Data: ${message.data}');
    _notificationStream.add({'action': 'tapped', ...message.data});
  }
  
  static Future<void> _showLocalNotification(String title, String body, Map<String, dynamic> data) async {
    AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      channel!.id,
      channel!.name,
      channelDescription: channel!.description,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    
    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    
    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      details,
      payload: jsonEncode(data),
    );
    print('🔔 Local notification shown');
  }
  
  static void _onNotificationTap(NotificationResponse response) {
    print('🔔 Notification tapped: ${response.payload}');
    _notificationStream.add({'action': 'tapped', 'payload': response.payload});
  }
  
  static Future<void> _updateUnreadCount() async {
    try {
      final accessToken = await _storage.read(key: "access_token");
      if (accessToken == null) return;
      
      final response = await http.get(
        Uri.parse("https://okullo.pythonanywhere.com/api/notifications/unread-count/"),
        headers: {'Authorization': 'Bearer $accessToken'},
      );
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final count = data['unread_count'] ?? 0;
        _unreadCountStream.add(count);
        print('📬 Unread count: $count');
      }
    } catch (e) {
      print('❌ Error updating unread count: $e');
    }
  }
  
  // CRITICAL: Call this after successful login
  static Future<void> onUserLogin() async {
    print('📱 ===== USER LOGIN DETECTED =====');
    print('📱 Saving FCM token to server...');
    
    // Get fresh token
    final token = await _firebaseMessaging.getToken();
    print('📱 Current FCM token: ${token?.substring(0, token!.length > 20 ? 20 : token.length)}...');
    
    if (token != null) {
      _cachedFcmToken = token;
      await saveTokenToServer(token);
    } else {
      print('⚠️ FCM token is null, retrying in 2 seconds...');
      await Future.delayed(Duration(seconds: 2));
      final retryToken = await _firebaseMessaging.getToken();
      if (retryToken != null) {
        _cachedFcmToken = retryToken;
        await saveTokenToServer(retryToken);
        print('✅ Token saved on retry');
      } else {
        print('❌ Failed to get FCM token after retry');
      }
    }
    
    await _updateUnreadCount();
    print('📱 ===== LOGIN HANDLING COMPLETE =====');
  }
  
  static Future<void> onUserLogout() async {
    print('📱 User logout, removing token...');
    await removeTokenFromServer();
    await _localNotifications.cancelAll();
  }
  
  // Debug method to check status
  static Future<Map<String, dynamic>> getDebugStatus() async {
    final accessToken = await _storage.read(key: "access_token");
    final fcmToken = await _firebaseMessaging.getToken();
    
    return {
      'has_access_token': accessToken != null,
      'has_fcm_token': fcmToken != null,
      'fcm_token_preview': fcmToken != null && fcmToken.length > 20 
          ? '${fcmToken.substring(0, 20)}...' 
          : fcmToken,
      'is_initialized': _isInitialized,
    };
  }
  
  static void dispose() {
    _notificationStream.close();
    _unreadCountStream.close();
  }
}