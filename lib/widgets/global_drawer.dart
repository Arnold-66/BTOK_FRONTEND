import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/authservice.dart';
import '../services/api_service.dart';

class GlobalDrawer extends StatefulWidget {
  const GlobalDrawer({super.key});

  @override
  State<GlobalDrawer> createState() => _GlobalDrawerState();
}

class _GlobalDrawerState extends State<GlobalDrawer> {
  Map? user;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadUser();
  }

  void loadUser() async {
    try {
      final data = await ApiService.getProfile();
      setState(() {
        user = data;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  String toSentenceCase(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1).toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 280,
      backgroundColor: const Color(0xFF1A2F3E),
      child: Column(
        children: [
          // Modern Profile Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF2C4A5E),
                  const Color(0xFF1A2F3E),
                ],
              ),
            ),
            child: Column(
              children: [
                // Profile Image with gradient border
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF5DADE2), Color(0xFF3498DB)],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: CircleAvatar(
                    radius: 45,
                    backgroundColor: Colors.white,
                    backgroundImage: user?['profile_picture'] != null
                        ? NetworkImage(user!['profile_picture'])
                        : null,
                    child: user?['profile_picture'] == null
                        ? Icon(Icons.person, size: 45, color: Colors.grey.shade400)
                        : null,
                  ),
                ),
                const SizedBox(height: 16),
                
                // User Name
                if (isLoading)
                  const SizedBox(
                    width: 30,
                    height: 20,
                    child: LinearProgressIndicator(
                      backgroundColor: Colors.white24,
                      color: Color(0xFF5DADE2),
                    ),
                  )
                else
                  Text(
                    user != null
                        ? "${toSentenceCase(user!['first_name'] ?? '')} ${toSentenceCase(user!['last_name'] ?? '')}"
                        : "User",
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                const SizedBox(height: 4),
                
                // User Email
                if (!isLoading)
                  Text(
                    user?['email'] ?? "user@example.com",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          
          const SizedBox(height: 20),
          
          // Menu Items
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _buildModernItem(
                  context,
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home,
                  title: "Home",
                  route: "/homepage",
                ),
                _buildModernItem(
                  context,
                  icon: Icons.camera_alt_outlined,     
                  activeIcon: Icons.camera_alt,         
                  title: "Sign Detection",
                  route: "/sign_detection",
                ),

                _buildModernItem(
                  context,
                  icon: Icons.mic_outlined,
                  activeIcon: Icons.mic,
                  title: "Voice Assistant",
                  route: "/voice_assistant",
                ),

                _buildModernItem(
                  context,
                  icon: Icons.record_voice_over_outlined,
                  activeIcon: Icons.record_voice_over,
                  title: "Text to Speech",
                  route: "/text_to_speech",
                ),

                
                _buildModernItem(
                  context,
                  icon: Icons.gesture_outlined,
                  activeIcon: Icons.gesture,
                  title: "Translate",
                  route: "/translate",
                ),

                _buildModernItem(
                  context,
                  icon: Icons.person_outline,
                  activeIcon: Icons.person,
                  title: "Profile",
                  route: "/profile",
                ),
                
                _buildModernItem(
                  context,
                  icon: Icons.history_outlined,
                  activeIcon: Icons.history,
                  title: "History",
                  route: "/history",
                ),
                _buildModernItem(
                  context,
                  icon: Icons.notifications_none_outlined,
                  activeIcon: Icons.notifications,
                  title: "Notifications",
                  route: "/notifications",
                ),
                _buildModernItem(
                  context,
                  icon: Icons.settings_outlined,
                  activeIcon: Icons.settings,
                  title: "Settings",
                  route: "/settings",
                ),
              ],
            ),
          ),
          
          // Divider
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 20),
            color: Colors.white24,
          ),
          
          const SizedBox(height: 16),
          
          // Logout Button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
            child: InkWell(
              onTap: () async {
                Navigator.pop(context);
                await AuthService.logout();
                if (context.mounted) {
                  Navigator.pushReplacementNamed(context, "/login");
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, color: Colors.red.shade300, size: 24),
                    const SizedBox(width: 16),
                    Text(
                      "Logout",
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Colors.red.shade300,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernItem(
    BuildContext context, {
    required IconData icon,
    required IconData activeIcon,
    required String title,
    required String route,
  }) {
    final isActive = ModalRoute.of(context)?.settings.name == route;
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFF2C4A5E) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Icon(
          isActive ? activeIcon : icon,
          color: isActive ? const Color(0xFF5DADE2) : Colors.white70,
          size: 24,
        ),
        title: Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            color: isActive ? Colors.white : Colors.white70,
          ),
        ),
        trailing: isActive
            ? Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: const Color(0xFF5DADE2),
                  borderRadius: BorderRadius.circular(2),
                ),
              )
            : null,
        onTap: () {
          Navigator.pop(context);
          if (ModalRoute.of(context)?.settings.name != route) {
            Navigator.pushNamed(context, route);
          }
        },
      ),
    );
  }
}