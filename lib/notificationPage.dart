import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../providers/theme_provider.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<Map<String, dynamic>> notifications = [];
  bool isLoading = true;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    loadNotifications();
    // Poll for new notifications every 30 seconds
    _startPolling();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _pollingTimer = Timer.periodic(Duration(seconds: 30), (timer) {
      if (mounted) {
        loadNotifications(showLoading: false);
      }
    });
  }

  Future<void> loadNotifications({bool showLoading = true}) async {
    if (showLoading) {
      setState(() => isLoading = true);
    }
    
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token != null) {
        // Fetch from API
        final response = await http.get(
          Uri.parse("https://okullo.pythonanywhere.com/api/notifications/"),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        );
        
        if (response.statusCode == 200) {
          final List<dynamic> data = jsonDecode(response.body);
          setState(() {
            notifications = data.map((item) => {
              'id': item['id'].toString(),
              'title': item['title'],
              'message': item['message'],
              'timestamp': item['created_at'],
              'read': item['is_read'] ?? false,
              'type': item['type'] ?? 'info',
            }).toList();
            isLoading = false;
          });
          
          // Save to local cache
          await _cacheNotifications();
          
          // Check for unread count
          _updateUnreadCount();
          return;
        }
      }
    } catch (e) {
      print("Error loading notifications from API: $e");
    }
    
    // Fall back to local cache
    await _loadFromCache();
    if (showLoading) {
      setState(() => isLoading = false);
    }
  }

  Future<void> _loadFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedData = prefs.getString('cached_notifications');
      
      if (cachedData != null) {
        setState(() {
          notifications = List<Map<String, dynamic>>.from(jsonDecode(cachedData));
        });
      }
    } catch (e) {
      print("Error loading from cache: $e");
    }
  }

  Future<void> _cacheNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_notifications', jsonEncode(notifications));
    } catch (e) {
      print("Error caching notifications: $e");
    }
  }

  void _updateUnreadCount() {
    final unreadCount = notifications.where((n) => n['read'] == false).length;
    // You can use this to update a badge on the app icon or send to a provider
    print("📬 Unread notifications: $unreadCount");
  }

  Future<void> markAsRead(String id) async {
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token != null) {
        // Mark as read on server
        final response = await http.post(
          Uri.parse("https://okullo.pythonanywhere.com/api/notifications/$id/mark-read/"),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        );
        
        if (response.statusCode == 200) {
          // Update local state
          setState(() {
            final index = notifications.indexWhere((n) => n['id'] == id);
            if (index != -1) {
              notifications[index]['read'] = true;
            }
          });
          await _cacheNotifications();
          _updateUnreadCount();
        }
      }
    } catch (e) {
      print("Error marking as read: $e");
      // Still update locally
      setState(() {
        final index = notifications.indexWhere((n) => n['id'] == id);
        if (index != -1) {
          notifications[index]['read'] = true;
        }
      });
      await _cacheNotifications();
    }
  }

  Future<void> markAllAsRead() async {
    try {
      final token = await _storage.read(key: "access_token");
      
      if (token != null) {
        // Mark all as read on server
        for (var notification in notifications.where((n) => n['read'] == false)) {
          await http.post(
            Uri.parse("https://okullo.pythonanywhere.com/api/notifications/${notification['id']}/mark-read/"),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
          );
        }
      }
    } catch (e) {
      print("Error marking all as read: $e");
    }
    
    // Update local state
    setState(() {
      for (var notification in notifications) {
        notification['read'] = true;
      }
    });
    await _cacheNotifications();
    _updateUnreadCount();
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('All notifications marked as read'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> clearAllNotifications() async {
    // Note: You might want to add a DELETE endpoint for bulk delete
    // For now, we'll just mark them as read and remove from view
    
    setState(() {
      notifications.clear();
    });
    await _cacheNotifications();
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('All notifications cleared'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;
    final unreadCount = notifications.where((n) => n['read'] == false).length;
    
    return Scaffold(
      backgroundColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Row(
          children: [
            Text(
              "Notifications",
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
            if (unreadCount > 0)
              Container(
                margin: EdgeInsets.only(left: 8),
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  unreadCount.toString(),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        foregroundColor: isDarkMode ? Colors.white : Colors.black,
        actions: [
          IconButton(
            onPressed: () => loadNotifications(),
            icon: Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
          if (notifications.isNotEmpty)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'mark_all') {
                  markAllAsRead();
                } else if (value == 'clear_all') {
                  _showClearDialog(isDarkMode);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'mark_all',
                  child: Row(
                    children: [
                      Icon(Icons.done_all, size: 20),
                      SizedBox(width: 12),
                      Text("Mark all as read"),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'clear_all',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, size: 20, color: Colors.red),
                      SizedBox(width: 12),
                      Text("Clear all", style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  isDarkMode ? Colors.white : const Color(0xFF5DADE2)
                ),
              ),
            )
          : notifications.isEmpty
              ? _buildEmptyState(isDarkMode)
              : RefreshIndicator(
                  onRefresh: () => loadNotifications(),
                  child: ListView.builder(
                    padding: EdgeInsets.all(16),
                    itemCount: notifications.length,
                    itemBuilder: (context, index) {
                      final notification = notifications[index];
                      return _buildNotificationCard(notification, isDarkMode);
                    },
                  ),
                ),
    );
  }

  Widget _buildEmptyState(bool isDarkMode) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.notifications_none,
            size: 80,
            color: isDarkMode ? Colors.grey.shade600 : Colors.grey.shade400,
          ),
          SizedBox(height: 16),
          Text(
            "No notifications yet",
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
            ),
          ),
          SizedBox(height: 8),
          Text(
            "Pull down to refresh",
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(Map<String, dynamic> notification, bool isDarkMode) {
    final isRead = notification['read'] as bool;
    final type = notification['type'] as String;
    
    IconData icon;
    Color iconColor;
    
    switch (type) {
      case 'info':
        icon = Icons.info_outline;
        iconColor = Color(0xFF3498DB);
        break;
      case 'update':
        icon = Icons.update;
        iconColor = Color(0xFF27AE60);
        break;
      case 'tip':
        icon = Icons.lightbulb_outline;
        iconColor = Color(0xFFF39C12);
        break;
      case 'achievement':
        icon = Icons.emoji_events;
        iconColor = Color(0xFF9B59B6);
        break;
      default:
        icon = Icons.notifications;
        iconColor = Color(0xFF5DADE2);
    }
    
    return GestureDetector(
      onTap: () {
        if (!isRead) {
          markAsRead(notification['id']);
        }
        _showNotificationDetails(notification, isDarkMode);
      },
      child: Container(
        margin: EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isRead 
              ? (isDarkMode ? const Color(0xFF1E1E1E) : Colors.white)
              : (isDarkMode ? const Color(0xFF1E2A3A) : const Color(0xFFE8F4FD)),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: isDarkMode ? Colors.black12 : Colors.grey.withOpacity(0.1),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(isDarkMode ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification['title'],
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: isRead ? FontWeight.w500 : FontWeight.bold,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        if (!isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: Color(0xFF5DADE2),
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      notification['message'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade600,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      _formatTimestamp(notification['timestamp']),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: isDarkMode ? Colors.grey.shade500 : Colors.grey.shade500,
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

  void _showNotificationDetails(Map<String, dynamic> notification, bool isDarkMode) {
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
              notification['title'],
              style: GoogleFonts.poppins(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: isDarkMode ? Colors.white : Colors.black87,
              ),
            ),
            SizedBox(height: 8),
            Text(
              _formatTimestamp(notification['timestamp']),
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: isDarkMode ? Colors.grey.shade400 : Colors.grey.shade500,
              ),
            ),
            SizedBox(height: 20),
            Text(
              notification['message'],
              style: GoogleFonts.poppins(
                fontSize: 16, 
                height: 1.5,
                color: isDarkMode ? Colors.grey.shade300 : Colors.black87,
              ),
            ),
            SizedBox(height: 30),
            Container(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF5DADE2),
                  padding: EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: Text(
                  "Close",
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimestamp(String timestamp) {
    try {
      final dateTime = DateTime.parse(timestamp);
      final now = DateTime.now();
      final difference = now.difference(dateTime);
      
      if (difference.inDays > 7) {
        return '${difference.inDays ~/ 7} weeks ago';
      } else if (difference.inDays > 0) {
        return '${difference.inDays} days ago';
      } else if (difference.inHours > 0) {
        return '${difference.inHours} hours ago';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes} minutes ago';
      } else {
        return 'Just now';
      }
    } catch (e) {
      return timestamp;
    }
  }

  void _showClearDialog(bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        title: Text(
          "Clear Notifications",
          style: GoogleFonts.poppins(
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          "Are you sure you want to clear all notifications?",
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
              clearAllNotifications();
            },
            child: Text(
              "Clear",
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}