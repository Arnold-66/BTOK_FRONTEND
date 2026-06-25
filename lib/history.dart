import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class SigningHistoryPage extends StatefulWidget {
  const SigningHistoryPage({super.key});

  @override
  State<SigningHistoryPage> createState() => _SigningHistoryPageState();
}

class _SigningHistoryPageState extends State<SigningHistoryPage> {
  List<Map<String, dynamic>> history = [];
  bool isLoading = true;
  bool hasError = false;
  String errorMessage = '';
  String? selectedFilter = 'all';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  void initState() {
    super.initState();
    loadCombinedHistory();
  }

  Future<void> loadCombinedHistory() async {
    setState(() {
      isLoading = true;
      hasError = false;
      errorMessage = '';
    });
    
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token == null) {
        setState(() {
          hasError = true;
          errorMessage = 'Please login to view history';
          isLoading = false;
        });
        return;
      }
      
      // Load combined history from API
      final response = await http.get(
        Uri.parse("https://okullo.pythonanywhere.com/api/history/combined/"),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ).timeout(Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['history'] != null) {
          setState(() {
            history = List<Map<String, dynamic>>.from(data['history']);
            isLoading = false;
            hasError = false;
          });
          return;
        } else {
          throw Exception(data['error'] ?? 'Failed to load history');
        }
      } else if (response.statusCode == 401) {
        setState(() {
          hasError = true;
          errorMessage = 'Session expired. Please login again.';
          isLoading = false;
        });
        return;
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      print("Error loading combined history: $e");
      
      // Try local storage as fallback
      final localSuccess = await loadLocalHistory();
      
      if (!localSuccess) {
        setState(() {
          hasError = true;
          errorMessage = 'Unable to load history. Please check your internet connection.';
          isLoading = false;
        });
      }
    }
  }

  Future<bool> loadLocalHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final signingHistoryData = prefs.getString('signing_history');
      final voiceHistoryData = prefs.getString('voice_history');
      
      List<Map<String, dynamic>> combined = [];
      
      if (signingHistoryData != null) {
        final signingHistory = List<Map<String, dynamic>>.from(jsonDecode(signingHistoryData));
        for (var item in signingHistory) {
          combined.add({
            ...item,
            'type': 'signing',
          });
        }
      }
      
      if (voiceHistoryData != null) {
        final voiceHistory = List<Map<String, dynamic>>.from(jsonDecode(voiceHistoryData));
        for (var item in voiceHistory) {
          combined.add({
            ...item,
            'type': 'voice',
          });
        }
      }
      
      combined.sort((a, b) => (b['timestamp'] ?? '').compareTo(a['timestamp'] ?? ''));
      
      setState(() {
        history = combined;
        isLoading = false;
        if (combined.isEmpty) {
          hasError = false; // Empty is not an error
        }
      });
      
      return true;
    } catch (e) {
      print("Error loading local history: $e");
      return false;
    }
  }

  Future<void> deleteHistoryItem(String itemType, int itemId) async {
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token != null) {
        final response = await http.delete(
          Uri.parse("https://okullo.pythonanywhere.com/api/history/delete/$itemType/$itemId/"),
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(Duration(seconds: 5));
        
        if (response.statusCode == 200) {
          setState(() {
            history.removeWhere((item) => item['type'] == itemType && item['id'] == itemId);
          });
          
          _showSnackBar('Item deleted successfully', Colors.green);
          return;
        }
      }
    } catch (e) {
      print("Error deleting item: $e");
    }
    
    // Fallback: just remove from local list
    setState(() {
      history.removeWhere((item) => item['type'] == itemType && item['id'] == itemId);
    });
    
    await _updateLocalStorage();
    _showSnackBar('Item deleted locally', Colors.orange);
  }

  Future<void> clearAllHistory() async {
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token != null) {
        final response = await http.delete(
          Uri.parse("https://okullo.pythonanywhere.com/api/history/clear-all/"),
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(Duration(seconds: 5));
        
        if (response.statusCode == 200) {
          setState(() {
            history.clear();
          });
          _showSnackBar('All history cleared', Colors.green);
          return;
        }
      }
    } catch (e) {
      print("Error clearing history: $e");
    }
    
    setState(() {
      history.clear();
    });
    
    await _clearLocalStorage();
    _showSnackBar('All history cleared locally', Colors.orange);
  }

  Future<void> _updateLocalStorage() async {
    final prefs = await SharedPreferences.getInstance();
    
    final signingHistory = history.where((item) => item['type'] == 'signing').toList();
    final voiceHistory = history.where((item) => item['type'] == 'voice').toList();
    
    final signingWithoutType = signingHistory.map((item) {
      final newItem = Map.from(item);
      newItem.remove('type');
      return newItem;
    }).toList();
    
    final voiceWithoutType = voiceHistory.map((item) {
      final newItem = Map.from(item);
      newItem.remove('type');
      return newItem;
    }).toList();
    
    await prefs.setString('signing_history', jsonEncode(signingWithoutType));
    await prefs.setString('voice_history', jsonEncode(voiceWithoutType));
  }

  Future<void> _clearLocalStorage() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('signing_history');
    await prefs.remove('voice_history');
  }

  List<Map<String, dynamic>> get filteredHistory {
    if (selectedFilter == 'all') return history;
    return history.where((item) => item['type'] == selectedFilter).toList();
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
      backgroundColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Text(
          "History",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        actions: [
          if (history.isNotEmpty)
            PopupMenuButton<String>(
              icon: Icon(Icons.filter_list),
              onSelected: (value) {
                setState(() {
                  selectedFilter = value;
                });
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'all',
                  child: Row(
                    children: [
                      Icon(Icons.list, size: 20),
                      SizedBox(width: 10),
                      Text('All'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'signing',
                  child: Row(
                    children: [
                      Icon(Icons.gesture, size: 20, color: Color(0xFF5DADE2)),
                      SizedBox(width: 10),
                      Text('Signing'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'voice',
                  child: Row(
                    children: [
                      Icon(Icons.mic, size: 20, color: Colors.green),
                      SizedBox(width: 10),
                      Text('Voice'),
                    ],
                  ),
                ),
              ],
            ),
          if (history.isNotEmpty)
            IconButton(
              onPressed: () => _showClearDialog(isDarkMode),
              icon: Icon(Icons.delete_outline, color: Colors.red),
            ),
          IconButton(
            onPressed: loadCombinedHistory,
            icon: Icon(Icons.refresh, color: isDarkMode ? Colors.white70 : Colors.grey),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          if (history.isNotEmpty && selectedFilter != null)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDarkMode ? Color(0xFF1E1E1E) : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade300,
                      ),
                    ),
                    child: Text(
                      selectedFilter == 'all' ? 'All Items' : 
                      selectedFilter == 'signing' ? 'Signing History' : 'Voice Conversations',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Spacer(),
                  Text(
                    '${filteredHistory.length} items',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: isLoading
                ? Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isDarkMode ? Colors.white : const Color(0xFF5DADE2)
                      ),
                    ),
                  )
                : hasError
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 64,
                              color: Colors.red.shade300,
                            ),
                            SizedBox(height: 16),
                            Text(
                              errorMessage,
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: loadCombinedHistory,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF5DADE2),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text('Try Again'),
                            ),
                          ],
                        ),
                      )
                    : filteredHistory.isEmpty
                        ? _buildEmptyState(isDarkMode)
                        : ListView.builder(
                            padding: EdgeInsets.all(16),
                            itemCount: filteredHistory.length,
                            itemBuilder: (context, index) {
                              final item = filteredHistory[index];
                              return _buildHistoryCard(item, index, isDarkMode);
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDarkMode) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            selectedFilter == 'voice' ? Icons.mic_off : Icons.history,
            size: 80,
            color: isDarkMode ? Colors.grey.shade600 : Colors.grey.shade400,
          ),
          SizedBox(height: 16),
          Text(
            selectedFilter == 'voice' ? "No voice conversations yet" : "No history yet",
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
            ),
          ),
          SizedBox(height: 8),
          Text(
            selectedFilter == 'voice' 
                ? "Your voice conversations will appear here"
                : "Your translations and voice conversations will appear here",
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(Map<String, dynamic> item, int index, bool isDarkMode) {
    final bool isVoice = item['type'] == 'voice';
    
    return Container(
      margin: EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: isDarkMode ? Colors.black12 : Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showTranslationDetails(item, isDarkMode),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: isVoice 
                            ? LinearGradient(colors: [Colors.green, Colors.green.shade700])
                            : LinearGradient(colors: [Color(0xFF5DADE2), Color(0xFF3498DB)]),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isVoice ? Icons.mic : Icons.text_fields,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVoice ? "Voice Input" : "Text Input",
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade600,
                            ),
                          ),
                          Text(
                            item['input'] ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _formatDate(item['timestamp'] ?? item['formatted_date'] ?? ''),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade500,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline, size: 18, color: Colors.red),
                      onPressed: () => _confirmDelete(item, isDarkMode),
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: isDarkMode ? Colors.grey.shade800 : Colors.grey.shade200,
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isVoice 
                            ? Colors.green.withOpacity(0.1)
                            : (isDarkMode 
                                ? Color(0xFF5DADE2).withOpacity(0.2) 
                                : Color(0xFFE8F4FD)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isVoice ? Icons.record_voice_over : Icons.gesture,
                        color: isVoice ? Colors.green : Color(0xFF5DADE2),
                        size: 20,
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVoice ? "AI Response" : "Sign Language Translation",
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade600,
                            ),
                          ),
                          Text(
                            item['output'] ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTranslationDetails(Map<String, dynamic> item, bool isDarkMode) {
    final bool isVoice = item['type'] == 'voice';
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 50,
                height: 4,
                decoration: BoxDecoration(
                  color: isDarkMode ? Colors.grey.shade700 : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            SizedBox(height: 20),
            Text(
              isVoice ? "Voice Conversation Details" : "Translation Details",
              style: GoogleFonts.poppins(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: isDarkMode ? Colors.white : Colors.black87,
              ),
            ),
            SizedBox(height: 20),
            _buildDetailSection(
              isVoice ? "Your Voice Input" : "Original Text", 
              item['input'], 
              isDarkMode
            ),
            SizedBox(height: 20),
            _buildDetailSection(
              isVoice ? "AI Response" : "Sign Language Translation", 
              item['output'], 
              isDarkMode
            ),
            SizedBox(height: 20),
            _buildDetailSection("Timestamp", item['timestamp'] ?? item['formatted_date'] ?? '', isDarkMode),
            SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: Icon(Icons.close),
                    label: Text("Close"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF5DADE2),
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _confirmDelete(item, isDarkMode);
                    },
                    icon: Icon(Icons.delete_outline),
                    label: Text("Delete"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailSection(String title, String? content, bool isDarkMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 14,
            color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDarkMode ? const Color(0xFF2C2C2C) : const Color(0xFFF5F6F8),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            content ?? '',
            style: GoogleFonts.poppins(
              fontSize: 16,
              color: isDarkMode ? Colors.white : Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  void _confirmDelete(Map<String, dynamic> item, bool isDarkMode) {
    final bool isVoice = item['type'] == 'voice';
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        title: Text(
          "Delete Item",
          style: GoogleFonts.poppins(
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          isVoice 
              ? "Are you sure you want to delete this voice conversation?"
              : "Are you sure you want to delete this translation?",
          style: GoogleFonts.poppins(
            color: isDarkMode ? Colors.grey.shade300 : Colors.black87,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              "Cancel",
              style: TextStyle(color: const Color(0xFF5DADE2)),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              deleteHistoryItem(item['type'], item['id']);
            },
            child: Text(
              "Delete",
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  void _showClearDialog(bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        title: Text(
          "Clear All History",
          style: GoogleFonts.poppins(
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          "Are you sure you want to clear all your history? This action cannot be undone.",
          style: GoogleFonts.poppins(
            color: isDarkMode ? Colors.grey.shade300 : Colors.black87,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              "Cancel",
              style: TextStyle(color: const Color(0xFF5DADE2)),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              clearAllHistory();
            },
            child: Text(
              "Clear All",
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(String dateTimeStr) {
    try {
      final date = DateTime.parse(dateTimeStr);
      final now = DateTime.now();
      final difference = now.difference(date);
      
      if (difference.inMinutes < 1) return 'Just now';
      if (difference.inHours < 1) return '${difference.inMinutes} min ago';
      if (difference.inDays < 1) return '${difference.inHours} hours ago';
      if (difference.inDays < 7) return '${difference.inDays} days ago';
      return '${date.month}/${date.day}/${date.year}';
    } catch (e) {
      return dateTimeStr;
    }
  }
}