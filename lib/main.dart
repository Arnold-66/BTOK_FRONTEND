// main.dart

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'dart:async';

import 'loginPage.dart';
import 'translatePage.dart';
import 'profile_page.dart';
import 'edit_profile.dart';
import 'settings_page.dart';
import 'notificationPage.dart';
import 'history.dart';
import 'forgotPasswordPage.dart';
import 'signupPage.dart';
import 'home_page.dart';
import 'detectPage.dart';
import 'voice_assistant_page.dart';
import 'text_to_speech_page.dart';
import 'providers/theme_provider.dart';
import 'firebase_options.dart';
import 'services/notification_service.dart';

List<CameraDescription> cameras = [];

// ========== IN-APP BROWSER PAGE ==========
class InAppBrowserPage extends StatefulWidget {
  final String url;
  final String title;
  const InAppBrowserPage({super.key, required this.url, required this.title});

  @override
  State<InAppBrowserPage> createState() => _InAppBrowserPageState();
}

class _InAppBrowserPageState extends State<InAppBrowserPage> {
  late WebViewController _webViewController;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) => setState(() => _isLoading = true),
          onPageFinished: (String url) => setState(() => _isLoading = false),
          onNavigationRequest: (NavigationRequest request) {
            if (request.url.startsWith('btok://')) {
              Navigator.pop(context);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;
    
    return Scaffold(
      backgroundColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Text(widget.title, style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        actions: [
          IconButton(icon: Icon(Icons.refresh), onPressed: () => _webViewController.reload()),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _webViewController),
          if (_isLoading)
            Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(const Color(0xFF5DADE2)))),
        ],
      ),
    );
  }
}

// ========== MAIN ==========
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final themeProvider = ThemeProvider();
  await themeProvider.loadTheme();

  try {
    cameras = await availableCameras();
  } catch (e) {
    print("Camera error: $e");
    cameras = [];
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  
  NotificationService.setupBackgroundHandler();
  await NotificationService.initialize();

  runApp(
    ChangeNotifierProvider.value(
      value: themeProvider, 
      child: const MyApp(),
    ),
  );
}

// ========== MY APP ==========
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  
  @override
  void initState() {
    super.initState();
    _setupNotificationListeners();
  }
  
  void _setupNotificationListeners() {
    NotificationService.notificationStream.listen((data) {
      if (data['action'] == 'tapped' || data['screen'] == 'notifications') {
        navigatorKey.currentState?.pushNamed('/notifications');
      }
    });
    
    NotificationService.unreadCountStream.listen((count) {
      print('📬 Unread notifications count: $count');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        return MaterialApp(
          title: 'FlutterFlow App',
          debugShowCheckedModeBanner: false,
          navigatorKey: navigatorKey,
          theme: themeProvider.getLightTheme(),
          darkTheme: themeProvider.getDarkTheme(),
          themeMode: themeProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: const AuthGate(),
          routes: {
            '/login': (context) => const LoginPage(),
            '/translate': (context) => const TranslatePage(),
            '/signup': (context) => const SignUpPage(),
            '/forgotpassword': (context) => const ForgotPasswordPage(),
            '/profile': (context) => const ProfilePage(),
            '/editprofile': (context) => EditProfilePage(user: {}, token: ''),
            '/settings': (context) => const SettingsPage(),
            '/history': (context) => const SigningHistoryPage(),
            '/notifications': (context) => const NotificationsPage(),
            '/sign_detection': (context) => const SignDetectionPage(),
            '/homepage': (context) => const HomePage(),
            '/voice_assistant': (context) => const VoiceAssistantPage(),
            '/text_to_speech': (context) => const TextToSpeechPage(),
          },
        );
      },
    );
  }
}

// ========== AUTH GATE ==========
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  bool? isLoggedIn;
  final AppLinks _appLinks = AppLinks();

  @override
  void initState() {
    super.initState();
    checkLogin();
    initDeepLinks();
  }

  Future<void> checkLogin() async {
    try {
      String? token = await storage.read(key: "access_token");
      if (mounted) setState(() => isLoggedIn = token != null);
    } catch (e) {
      print("Error checking login: $e");
      if (mounted) setState(() => isLoggedIn = false);
    }
  }

  Future<void> initDeepLinks() async {
    try {
      final uri = await _appLinks.getInitialLink();
      if (uri != null) handleUri(uri);

      _appLinks.uriLinkStream.listen((Uri? uri) {
        if (uri != null && mounted) handleUri(uri);
      });
    } catch (e) {
      print("Deep link error: $e");
    }
  }

  void handleUri(Uri uri) {
    print('Deep link received: $uri');
    
    if (uri.scheme == "btok" && uri.host == "reset") {
      String uid = uri.pathSegments[0];
      String token = uri.pathSegments[1];
      String webUrl = "https://okullo.pythonanywhere.com/reset-password/$uid/$token/";
      
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => InAppBrowserPage(url: webUrl, title: 'Reset Password'),
        ),
      );
    }
    

     if (uri.scheme == "btok" && uri.host == "profile" && uri.pathSegments.isNotEmpty && uri.pathSegments[0] == "edit") {
    // Navigate to edit profile page
    Navigator.pushNamed(context, '/editprofile');
  }
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    if (isLoggedIn == null) {
      return Scaffold(
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(
              themeProvider.isDarkMode ? Colors.white : const Color(0xFF5DADE2),
            ),
          ),
        ),
      );
    }

    return isLoggedIn == true ? const HomePage() : const LoginPage();
  }
}