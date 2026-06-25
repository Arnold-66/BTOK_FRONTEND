import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/authservice.dart';
import 'edit_profile.dart';
import 'widgets/global_drawer.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map? user;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  void loadProfile() async {
    final data = await ApiService.getProfile();

    setState(() {
      user = data;
      isLoading = false;
    });
  }

  // ✅ SENTENCE CASE FUNCTION
  String toSentenceCase(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1).toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading || user == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      drawer: const GlobalDrawer(),
      backgroundColor: const Color(0xAB8FD9FB),

      appBar: AppBar(
        elevation: 0,
        

        // ✅ FORCE DRAWER ICON
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
      ),

      body: SingleChildScrollView(
        child: Column(
          children: [

            const SizedBox(height: 20),

            const Text(
              "PROFILE",
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w900,
                color: Colors.black,
              ),
            ),

            const SizedBox(height: 25),

            CircleAvatar(
              radius: 70,
              backgroundImage: user!['profile_picture'] != null
                  ? NetworkImage(user!['profile_picture'])
                  : null,
              child: user!['profile_picture'] == null
                  ? const Icon(Icons.person, size: 70)
                  : null,
            ),

            const SizedBox(height: 15),

            Text(
              "${toSentenceCase(user!['first_name'] ?? '')} ${toSentenceCase(user!['last_name'] ?? '')}",
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              user!['email'] ?? '',
              style: const TextStyle(
                fontSize: 18,
                color: Colors.white,
              ),
            ),

            const SizedBox(height: 30),

            profileCard(Icons.person, "Username", user!['username'] ?? ""),
            profileCard(Icons.email, "Email", user!['email'] ?? ""),
            

            const SizedBox(height: 30),

            GestureDetector(
              onTap: () async {
                final token = await AuthService.getToken();

                final updated = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EditProfilePage(
                      user: user!,
                      token: token!,
                    ),
                  ),
                );

                if (updated != null) {
                  setState(() => user = updated);
                }
              },
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.edit, color: Colors.white),
                  SizedBox(width: 8),
                  Text(
                    "Edit Profile",
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget profileCard(IconData icon, String title, String value) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xAB1F6585),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start, // ✅ FIXED
        children: [

          Icon(icon, color: Colors.white, size: 36),

          const SizedBox(width: 16),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),

                const SizedBox(height: 4),

                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Text(
                    value.isEmpty ? "Not set" : value,
                    style: const TextStyle(
                      fontSize: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}