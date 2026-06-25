import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'widgets/global_drawer.dart';
import '../providers/theme_provider.dart';

class TranslatePage extends StatefulWidget {
  const TranslatePage({super.key});

  @override
  State<TranslatePage> createState() => _TranslatePageState();
}

class _TranslatePageState extends State<TranslatePage> {
  InAppWebViewController? controller;
  bool isOffline = false;
  bool isLoading = true;
  bool hasError = false;
  double loadProgress = 0.0;
  StreamSubscription? internetSub;
  Timer? _loadTimeoutTimer;
  
  // Cache the webview to prevent reloading
  static InAppWebViewController? cachedController;
  static bool isInitialLoad = true;
  
  // History data
  List<Map<String, dynamic>> recentHistory = [];
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  void initState() {
    super.initState();
    init();
    listenInternet();
    loadRecentHistory();
    _startLoadTimeout();
  }

  void _startLoadTimeout() {
    _loadTimeoutTimer = Timer(Duration(seconds: 8), () {
      if (isLoading && mounted) {
        setState(() {
          isLoading = false;
          hasError = true;
        });
        _showSnackBar('Loading timeout. Please check your connection.', Colors.red);
      }
    });
  }

  Future<void> loadRecentHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyData = prefs.getString('signing_history');
      if (historyData != null) {
        List<Map<String, dynamic>> history = 
            List<Map<String, dynamic>>.from(jsonDecode(historyData));
        setState(() {
          recentHistory = history.take(5).toList();
        });
      }
      
