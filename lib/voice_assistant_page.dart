import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:async';
import '../providers/theme_provider.dart';
import 'widgets/global_drawer.dart';

class VoiceAssistantPage extends StatefulWidget {
  const VoiceAssistantPage({super.key});

  @override
  State<VoiceAssistantPage> createState() => _VoiceAssistantPageState();
}

class _VoiceAssistantPageState extends State<VoiceAssistantPage> {
  late stt.SpeechToText _speech;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _textController = TextEditingController();
  
  // UI States
  bool _isListening = false;
  bool _isProcessing = false;
  bool _hasConnection = true;
  
  // Data
  List<ChatMessage> _messages = [];
  String _recognizedText = "";
  
  // Voice settings
  String _selectedVoice = "Female";
  double _speechRate = 0.5;
  double _speechPitch = 1.0;
  
  // Retry mechanism
  int _retryCount = 0;
  static const int maxRetries = 2;
  int _failedRequests = 0;

  @override
  void initState() {
    super.initState();
    _initializeSpeech();
    _loadVoiceSettings();
    _loadChatHistory();
    
    _addBotMessage("👋 Hi! Tap the microphone to start speaking.");
  }

  @override
  void dispose() {
    _stopListening();
    _speech.stop();
    _scrollController.dispose();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _loadChatHistory() async {
    try {
      final token = await _secureStorage.read(key: "access_token");
      if (token != null && _hasConnection) {
        final response = await http.get(
          Uri.parse('https://okullo.pythonanywhere.com/api/voice/history/'),
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 5));
        
        if (response.statusCode == 200 && mounted) {
          final data = json.decode(response.body);
          if (data['success'] == true && data['history'] != null) {
            setState(() {
              _messages = [];
              for (var item in data['history']) {
                _messages.add(ChatMessage(
                  text: item['user_input'],
                  isUser: true,
                  timestamp: DateTime.parse(item['timestamp']),
                ));
                _messages.add(ChatMessage(
                  text: item['bot_response'],
                  isUser: false,
                  timestamp: DateTime.parse(item['timestamp']),
                ));
              }
            });
            _scrollToBottom();
          }
        }
      }
    } catch (e) {
      // Silent fail - don't block UI
    }
  }

  void _initializeSpeech() async {
    _speech = stt.SpeechToText();
    await _speech.initialize(
      onStatus: (status) {
        if (status == 'notListening' && _isListening && mounted) {
          _stopListeningAndProcess();
        }
      },
      onError: (error) {
        if (mounted && _isListening) {
          _stopListening();
          _showSnackBar("Microphone error. Try again.", Colors.orange);
        }
      },
    );
  }

