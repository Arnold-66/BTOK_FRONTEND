// Updated SettingsPage - With Delete Account Feature
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;  // ← ADDED
import 'package:flutter_secure_storage/flutter_secure_storage.dart';  // ← ADDED
import '../services/api_service.dart';
import '../services/authservice.dart';
import 'widgets/global_drawer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/theme_provider.dart';
import 'dart:convert';
import 'dart:async';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Map<String, dynamic>? user;
  bool isLoading = true;
  bool isOffline = false;
  String? errorMessage;
  
  // Settings state
  String signingFormat = "ASL";
  String animationSpeed = "Normal";
  bool notificationsEnabled = true;
  bool offlineMode = false;
  
  // Voice settings
  String voiceGender = "Female";
  double speechRate = 0.5;
  double speechPitch = 1.0;
  
  // Delete account variables
  final FlutterSecureStorage _storage = const FlutterSecureStorage();  // ← ADDED
  String _confirmationText = "";  // ← ADDED

  @override
  void initState() {
    super.initState();
    _initializeData();
  }

  Future<void> _initializeData() async {
    // Add timeout to prevent infinite loading
    try {
      // First, try to load cached user data immediately
      await _loadCachedUserData().timeout(
        Duration(seconds: 3),
        onTimeout: () => print("Cache load timeout"),
      );
      
      // Load settings (fast)
      await loadSettings();
      
      // Then try to refresh profile in background (don't wait for it)
      _refreshProfileInBackground();
    } catch (e) {
      print("Initialization error: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
          isOffline = true;
          errorMessage = "Failed to load settings";
        });
      }
    }
  }
  
  Future<void> _loadCachedUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedUser = prefs.getString('cached_user');
      if (cachedUser != null && mounted) {
        setState(() {
          user = jsonDecode(cachedUser);
          isLoading = false;
        });
        print("✅ Loaded cached user data");
      }
    } catch (e) {
      print("Error loading cached user: $e");
    }
  }
  
  Future<void> _refreshProfileInBackground() async {
    try {
      final freshData = await ApiService.getProfile(forceRefresh: true).timeout(
        Duration(seconds: 5),
        onTimeout: () => throw TimeoutException("Timeout"),
      );
      if (mounted) {
        setState(() {
          user = freshData;
          isOffline = false;
          errorMessage = null;
          isLoading = false;
        });
        print("✅ Refreshed profile data");
      }
    } catch (e) {
      print("Background refresh failed: $e");
      if (mounted && user == null) {
        setState(() {
          isLoading = false;
          isOffline = true;
          errorMessage = "Unable to connect to server";
        });
      }
    }
  }

  Future<void> loadProfile() async {
    // This is now only called if no cached data exists
    try {
      final data = await ApiService.getProfile().timeout(
        Duration(seconds: 5),
        onTimeout: () => throw TimeoutException("Connection timeout"),
      );
      if (mounted) {
        setState(() {
          user = data;
          isLoading = false;
          isOffline = false;
          errorMessage = null;
        });
      }
    } catch (e) {
      print("Error loading profile: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
          isOffline = true;
          errorMessage = e.toString();
        });
      }
    }
  }

  Future<void> loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          signingFormat = prefs.getString('signing_format') ?? 'ASL';
          animationSpeed = prefs.getString('animation_speed') ?? 'Normal';
          notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
          offlineMode = prefs.getBool('offline_mode') ?? false;
          voiceGender = prefs.getString('voice_gender') ?? 'Female';
          speechRate = prefs.getDouble('speech_rate') ?? 0.5;
          speechPitch = prefs.getDouble('speech_pitch') ?? 1.0;
        });
      }
    } catch (e) {
      print("Error loading settings: $e");
    }
  }

  Future<void> saveSetting(String key, dynamic value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value is String) {
        await prefs.setString(key, value);
        if (key == 'voice_gender') {
          setState(() => voiceGender = value);
        }
      } else if (value is bool) {
        await prefs.setBool(key, value);
      } else if (value is double) {
        await prefs.setDouble(key, value);
        if (key == 'speech_rate') {
          setState(() => speechRate = value);
        } else if (key == 'speech_pitch') {
          setState(() => speechPitch = value);
        }
      }
      
      if (key == 'animation_speed') {
        print("Animation speed changed to: $value");
      }
    } catch (e) {
      print("Error saving setting: $e");
    }
  }

  static double getSpeedValue(String speedText) {
    switch (speedText) {
      case 'Slow':
        return 0.7;
      case 'Normal':
        return 1.0;
      case 'Fast':
        return 1.3;
      default:
        return 1.0;
    }
  }

  // ========== DELETE ACCOUNT METHODS ==========
  
  Future<void> _deleteAccount() async {
    final isDarkMode = Provider.of<ThemeProvider>(context, listen: false).isDarkMode;
    _confirmationText = "";  // Reset confirmation text
    
    // Show confirmation dialog with StatefulBuilder
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
            title: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 28),
                const SizedBox(width: 12),
                Text(
                  "Delete Account",
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Are you sure you want to permanently delete your account?",
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: isDarkMode ? Colors.grey.shade300 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "⚠️ This action is IRREVERSIBLE!",
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "• All your translations will be lost\n"
                        "• Your conversation history will be deleted\n"
                        "• Your profile and settings will be removed\n"
                        "• You will lose access to all your data",
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.red.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Type 'DELETE' to confirm:",
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (value) {
                    setDialogState(() {
                      _confirmationText = value;
                    });
                  },
                  style: GoogleFonts.poppins(
                    color: isDarkMode ? Colors.white : Colors.black87,
                  ),
                  decoration: InputDecoration(
                    hintText: "Enter DELETE",
                    hintStyle: GoogleFonts.poppins(
                      color: isDarkMode ? Colors.grey.shade600 : Colors.grey.shade400,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade300,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Colors.red, width: 2),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(
                  "Cancel",
                  style: GoogleFonts.poppins(
                    color: const Color(0xFF5DADE2),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: _confirmationText == "DELETE" ? () => Navigator.pop(context, true) : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                  disabledBackgroundColor: Colors.red.shade200,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  "Delete Permanently",
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    
    if (shouldDelete == true) {
      await _performAccountDeletion();
    }
  }

  Future<void> _performAccountDeletion() async {
    setState(() => isLoading = true);
    
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token == null) {
        _showSnackBar("Please login again", Colors.red);
        return;
      }
      
      final response = await http.delete(
        Uri.parse("https://okullo.pythonanywhere.com/api/delete-account/"),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        // Clear all local data
        await AuthService.logout();
        await ApiService.clearCache();
        
        // Clear shared preferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.clear();
        
        // Clear secure storage
        await _storage.delete(key: "access_token");
        
        if (mounted) {
          _showSnackBar("Account permanently deleted. We're sad to see you go! 👋", Colors.green);
          
          // Navigate to login page
          Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
        }
      } else {
        final data = jsonDecode(response.body);
        _showSnackBar(data['error'] ?? "Failed to delete account", Colors.red);
      }
    } catch (e) {
      print("Delete account error: $e");
      _showSnackBar("Network error. Please try again.", Colors.red);
    }
    
    setState(() => isLoading = false);
  }

  void _showSnackBar(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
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
          "Settings",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        centerTitle: false,
        actions: [
          if (isOffline && user != null)
            Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.wifi_off, size: 16, color: Colors.orange.shade800),
                  const SizedBox(width: 4),
                  Text(
                    "Offline",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.orange.shade800,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: _buildBody(isDarkMode, themeProvider),
    );
  }

  Widget _buildBody(bool isDarkMode, ThemeProvider themeProvider) {
    if (isLoading && user == null) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text("Loading settings..."),
          ],
        ),
      );
    }

    if (errorMessage != null && user == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off_outlined, size: 64, color: Colors.orange.shade300),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                "Unable to connect to server.\nPlease check your internet connection.",
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  isLoading = true;
                  errorMessage = null;
                });
                _initializeData();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF5DADE2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                "Retry",
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (isOffline && user != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            color: Colors.orange.shade100,
            child: Row(
              children: [
                Icon(Icons.wifi_off, size: 16, color: Colors.orange.shade800),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "You're offline. Showing cached data.",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.orange.shade800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                // Profile Section
                if (user != null)
                  Container(
                    color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF5DADE2), Color(0xFF3498DB)],
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: CircleAvatar(
                            radius: 35,
                            backgroundImage: user!['profile_picture'] != null && user!['profile_picture'].toString().isNotEmpty
                                ? NetworkImage(user!['profile_picture'])
                                : null,
                            child: user!['profile_picture'] == null || user!['profile_picture'].toString().isEmpty
                                ? Icon(Icons.person, size: 35, color: Colors.grey.shade400)
                                : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "${user!['first_name'] ?? ''} ${user!['last_name'] ?? ''}",
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: isDarkMode ? Colors.white : Colors.black87,
                                ),
                              ),
                              Text(
                                user!['email'] ?? "",
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pushNamed(context, '/profile'),
                          icon: Icon(Icons.arrow_forward_ios, size: 18, 
                            color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                
                const SizedBox(height: 12),
                
                // Appearance Section
                _buildSectionHeader("Appearance", Icons.palette_outlined, isDarkMode),
                _buildSettingsCard([
                  SettingsItem(
                    icon: Icons.dark_mode_outlined,
                    title: "Dark Mode",
                    trailing: Switch(
                      value: isDarkMode,
                      onChanged: (value) {
                        themeProvider.toggleTheme();
                        saveSetting('dark_mode', value);
                      },
                      activeColor: const Color(0xFF5DADE2),
                    ),
                  ),
                ], isDarkMode),
                
                const SizedBox(height: 12),

                // Voice Settings Section
                _buildSectionHeader("Voice Settings", Icons.record_voice_over, isDarkMode),
                _buildSettingsCard([
                  SettingsItem(
                    icon: Icons.man,
                    title: "Voice Gender",
                    subtitle: "Select voice type for text-to-speech",
                    trailing: DropdownButton<String>(
                      value: voiceGender,
                      underline: const SizedBox(),
                      dropdownColor: isDarkMode ? const Color(0xFF2C2C2C) : Colors.white,
                      style: TextStyle(
                        color: isDarkMode ? Colors.white : Colors.black87,
                        fontSize: 14,
                      ),
                      items: ['Male', 'Female'].map((gender) {
                        return DropdownMenuItem(
                          value: gender,
                          child: Text(gender,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          saveSetting('voice_gender', value);
                        }
                      },
                    ),
                  ),
                  SettingsItem(
                    icon: Icons.speed,
                    title: "Speech Rate",
                    subtitle: "How fast the voice speaks",
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.slow_motion_video, size: 20, color: const Color(0xFF5DADE2)),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 120,
                          child: Slider(
                            value: speechRate,
                            min: 0.3,
                            max: 1.5,
                            divisions: 12,
                            onChanged: (value) {
                              saveSetting('speech_rate', value);
                            },
                            activeColor: const Color(0xFF5DADE2),
                          ),
                        ),
                        Icon(Icons.fast_forward, size: 20, color: const Color(0xFF5DADE2)),
                      ],
                    ),
                  ),
                  SettingsItem(
                    icon: Icons.tune,
                    title: "Speech Pitch",
                    subtitle: "Voice pitch adjustment",
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.music_note, size: 20, color: const Color(0xFF5DADE2)),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 120,
                          child: Slider(
                            value: speechPitch,
                            min: 0.5,
                            max: 2.0,
                            divisions: 15,
                            onChanged: (value) {
                              saveSetting('speech_pitch', value);
                            },
                            activeColor: const Color(0xFF5DADE2),
                          ),
                        ),
                        Icon(Icons.music_note, size: 20, color: const Color(0xFF5DADE2)),
                      ],
                    ),
                  ),
                ], isDarkMode),
                
                // Translation Settings
                _buildSectionHeader("Translation", Icons.translate_outlined, isDarkMode),
                _buildSettingsCard([
                  SettingsItem(
                    icon: Icons.format_list_bulleted,
                    title: "Signing Format",
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF5DADE2).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        signingFormat,
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF5DADE2),
                        ),
                      ),
                    ),
                  ),
                  SettingsItem(
                    icon: Icons.speed_outlined,
                    title: "Animation Speed",
                    subtitle: _getSpeedDescription(animationSpeed),
                    trailing: DropdownButton<String>(
                      value: animationSpeed,
                      underline: const SizedBox(),
                      dropdownColor: isDarkMode ? const Color(0xFF2C2C2C) : Colors.white,
                      style: TextStyle(
                        color: isDarkMode ? Colors.white : Colors.black87,
                        fontSize: 14,
                      ),
                      items: ['Slow', 'Normal', 'Fast'].map((speed) {
                        return DropdownMenuItem(
                          value: speed,
                          child: Text(speed,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => animationSpeed = value);
                          saveSetting('animation_speed', value);
                        }
                      },
                    ),
                  ),
                ], isDarkMode),
                
                const SizedBox(height: 12),
                
                // Notifications
                _buildSectionHeader("Notifications", Icons.notifications_outlined, isDarkMode),
                _buildSettingsCard([
                  SettingsItem(
                    icon: Icons.notifications_active_outlined,
                    title: "Push Notifications",
                    trailing: Switch(
                      value: notificationsEnabled,
                      onChanged: (value) {
                        setState(() => notificationsEnabled = value);
                        saveSetting('notifications_enabled', value);
                      },
                      activeColor: const Color(0xFF5DADE2),
                    ),
                  ),
                ], isDarkMode),
                
                const SizedBox(height: 12),
                
                // Offline Mode
                _buildSectionHeader("Offline", Icons.cloud_off_outlined, isDarkMode),
                _buildSettingsCard([
                  SettingsItem(
                    icon: Icons.offline_bolt_outlined,
                    title: "Offline Mode",
                    subtitle: "Save translations for offline use",
                    trailing: Switch(
                      value: offlineMode,
                      onChanged: (value) {
                        setState(() => offlineMode = value);
                        saveSetting('offline_mode', value);
                      },
                      activeColor: const Color(0xFF5DADE2),
                    ),
                  ),
                ], isDarkMode),
                
                const SizedBox(height: 12),
                
                // About
                _buildSectionHeader("About", Icons.info_outline, isDarkMode),
                _buildSettingsCard([
                  SettingsItem(
                    icon: Icons.info_outline,
                    title: "App Version",
                    trailing: Text(
                      "1.0.0",
                      style: GoogleFonts.poppins(
                        color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                      ),
                    ),
                    onTap: () {},
                  ),
                  SettingsItem(
                    icon: Icons.description_outlined,
                    title: "Terms of Service",
                    onTap: () => _showTermsDialog(isDarkMode),
                  ),
                  SettingsItem(
                    icon: Icons.privacy_tip_outlined,
                    title: "Privacy Policy",
                    onTap: () => _showPrivacyDialog(isDarkMode),
                  ),
                ], isDarkMode),
                
                const SizedBox(height: 12),

                // Danger Zone Section
                _buildSectionHeader("Danger Zone", Icons.warning_amber_rounded, isDarkMode),
                _buildSettingsCard([
                  SettingsItem(
                    icon: Icons.delete_forever,
                    title: "Delete Account",
                    subtitle: "Permanently delete your account and all data",
                    onTap: _deleteAccount,
                  ),
                ], isDarkMode),
                
                // Logout Button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: InkWell(
                    onTap: () async {
                      await AuthService.logout();
                      await ApiService.clearCache();
                      if (context.mounted) {
                        Navigator.pushReplacementNamed(context, '/login');
                      }
                    },
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: isDarkMode ? Colors.red.shade900.withOpacity(0.2) : Colors.red.shade50,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: isDarkMode ? Colors.red.shade800 : Colors.red.shade200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.logout_rounded, color: isDarkMode ? Colors.red.shade400 : Colors.red.shade700, size: 22),
                          const SizedBox(width: 12),
                          Text(
                            "Log Out",
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isDarkMode ? Colors.red.shade400 : Colors.red.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _getSpeedDescription(String speed) {
    switch (speed) {
      case 'Slow':
        return '0.7x - Slower, each sign fully completes';
      case 'Normal':
        return '1.0x - Balanced speed, signs complete properly';
      case 'Fast':
        return '1.3x - Faster but still ensures sign completion';
      default:
        return '';
    }
  }

  Widget _buildSectionHeader(String title, IconData icon, bool isDarkMode) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: const Color(0xFF5DADE2)),
          const SizedBox(width: 12),
          Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDarkMode ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard(List<SettingsItem> items, bool isDarkMode) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: isDarkMode ? Colors.black12 : Colors.grey.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: items.asMap().entries.map((entry) {
          final index = entry.key;
          final item = entry.value;
          return Column(
            children: [
              if (index > 0)
                Divider(height: 1, thickness: 1, 
                  color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade100),
              ListTile(
                leading: Icon(item.icon, color: const Color(0xFF5DADE2), size: 24),
                title: Text(
                  item.title,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: isDarkMode ? Colors.white : Colors.black87,
                  ),
                ),
                subtitle: item.subtitle != null
                    ? Text(
                        item.subtitle!,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                        ),
                      )
                    : null,
                trailing: item.trailing,
                onTap: item.onTap,
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  void _showTermsDialog(bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        title: Text("Terms of Service", 
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          "Terms and conditions would go here.",
          style: GoogleFonts.poppins(
            color: isDarkMode ? Colors.grey.shade300 : Colors.black87,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Close", 
              style: TextStyle(color: const Color(0xFF5DADE2))),
          ),
        ],
      ),
    );
  }

  void _showPrivacyDialog(bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        title: Text("Privacy Policy", 
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          "Privacy policy would go here.",
          style: GoogleFonts.poppins(
            color: isDarkMode ? Colors.grey.shade300 : Colors.black87,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Close", 
              style: TextStyle(color: const Color(0xFF5DADE2))),
          ),
        ],
      ),
    );
  }
}

class SettingsItem {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  SettingsItem({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
}