      // Also try to load from backend
      await _loadHistoryFromBackend();
    } catch (e) {
      print("Error loading recent history: $e");
    }
  }

  Future<void> _loadHistoryFromBackend() async {
    try {
      final token = await _storage.read(key: "access_token");
      if (token != null) {
        final response = await http.get(
          Uri.parse('https://okullo.pythonanywhere.com/api/history/'),
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(Duration(seconds: 5));
        
        if (response.statusCode == 200 && mounted) {
          final data = json.decode(response.body);
          if (data['results'] != null && data['results'].isNotEmpty) {
            final backendHistory = List<Map<String, dynamic>>.from(data['results'].take(5).map((item) => {
              'input': item['input_text'],
              'output': item['translated_text'],
              'timestamp': item['created_at'],
            }));
            if (backendHistory.isNotEmpty && mounted) {
              setState(() {
                recentHistory = backendHistory;
              });
            }
          }
        }
      }
    } catch (e) {
      print("Error loading backend history: $e");
    }
  }

  // Save history to backend
  Future<void> saveSigningHistory(String inputText, String translatedText) async {
    print("📝 Saving history: $inputText -> $translatedText");
    
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token == null) {
        print("No token found, saving locally only");
        await _saveToLocalHistory(inputText, translatedText);
        return;
      }

      // Save to backend API with timeout
      final response = await http.post(
        Uri.parse("https://okullo.pythonanywhere.com/api/history/"),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'input_text': inputText,
          'translated_text': translatedText,
        }),
      ).timeout(Duration(seconds: 5));

      if (response.statusCode == 201) {
        print("✅ History saved to backend");
        await _saveToLocalHistory(inputText, translatedText);
        
        // Show quick snackbar
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Translation saved'),
              duration: Duration(milliseconds: 800),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        print("Failed to save to backend: ${response.body}");
        await _saveToLocalHistory(inputText, translatedText);
      }
    } catch (e) {
      print("Error saving history: $e");
      await _saveToLocalHistory(inputText, translatedText);
    }
  }

  // Save to local storage as backup
  Future<void> _saveToLocalHistory(String inputText, String translatedText) async {
    final prefs = await SharedPreferences.getInstance();
    final historyData = prefs.getString('signing_history');
    List<Map<String, dynamic>> history = [];
    
    if (historyData != null) {
      history = List<Map<String, dynamic>>.from(jsonDecode(historyData));
    }
    
    // Check for duplicate (same input in last 5)
    bool isDuplicate = history.take(5).any((item) => item['input'] == inputText);
    if (!isDuplicate) {
      history.insert(0, {
        'input': inputText,
        'output': translatedText,
        'timestamp': DateTime.now().toIso8601String(),
      });
    }
    
    // Keep only last 50 entries
    if (history.length > 50) {
      history = history.sublist(0, 50);
    }
    
    await prefs.setString('signing_history', jsonEncode(history));
    
    // Update recent history display (don't refresh if duplicate)
    if (mounted && !isDuplicate) {
      setState(() {
        recentHistory = history.take(5).toList();
      });
    }
    
    print("✅ History saved locally");
  }

  void listenInternet() {
    internetSub = Connectivity().onConnectivityChanged.listen((event) {
      bool offline = event == ConnectivityResult.none;
      if (offline != isOffline) {
        setState(() => isOffline = offline);
        if (!offline && hasError && mounted) {
          setState(() {
            hasError = false;
            isLoading = true;
          });
          _reloadWebView();
        }
        if (offline) {
          showOffline();
        }
      }
    });
  }

  Future<void> _reloadWebView() async {
    if (controller != null) {
      await controller?.reload();
    }
  }

  Future<void> _syncSpeedToWebView() async {
    final prefs = await SharedPreferences.getInstance();
    final speedText = prefs.getString('animation_speed') ?? 'Normal';
    
    double speedValue;
    switch (speedText) {
      case 'Slow':
        speedValue = 0.7;
        break;
      case 'Normal':
        speedValue = 1.0;
        break;
      case 'Fast':
        speedValue = 1.3;
        break;
      default:
        speedValue = 1.0;
        break;
    }
    
    if (controller != null) {
      await controller?.evaluateJavascript(source: '''
        if (typeof setSpeed === 'function') {
          setSpeed($speedValue);
        }
      ''');
    }
  }

  void showOffline() {
    controller?.loadData(data: """
    <!DOCTYPE html>
    <html>
    <head>
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
          display: flex;
          justify-content: center;
          align-items: center;
          height: 100vh;
          background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
          font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;
        }
        .offline-card {
          background: white;
          padding: 40px;
          border-radius: 30px;
          text-align: center;
          max-width: 90%;
          box-shadow: 0 20px 60px rgba(0,0,0,0.2);
        }
        .offline-icon { font-size: 80px; margin-bottom: 20px; }
        h2 { color: #333; margin-bottom: 10px; font-size: 28px; }
        p { color: #666; margin-bottom: 20px; font-size: 16px; }
        .spinner {
          width: 40px;
          height: 40px;
          margin: 20px auto;
          border: 4px solid #f3f3f3;
          border-top: 4px solid #667eea;
          border-radius: 50%;
          animation: spin 1s linear infinite;
        }
        @keyframes spin {
          0% { transform: rotate(0deg); }
          100% { transform: rotate(360deg); }
        }
      </style>
    </body>
    <body>
      <div class="offline-card">
        <div class="offline-icon">🌐</div>
        <h2>No Internet Connection</h2>
        <p>Please check your connection and try again</p>
        <div class="spinner"></div>
        <p style="font-size: 14px; margin-top: 20px;">Waiting for connection...</p>
      </div>
    </body>
    </html>
    """);
  }

  Future<void> init() async {
    await Permission.microphone.request();
    await Permission.camera.request();
    setState(() {});
  }

  @override
  void dispose() {
    _loadTimeoutTimer?.cancel();
    internetSub?.cancel();
    // Don't dispose controller - keep cached
    super.dispose();
  }

  void _showSnackBar(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;
    
    return Scaffold(
      drawer: const GlobalDrawer(),
      backgroundColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF5F6F8),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        title: Text(
          "Sign Language Translator",
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 18),
        ),
        actions: [
          IconButton(
            onPressed: () => Navigator.pushNamed(context, '/history'),
            icon: Icon(Icons.history_outlined),
            tooltip: 'History',
          ),
          IconButton(
            onPressed: () {
              if (controller != null) {
                _reloadWebView();
                _showSnackBar('Refreshing...', Colors.blue);
              }
            },
            icon: Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          if (isOffline)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              color: Colors.orange.shade600,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.wifi_off, color: Colors.white, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    "Offline Mode - Some features may be limited",
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          
          // Loading Progress Indicator
          if (isLoading && !hasError)
            Container(
              height: 2,
              child: LinearProgressIndicator(
                value: loadProgress,
                backgroundColor: Colors.grey.shade300,
                valueColor: AlwaysStoppedAnimation(const Color(0xFF5DADE2)),
              ),
            ),
          
          Expanded(
            child: Stack(
              children: [
                // WebView
                InAppWebView(
                  initialUrlRequest: URLRequest(
                    url: WebUri("https://okullo.pythonanywhere.com?embed=1&cache=true"),
                  ),
                  initialSettings: InAppWebViewSettings(
                    mediaPlaybackRequiresUserGesture: false,
                    allowsInlineMediaPlayback: true,
                    javaScriptEnabled: true,
                    cacheEnabled: true,
                    cacheMode: CacheMode.LOAD_CACHE_ELSE_NETWORK,
                    useShouldOverrideUrlLoading: true,
                    useOnLoadResource: true,
                    verticalScrollBarEnabled: true,
                    horizontalScrollBarEnabled: false,
                    supportZoom: true,
                    domStorageEnabled: true,
                    databaseEnabled: true,
                  ),
                  androidOnPermissionRequest: (controller, origin, resources) async {
                    return PermissionRequestResponse(
                      resources: resources,
                      action: PermissionRequestResponseAction.GRANT,
                    );
                  },
                  onWebViewCreated: (ctrl) {
                    controller = ctrl;
                    cachedController = ctrl;
                    
                    // Add JavaScript handler for saving history
                    ctrl.addJavaScriptHandler(
                      handlerName: 'saveHistory',
                      callback: (args) async {
                        print("📱 Received saveHistory call");
                        if (args.isNotEmpty) {
                          final data = args[0] as Map<String, dynamic>;
                          await saveSigningHistory(
                            data['input_text'] ?? '',
                            data['translated_text'] ?? ''
                          );
                          return {'success': true};
                        }
                        return {'success': false};
                      },
                    );
                  },
                  onLoadStart: (ctrl, url) {
                    setState(() {
                      isLoading = true;
                      hasError = false;
                    });
                  },
                  onProgressChanged: (ctrl, progress) {
                    setState(() {
                      loadProgress = progress / 100;
                    });
                  },
                  onLoadStop: (ctrl, url) {
                    _loadTimeoutTimer?.cancel();
                    setState(() {
                      isLoading = false;
                      hasError = false;
                      isPageReady = true;
                    });
                    
                    // Inject token and setup
                    _injectToken();
                    _syncSpeedToWebView();
                    
                    // Inject JavaScript bridge for history saving
                    ctrl.evaluateJavascript(source: '''
                      (function() {
                        console.log('Flutter bridge initializing...');
                        
                        // Save history function for Flutter
                        window.saveToHistory = function(inputText, translatedText) {
                          if (window.flutter_inappwebview) {
                            window.flutter_inappwebview.callHandler('saveHistory', {
                              input_text: inputText,
                              translated_text: translatedText,
                              timestamp: new Date().toISOString()
                            }).catch(err => console.error('Save failed:', err));
                          }
                        };
                        
                        // Enhance playGloss to save history
                        const checkAndEnhance = setInterval(function() {
                          const originalPlayGloss = window.playGloss;
                          if (typeof originalPlayGloss === 'function') {
                            clearInterval(checkAndEnhance);
                            
                            window.playGloss = async function() {
                              const input = document.getElementById('glossInput');
                              const originalText = input ? input.value.trim() : '';
                              
                              if (originalText && originalText.length > 0) {
                                const tokens = originalText.toLowerCase().trim().split(/[\\s,\\.!?]+/).filter(t => t.length > 0);
                                if (tokens.length > 0) {
                                  setTimeout(() => {
                                    if (window.saveToHistory) {
                                      window.saveToHistory(originalText, tokens.join(' '));
                                    }
                                  }, (Math.min(tokens.length, 10) * 150) + 500);
                                }
                              }
                              
                              return originalPlayGloss.apply(this, arguments);
                            };
                            
                            console.log('✅ playGloss enhanced with history saving');
                          }
                        }, 100);
                        
                        setTimeout(() => clearInterval(checkAndEnhance), 5000);
                      })();
                    ''');
                  },
                  onLoadError: (ctrl, url, code, message) {
                    _loadTimeoutTimer?.cancel();
                    setState(() {
                      isLoading = false;
                      hasError = true;
                    });
                    if (!isOffline) {
                      showOffline();
                    }
                  },
                  onLoadHttpError: (ctrl, url, statusCode, description) {
                    print("HTTP Error: $statusCode - $description");
                  },
                ),
                
                // Loading indicator overlay
                if (isLoading && !hasError)
                  Container(
                    color: isDarkMode ? const Color(0xFF121212) : Colors.white,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation(const Color(0xFF5DADE2)),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Loading translator... ${(loadProgress * 100).toInt()}%',
                            style: GoogleFonts.poppins(
                              color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                
                // Error overlay
                if (hasError && !isLoading)
                  Container(
                    color: isDarkMode ? const Color(0xFF121212) : Colors.white,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 64,
                            color: Colors.red.shade300,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Failed to load translator',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Please check your connection',
                            style: GoogleFonts.poppins(
                              color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                isLoading = true;
                                hasError = false;
                              });
                              _reloadWebView();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF5DADE2),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              'Retry',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          
          // Recent translations bar (only show when loaded)
          if (recentHistory.isNotEmpty && !isOffline && !isLoading)
            Container(
              color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Recent Translations",
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade700,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pushNamed(context, '/history'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size(0, 0),
                        ),
                        child: Text(
                          "View All",
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: const Color(0xFF5DADE2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: recentHistory.map((item) {
                        final inputText = item['input'] ?? '';
                        return GestureDetector(
                          onTap: () {
                            if (controller != null) {
                              final escapedText = inputText.replaceAll("'", "\\'").replaceAll('\n', ' ');
                              controller?.evaluateJavascript(source: '''
                                try {
                                  const input = document.getElementById('glossInput');
                                  if (input) {
                                    input.value = '$escapedText';
                                    if (typeof window.playGloss === 'function') {
                                      window.playGloss();
                                    } else {
                                      console.log('playGloss not ready');
                                    }
                                  }
                                } catch(e) {
                                  console.error(e);
                                }
                              ''');
                            }
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: isDarkMode ? const Color(0xFF2C2C2C) : const Color(0xFFF0F0F0),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.history, 
                                  size: 12, 
                                  color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade600
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  inputText.length > 18 
                                      ? '${inputText.substring(0, 18)}...' 
                                      : inputText,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: isDarkMode ? Colors.grey.shade300 : Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _injectToken() async {
    final token = await _storage.read(key: "access_token");
    if (token != null && controller != null) {
      await controller?.evaluateJavascript(source: '''
        try {
          localStorage.setItem('access_token', '$token');
          console.log('Token injected');
        } catch(e) {
          console.error('Token injection failed:', e);
        }
      ''');
    }
  }
  
  // Keep this for compatibility with existing code
  bool isPageReady = false;
}