  Future<void> _loadVoiceSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _selectedVoice = prefs.getString('voice_gender') ?? 'Female';
        _speechRate = prefs.getDouble('speech_rate') ?? 0.5;
        _speechPitch = prefs.getDouble('speech_pitch') ?? 1.0;
      });
    } catch (e) {
      // Silent fail
    }
  }

  // Only start mic when button is clicked
  void _startMic() {
    if (_isProcessing) {
      _showSnackBar("Please wait...", Colors.orange);
      return;
    }
    _startMicrophone();
  }
  
  Future<void> _startMicrophone() async {
    bool available = await _speech.initialize();
    
    if (available && mounted) {
      setState(() {
        _isListening = true;
        _recognizedText = "";
        _textController.clear();
      });
      
      _speech.listen(
        onResult: (result) {
          setState(() {
            _recognizedText = result.recognizedWords;
            _textController.text = _recognizedText;
          });
        },
        listenFor: const Duration(seconds: 10),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        localeId: "en_US",
        onDevice: true,
      );
    } else {
      _showSnackBar('Speech recognition not available', Colors.red);
    }
  }
  
  void _stopListening() {
    if (_isListening) {
      _speech.stop();
      setState(() {
        _isListening = false;
      });
    }
  }
  
  void _stopListeningAndProcess() {
    if (!_isListening) return;
    
    _speech.stop();
    setState(() {
      _isListening = false;
    });
    
    if (_recognizedText.isNotEmpty && !_isProcessing) {
      _sendMessageToAPI(_recognizedText);
    } else if (_recognizedText.isEmpty && mounted && !_isProcessing) {
      _showSnackBar("No speech detected. Try again.", Colors.orange);
    }
  }

  Future<void> _sendMessageToAPI(String text) async {
    if (text.isEmpty) return;
    
    _addUserMessage(text);
    setState(() {
      _isProcessing = true;
      _recognizedText = "";
      _textController.clear();
    });
    
    // Close keyboard immediately
    FocusScope.of(context).unfocus();
    
    try {
      final token = await _secureStorage.read(key: "access_token");
      
      if (token == null) {
        setState(() => _isProcessing = false);
        _showSnackBar('Please login again', Colors.red);
        Navigator.pushReplacementNamed(context, '/login');
        return;
      }
      
      // Get recent messages for context (last 6 for speed)
      final recentMessages = _messages.length > 10 
          ? _messages.sublist(_messages.length - 10) 
          : _messages.toList();
      final history = [];
      for (int i = 0; i < recentMessages.length - 1; i += 2) {
        if (i + 1 < recentMessages.length) {
          history.add({
            'user': recentMessages[i].text,
            'assistant': recentMessages[i + 1].text,
          });
        }
      }
      
      final response = await http.post(
        Uri.parse('https://okullo.pythonanywhere.com/api/voice/chat/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'message': text,
          'history': history,
          'voice_gender': _selectedVoice,
          'speech_rate': _speechRate,
          'speech_pitch': _speechPitch,
        }),
      ).timeout(const Duration(seconds: 10));
      
      if (response.statusCode == 200 && mounted) {
        final data = json.decode(response.body);
        final aiResponse = data['response'] ?? "Got it! What else? 😊";
        
        _addBotMessage(aiResponse);
        _failedRequests = 0;
        _retryCount = 0;
        
      } else if (response.statusCode == 401 && mounted) {
        _showSnackBar('Session expired. Please login again.', Colors.red);
        Navigator.pushReplacementNamed(context, '/login');
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
      
    } catch (e) {
      print("API Error: $e");
      _failedRequests++;
      
      if (_retryCount < maxRetries && mounted) {
        _retryCount++;
        await Future.delayed(const Duration(milliseconds: 500));
        await _sendMessageToAPI(text);
      } else if (mounted) {
        setState(() => _hasConnection = false);
        _addBotMessage("📡 Connection issue. Please check your internet.");
        _showSnackBar('Connection issue. Tap retry.', Colors.orange);
        _retryCount = 0;
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  void _addUserMessage(String text) {
    setState(() {
      _messages.add(ChatMessage(
        text: text,
        isUser: true,
        timestamp: DateTime.now(),
      ));
    });
    _scrollToBottom();
  }

  void _addBotMessage(String text) {
    setState(() {
      _messages.add(ChatMessage(
        text: text,
        isUser: false,
        timestamp: DateTime.now(),
      ));
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 50), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _clearChat() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Chat'),
        content: const Text('Clear all conversation history?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _messages.clear();
                _addBotMessage("Chat cleared! 👋 Ready to chat?");
              });
              Navigator.pop(context);
            },
            child: const Text('Clear', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showSnackBar(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 13)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;
    final bool hasText = _textController.text.trim().isNotEmpty;
    
    return Scaffold(
      drawer: const GlobalDrawer(),
      backgroundColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Text(
          "Voice Assistant",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        actions: [
          if (!_hasConnection)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                "Offline",
                style: TextStyle(fontSize: 10, color: Colors.white),
              ),
            ),
          if (_messages.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 22),
              onPressed: _clearChat,
              tooltip: 'Clear chat',
            ),
        ],
      ),
      body: Column(
        children: [
          // Chat Messages - Fast scrolling
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.mic,
                          size: 64,
                          color: isDarkMode ? Colors.grey.shade700 : Colors.grey.shade400,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          "Tap the microphone to start",
                          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Speak clearly and I'll respond",
                          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      return _buildChatBubble(message, isDarkMode);
                    },
                  ),
          ),
          
          // Quick Input Row - Minimal UI
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 5,
                ),
              ],
            ),
            child: Row(
              children: [
                // Text field for manual input
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: isDarkMode ? const Color(0xFF2C2C2C) : const Color(0xFFF0F0F0),
                      borderRadius: BorderRadius.circular(25),
                    ),
                    child: TextField(
                      controller: _textController,
                      enabled: !_isProcessing,
                      style: GoogleFonts.poppins(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: _isProcessing ? "Thinking..." : "Type or tap mic...",
                        hintStyle: GoogleFonts.poppins(
                          fontSize: 13,
                          color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade400,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                      onSubmitted: (text) {
                        if (text.trim().isNotEmpty && !_isProcessing) {
                          _sendMessageToAPI(text.trim());
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                
                // Send button (shows when typing)
                if (hasText && !_isProcessing)
                  _buildMicButton(
                    icon: Icons.send_rounded,
                    color: const Color(0xFF5DADE2),
                    onPressed: () {
                      if (_textController.text.trim().isNotEmpty) {
                        _sendMessageToAPI(_textController.text.trim());
                      }
                    },
                  ),
                
                // Microphone button (main feature - only shows when not typing)
                if (!hasText || _isProcessing)
                  _buildMicButton(
                    icon: _isListening ? Icons.stop : Icons.mic,
                    color: _isListening ? Colors.red : const Color(0xFF5DADE2),
                    onPressed: _isListening ? _stopListeningAndProcess : _startMic,
                    isListening: _isListening,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildMicButton({
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
    bool isListening = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        shape: BoxShape.circle,
      ),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, color: color, size: 28),
        splashRadius: 24,
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage message, bool isDarkMode) {
    final isUser = message.isUser;
    
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Column(
          crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: isUser
                    ? const LinearGradient(
                        colors: [Color(0xFF5DADE2), Color(0xFF3498DB)],
                      )
                    : LinearGradient(
                        colors: isDarkMode
                            ? [const Color(0xFF2C2C2C), const Color(0xFF1E1E1E)]
                            : [const Color(0xFFE8E8E8), const Color(0xFFF5F5F5)],
                      ),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 0),
                  bottomRight: Radius.circular(isUser ? 0 : 18),
                ),
              ),
              child: Text(
                message.text,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: isUser ? Colors.white : (isDarkMode ? Colors.white : Colors.black87),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  
  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
  });
}