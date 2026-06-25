import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/theme_provider.dart';
import 'widgets/global_drawer.dart';

class TextToSpeechPage extends StatefulWidget {
  const TextToSpeechPage({super.key});

  @override
  State<TextToSpeechPage> createState() => _TextToSpeechPageState();
}

class _TextToSpeechPageState extends State<TextToSpeechPage> {
  late FlutterTts _flutterTts;
  
  bool _isSpeaking = false;
  String _textToSpeak = "";
  
  // Voice settings (will be loaded from SharedPreferences)
  String _voiceGender = "Female";
  double _speechRate = 0.5;
  double _speechPitch = 1.0;
  
  // Voice wave animation
  Timer? _waveTimer;
  List<double> _waveBars = List.generate(20, (index) => 0.0);
  
  @override
  void initState() {
    super.initState();
    _loadVoiceSettings();
    _initializeTTS();
  }

  @override
  void dispose() {
    _waveTimer?.cancel();
    _flutterTts.stop();
    super.dispose();
  }

  // Load voice settings from SharedPreferences (same as SettingsPage)
  Future<void> _loadVoiceSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _voiceGender = prefs.getString('voice_gender') ?? 'Female';
        _speechRate = prefs.getDouble('speech_rate') ?? 0.5;
        _speechPitch = prefs.getDouble('speech_pitch') ?? 1.0;
      });
      print("📢 Loaded voice settings: Gender=$_voiceGender, Rate=$_speechRate, Pitch=$_speechPitch");
      
      // Apply settings to TTS engine
      await _updateTTSProperties();
    } catch (e) {
      print("Error loading voice settings: $e");
    }
  }

  // Listen for settings changes when page is resumed
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reload settings when returning to this page (in case user changed them)
    _loadVoiceSettings();
  }

  void _startWaveAnimation() {
    _waveTimer?.cancel();
    _waveTimer = Timer.periodic(Duration(milliseconds: 100), (timer) {
      if (_isSpeaking && mounted) {
        setState(() {
          for (int i = 0; i < _waveBars.length; i++) {
            _waveBars[i] = 0.3 + (DateTime.now().millisecondsSinceEpoch % 500) / 500 * 0.7 * (1 - (i / _waveBars.length));
          }
        });
      } else if (mounted) {
        setState(() {
          for (int i = 0; i < _waveBars.length; i++) {
            _waveBars[i] = 0.0;
          }
        });
      }
    });
  }

  void _initializeTTS() async {
    _flutterTts = FlutterTts();
    await _flutterTts.setLanguage("en-US");
    
    // Apply saved settings
    await _updateTTSProperties();
    
    _flutterTts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
        });
      }
    });
    
    _flutterTts.setErrorHandler((msg) {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
        });
        _showSnackBar("Error: $msg", Colors.red);
      }
    });
  }

  // Update TTS properties with current settings
  Future<void> _updateTTSProperties() async {
    await _flutterTts.setSpeechRate(_speechRate);
    await _flutterTts.setPitch(_speechPitch);
    
    // Set voice based on gender preference
    if (_voiceGender == "Male") {
      // Try to set male voice
      await _flutterTts.setVoice({"name": "en-us-x-tpd-network", "locale": "en-US"});
    } else {
      // Try to set female voice
      await _flutterTts.setVoice({"name": "en-us-x-sfg-network", "locale": "en-US"});
    }
    
    print("🎤 TTS Updated: Gender=${_voiceGender}, Rate=${_speechRate}, Pitch=${_speechPitch}");
  }

  Future<void> _speakText() async {
    if (_textToSpeak.trim().isEmpty) {
      _showSnackBar('Please enter some text to speak', Colors.orange);
      return;
    }
    
    // Reload latest settings before speaking (in case user changed them)
    await _loadVoiceSettings();
    
    // Stop if currently speaking
    if (_isSpeaking) {
      await _flutterTts.stop();
      setState(() {
        _isSpeaking = false;
      });
      return;
    }
    
    setState(() {
      _isSpeaking = true;
    });
    _startWaveAnimation();
    
    await _flutterTts.speak(_textToSpeak);
  }

  void _clearText() {
    setState(() {
      _textToSpeak = "";
    });
  }

  void _showSnackBar(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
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
        title: Text(
          "Text to Speech",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        centerTitle: false,
        actions: [
          // Settings indicator - shows current voice settings
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF5DADE2).withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _voiceGender == "Male" ? Icons.man : Icons.woman,
                  size: 16,
                  color: const Color(0xFF5DADE2),
                ),
                const SizedBox(width: 4),
                Text(
                  _voiceGender,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: const Color(0xFF5DADE2),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Wave Animation / Voice Visualizer
            Container(
              width: double.infinity,
              height: 200,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _isSpeaking
                      ? [Colors.green.shade400, Colors.green.shade600]
                      : [const Color(0xFF5DADE2), const Color(0xFF3498DB)],
                ),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Wave bars
                  SizedBox(
                    height: 80,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: List.generate(_waveBars.length, (index) {
                        return Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            height: _waveBars[index] * 60,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.8),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 30),
                  Text(
                    _isSpeaking ? "🔊 Speaking..." : "🎤 Ready to Speak",
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_isSpeaking)
                    Text(
                      "Tap the button to stop",
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Text Input Section
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.text_fields, color: const Color(0xFF5DADE2)),
                      const SizedBox(width: 10),
                      Text(
                        "Enter Text",
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDarkMode ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    onChanged: (value) => setState(() => _textToSpeak = value),
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      color: isDarkMode ? Colors.white : Colors.black87,
                    ),
                    maxLines: 6,
                    minLines: 3,
                    decoration: InputDecoration(
                      hintText: "Type or paste your text here...\n\nThe app will read this text aloud.",
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 14,
                        color: isDarkMode ? Colors.grey.shade600 : Colors.grey.shade400,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: BorderSide(
                          color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade300,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: BorderSide(
                          color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade300,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: const BorderSide(color: Color(0xFF5DADE2), width: 2),
                      ),
                      contentPadding: const EdgeInsets.all(15),
                    ),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _speakText,
                          icon: Icon(_isSpeaking ? Icons.stop : Icons.play_arrow),
                          label: Text(_isSpeaking ? "Stop" : "Speak"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _isSpeaking ? Colors.orange : const Color(0xFF5DADE2),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _clearText,
                          icon: const Icon(Icons.clear),
                          label: const Text("Clear"),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDarkMode ? Colors.white : Colors.black87,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            side: BorderSide(
                              color: isDarkMode ? Colors.grey.shade700 : Colors.grey.shade300,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 20),
            
            // Info card with current voice settings
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: (const Color(0xFF5DADE2)).withOpacity(0.1),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: const Color(0xFF5DADE2)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          "Type any text above and press 'Speak' to hear it read aloud.",
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: isDarkMode ? Colors.white70 : Colors.black54,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Current voice settings display
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildSettingChip(
                          icon: _voiceGender == "Male" ? Icons.man : Icons.woman,
                          label: _voiceGender,
                          color: const Color(0xFF5DADE2),
                        ),
                        _buildSettingChip(
                          icon: Icons.speed,
                          label: "${(_speechRate * 100).toInt()}%",
                          color: const Color(0xFF5DADE2),
                        ),
                        _buildSettingChip(
                          icon: Icons.tune,
                          label: "${(_speechPitch * 50 + 50).toInt()}%",
                          color: const Color(0xFF5DADE2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Change these in Settings → Voice Settings",
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}