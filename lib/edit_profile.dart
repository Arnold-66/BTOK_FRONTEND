import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_service.dart';

class EditProfilePage extends StatefulWidget {
  final Map user;
  final String token;

  const EditProfilePage({
    super.key,
    required this.user,
    required this.token,
  });

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late TextEditingController firstNameController;
  late TextEditingController lastNameController;
  late TextEditingController emailController;
  late TextEditingController usernameController;
  late TextEditingController phoneController;

  File? selectedImage;
  bool isLoading = false;
  bool isImageUploading = false;
  String? profileImageUrl;

  @override
  void initState() {
    super.initState();
    // Initialize controllers with existing values
    firstNameController = TextEditingController(text: widget.user['first_name'] ?? '');
    lastNameController = TextEditingController(text: widget.user['last_name'] ?? '');
    emailController = TextEditingController(text: widget.user['email'] ?? '');
    usernameController = TextEditingController(text: widget.user['username'] ?? '');
    phoneController = TextEditingController(text: widget.user['phone_number'] ?? '');
    profileImageUrl = widget.user['profile_picture'];
  }

  Future<void> pickImage() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
      
      if (pickedFile != null) {
        setState(() {
          selectedImage = File(pickedFile.path);
          isImageUploading = true;
        });
        
        await Future.delayed(const Duration(milliseconds: 500));
        
        setState(() {
          isImageUploading = false;
        });
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Image selected successfully'),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              duration: const Duration(seconds: 1),
            ),
          );
        }
      }
    } catch (e) {
      setState(() => isImageUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick image: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    }
  }

  Future<void> saveChanges() async {
    // Validate inputs - only validate fields that are being updated
    if (firstNameController.text.trim().isEmpty) {
      _showErrorDialog('First name is required');
      return;
    }
    if (lastNameController.text.trim().isEmpty) {
      _showErrorDialog('Last name is required');
      return;
    }
    if (emailController.text.trim().isEmpty) {
      _showErrorDialog('Email is required');
      return;
    }
    if (!emailController.text.contains('@')) {
      _showErrorDialog('Please enter a valid email address');
      return;
    }
    if (usernameController.text.trim().isEmpty) {
      _showErrorDialog('Username is required');
      return;
    }

    setState(() => isLoading = true);

    try {
      // Prepare update data - only include fields that have changed
      final Map<String, dynamic> updateData = {};
      
      if (firstNameController.text.trim() != widget.user['first_name']) {
        updateData['first_name'] = firstNameController.text.trim();
      }
      if (lastNameController.text.trim() != widget.user['last_name']) {
        updateData['last_name'] = lastNameController.text.trim();
      }
      if (emailController.text.trim() != widget.user['email']) {
        updateData['email'] = emailController.text.trim();
      }
      if (usernameController.text.trim() != widget.user['username']) {
        updateData['username'] = usernameController.text.trim();
      }
      if (phoneController.text.trim() != widget.user['phone_number']) {
        updateData['phone_number'] = phoneController.text.trim();
      }

      // Always include all fields to ensure they're not lost
      updateData['first_name'] = firstNameController.text.trim();
      updateData['last_name'] = lastNameController.text.trim();
      updateData['email'] = emailController.text.trim();
      updateData['username'] = usernameController.text.trim();
      updateData['phone_number'] = phoneController.text.trim();

      print("Updating with data: $updateData");
      print("Has image: ${selectedImage != null}");

      final updatedUser = await ApiService.updateProfile(
        updateData, 
        image: selectedImage
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Profile updated successfully!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: const Duration(seconds: 2),
          ),
        );
        
        Navigator.pop(context, updatedUser);
      }
    } catch (e) {
      print("Error saving changes: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Validation Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    firstNameController.dispose();
    lastNameController.dispose();
    emailController.dispose();
    usernameController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: Text(
          "Edit Profile",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black,
        centerTitle: false,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          if (isLoading)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF5DADE2)),
                ),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Profile Image Section
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Column(
                children: [
                  Stack(
                    children: [
                      // Profile Image with gradient border
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF5DADE2), Color(0xFF3498DB)],
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: CircleAvatar(
                          radius: 65,
                          backgroundColor: Colors.grey.shade200,
                          backgroundImage: selectedImage != null
                              ? FileImage(selectedImage!)
                              : (profileImageUrl != null && profileImageUrl!.isNotEmpty
                                  ? NetworkImage(profileImageUrl!)
                                  : null) as ImageProvider?,
                          child: selectedImage == null && (profileImageUrl == null || profileImageUrl!.isEmpty)
                              ? Icon(Icons.person, size: 65, color: Colors.grey.shade400)
                              : null,
                        ),
                      ),
                      
                      // Edit button overlay
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: pickImage,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF5DADE2), Color(0xFF3498DB)],
                              ),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                            child: isImageUploading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 16),
                  
                  Text(
                    "Tap the camera icon to change photo",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Form Section
            Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildTextField(
                    controller: firstNameController,
                    label: "First Name",
                    icon: Icons.person_outline,
                    hint: "Enter your first name",
                  ),
                  Divider(height: 1, thickness: 1, color: Colors.grey.shade100),
                  
                  _buildTextField(
                    controller: lastNameController,
                    label: "Last Name",
                    icon: Icons.person_outline,
                    hint: "Enter your last name",
                  ),
                  Divider(height: 1, thickness: 1, color: Colors.grey.shade100),
                  
                  _buildTextField(
                    controller: usernameController,
                    label: "Username",
                    icon: Icons.alternate_email,
                    hint: "Choose a username",
                  ),
                  Divider(height: 1, thickness: 1, color: Colors.grey.shade100),
                  
                  _buildTextField(
                    controller: emailController,
                    label: "Email",
                    icon: Icons.email_outlined,
                    hint: "your@email.com",
                    keyboardType: TextInputType.emailAddress,
                  ),
                  Divider(height: 1, thickness: 1, color: Colors.grey.shade100),
                  
                  _buildTextField(
                    controller: phoneController,
                    label: "Phone Number",
                    icon: Icons.phone_outlined,
                    hint: "+1234567890",
                    keyboardType: TextInputType.phone,
                    optional: true,
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 20),
            
            // Save Button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ElevatedButton(
                onPressed: isLoading ? null : saveChanges,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF5DADE2),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  minimumSize: const Size(double.infinity, 50),
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        "Save Changes",
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
            
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    bool optional = false,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F4FD),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: const Color(0xFF5DADE2), size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      label,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    if (!optional)
                      Text(
                        " *",
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: Colors.red.shade400,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    color: Colors.black87,
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: GoogleFonts.poppins(
                      fontSize: 14,
                      color: Colors.grey.shade400,
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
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