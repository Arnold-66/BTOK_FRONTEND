import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import 'widgets/global_drawer.dart';
import 'utils/tts_helper.dart';

class SignDetectionPage extends StatefulWidget {
  const SignDetectionPage({super.key});

  @override
  State<SignDetectionPage> createState() => _SignDetectionPageState();
}

class _SignDetectionPageState extends State<SignDetectionPage> {
  static const _controlChannel = MethodChannel('com.example.btok/sign_control');
  static const _signStream = EventChannel('com.example.btok/sign_stream');
  static const _cameraViewType = 'com.example.btok/camera_preview';

  bool _permissionGranted = false;
  bool _isFrontCamera = true;

  StreamSubscription? _signSubscription;
  String _sentence = '';
  Uint8List? _skeletonBytes;
  String _currentSymbol = '';
  bool _isSpeaking = false;
  final FlutterTts _flutterTts = FlutterTts();

  @override
  void initState() {
    super.initState();
    _flutterTts.setCompletionHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _requestPermissionAndStart();
  }

  Future<void> _requestPermissionAndStart() async {
    final status = await Permission.camera.request();
    if (!mounted) return;
    setState(() => _permissionGranted = status.isGranted);
    if (status.isGranted) {
      await _startSignRecognition();
    }
  }

  Future<void> _startSignRecognition() async {
    try {
      await _controlChannel.invokeMethod('start');
      _signSubscription = _signStream.receiveBroadcastStream().listen(_onSignEvent);
    } catch (e) {
      debugPrint("Error starting sign recognition: $e");
    }
  }

  Future<void> _stopSignRecognition() async {
    await _signSubscription?.cancel();
    _signSubscription = null;
    try {
      await _controlChannel.invokeMethod('stop');
    } catch (e) {
      debugPrint("Error stopping sign recognition: $e");
    }
  }

  Future<void> _switchCamera() async {
    setState(() => _isFrontCamera = !_isFrontCamera);
    try {
      await _controlChannel.invokeMethod('switchCamera', {
        'lens': _isFrontCamera ? 'front' : 'back',
      });
    } catch (e) {
      debugPrint("Error switching camera: $e");
    }
  }

  void _onSignEvent(dynamic event) {
    if (!mounted) return;
    final map = Map<String, dynamic>.from(event as Map);
    final type = map['type'] as String?;
    switch (type) {
      case 'letter':
        setState(() => _sentence += (map['value'] as String? ?? ''));
        break;
      case 'backspace':
        setState(() {
          if (_sentence.isNotEmpty) {
            _sentence = _sentence.substring(0, _sentence.length - 1);
          }
        });
        break;
      case 'skeleton':
        setState(() {
          _skeletonBytes = map['bytes'] as Uint8List?;
          _currentSymbol = map['symbol'] as String? ?? '';
        });
        break;
    }
  }

  String _displaySymbol() {
    switch (_currentSymbol) {
      case '':
        return '–';
      case ' ':
        return '␣';
      case 'next':
        return '→';
      case 'Backspace':
        return '⌫';
      default:
        return _currentSymbol;
    }
  }

  Future<void> _speakSentence() async {
    if (_sentence.trim().isEmpty) return;
    await applySavedVoiceSettings(_flutterTts);
    setState(() => _isSpeaking = true);
    await _flutterTts.speak(_sentence);
  }

  void _clearSentence() {
    setState(() => _sentence = '');
  }

  @override
  void dispose() {
    _stopSignRecognition();
    _flutterTts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;
    const accent = Color(0xFF5DADE2);

    return Scaffold(
      drawer: const GlobalDrawer(),
      backgroundColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Text(
          "Live Sign Detection",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        actions: [
          IconButton(
            onPressed: _permissionGranted ? _switchCamera : null,
            icon: const Icon(Icons.cameraswitch_outlined),
            tooltip: 'Switch camera',
          ),
        ],
      ),
      body: SafeArea(
        // Single-screen layout: camera fills the available space, the skeleton
        // and current sign float over it, and the text card sits below.
        // Nothing scrolls, so everything is always visible while signing.
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Camera preview (or permission placeholder)
                      _permissionGranted
                          ? const AndroidView(viewType: _cameraViewType)
                          : Container(
                              color: isDarkMode ? Colors.grey.shade900 : Colors.grey.shade300,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.camera_alt,
                                      size: 64,
                                      color: isDarkMode ? Colors.grey.shade600 : Colors.grey.shade500,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      "Waiting for camera permission…",
                                      style: GoogleFonts.poppins(
                                        color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                      // Skeleton tracing: picture-in-picture, top-right
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Container(
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: accent, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _skeletonBytes != null
                              ? Image.memory(
                                  _skeletonBytes!,
                                  gaplessPlayback: true,
                                  fit: BoxFit.contain,
                                )
                              : Icon(
                                  Icons.back_hand_outlined,
                                  size: 36,
                                  color: Colors.grey.shade400,
                                ),
                        ),
                      ),

                      // Current sign: floating pill, bottom-left
                      Positioned(
                        left: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: accent.withOpacity(0.92),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "Sign",
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _displaySymbol(),
                                style: GoogleFonts.poppins(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Recognized text + actions
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                decoration: BoxDecoration(
                  color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            "Recognized text",
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _isSpeaking ? null : _speakSentence,
                          icon: const Icon(Icons.volume_up),
                          color: accent,
                          tooltip: 'Speak',
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          onPressed: _clearSentence,
                          icon: const Icon(Icons.delete_outline),
                          color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                          tooltip: 'Clear',
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Fixed-height, auto-scrolls to keep the newest letters visible.
                    SizedBox(
                      height: 56,
                      width: double.infinity,
                      child: SingleChildScrollView(
                        reverse: true,
                        child: Text(
                          _sentence.isEmpty
                              ? "Hold a sign steadily in front of the camera…"
                              : _sentence,
                          style: GoogleFonts.poppins(
                            fontSize: 17,
                            height: 1.4,
                            letterSpacing: 0.5,
                            color: _sentence.isEmpty
                                ? (isDarkMode ? Colors.grey.shade600 : Colors.grey.shade500)
                                : (isDarkMode ? Colors.white : Colors.black87),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
