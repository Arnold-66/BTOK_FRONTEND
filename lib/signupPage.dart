import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  _SignUpPageState createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _formKey = GlobalKey<FormState>();
  
  final firstNameController = TextEditingController();
  final lastNameController = TextEditingController();
  final emailController = TextEditingController();
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  void showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade400 : Colors.green.shade400,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }


  Future<bool> checkEmailExists(String email) async {
    try {
      final response = await http.get(
        Uri.parse("https://okullo.pythonanywhere.com/api/check-email/?email=$email"),
      ).timeout(Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['exists'] == true;
      }
      return false;
    } catch (e) {
      print("Error checking email: $e");
      return false;
    }
  }

  Future<void> registerUser() async {
    if (!_formKey.currentState!.validate()) return;

    // Trim all inputs
    final trimmedFirstName = firstNameController.text.trim();
    final trimmedLastName = lastNameController.text.trim();
    final trimmedEmail = emailController.text.trim();
    final trimmedUsername = usernameController.text.trim();
    final trimmedPassword = passwordController.text.trim();
    final trimmedConfirmPassword = confirmPasswordController.text.trim();

    if (trimmedPassword != trimmedConfirmPassword) {
      showMessage("Passwords do not match", isError: true);
      return;
    }

    setState(() => _isLoading = true);

    // Check if email already exists
    final emailExists = await checkEmailExists(trimmedEmail);
    if (emailExists) {
      showMessage("Email already registered. Please use a different email or login.", isError: true);
      setState(() => _isLoading = false);
      return;
    }

    try {
      print("Attempting registration for username: $trimmedUsername");
      
      final response = await http.post(
        Uri.parse("https://okullo.pythonanywhere.com/api/register/"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "first_name": trimmedFirstName,
          "last_name": trimmedLastName,
          "email": trimmedEmail,
          "username": trimmedUsername,
          "password": trimmedPassword,
          "confirm_password": trimmedConfirmPassword,
        }),
      );

      print("Registration response status: ${response.statusCode}");
      print("Registration response body: ${response.body}");

      if (response.statusCode == 201) {
        showMessage("Registration successful! Please login.");
        Navigator.pop(context);
      } else {
        try {
          final errorData = jsonDecode(response.body);
          String errorMsg = "";
          
          if (errorData is Map) {
            if (errorData.containsKey('email')) {
              errorMsg = errorData['email'].join(', ');
            } else if (errorData.containsKey('username')) {
              errorMsg = errorData['username'].join(', ');
            } else if (errorData.containsKey('non_field_errors')) {
              errorMsg = errorData['non_field_errors'].join(', ');
            } else {
              errorMsg = "Registration failed. Please check your details.";
            }
          } else {
            errorMsg = "Registration failed. Please try again.";
          }
          
          showMessage(errorMsg, isError: true);
        } catch (e) {
          showMessage("Registration failed. Please try again.", isError: true);
        }
      }
    } catch (e) {
      print("Registration error: $e");
      showMessage("Network error. Please check your connection.", isError: true);
    }

    setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    firstNameController.dispose();
    lastNameController.dispose();
    emailController.dispose();
    usernameController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;
    
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDarkMode
                ? [Color(0xFF0A0A0A), Color(0xFF1A1A1A), Color(0xFF2A2A2A)]
                : [Color(0xFF1A2F3E), Color(0xFF2C4A5E), Color(0xFF3D6B82)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: 20),
                    
                    // Back button
                    Align(
                      alignment: Alignment.topLeft,
                      child: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.arrow_back, color: Colors.white),
                      ),
                    ),
                    
                    Text(
                      "Create Account",
                      style: GoogleFonts.poppins(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    
                    SizedBox(height: 10),
                    
                    Text(
                      "Join us and start learning sign language",
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Colors.white70,
                      ),
                    ),
                    
                    SizedBox(height: 40),
                    
                    // Name Fields Row
                    Row(
                      children: [
                        Expanded(
                          child: _buildTextField(
                            controller: firstNameController,
                            label: "First Name",
                            icon: Icons.person_outline,
                          ),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: _buildTextField(
                            controller: lastNameController,
                            label: "Last Name",
                            icon: Icons.person_outline,
                          ),
                        ),
                      ],
                    ),
                    
                    SizedBox(height: 16),
                    
                    _buildTextField(
                      controller: emailController,
                      label: "Email",
                      icon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    
                    SizedBox(height: 16),
                    
                    _buildTextField(
                      controller: usernameController,
                      label: "Username",
                      icon: Icons.alternate_email,
                    ),
                    
                    SizedBox(height: 16),
                    
                    _buildPasswordField(
                      controller: passwordController,
                      label: "Password",
                      obscure: _obscurePassword,
                      toggle: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    
                    SizedBox(height: 16),
                    
                    _buildPasswordField(
                      controller: confirmPasswordController,
                      label: "Confirm Password",
                      obscure: _obscureConfirmPassword,
                      toggle: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                    ),
                    
                    SizedBox(height: 30),
                    
                    _isLoading
                        ? CircularProgressIndicator(color: Colors.white)
                        : Container(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: registerUser,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Color(0xFF5DADE2),
                                padding: EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              child: Text(
                                "Sign Up",
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                    
                    SizedBox(height: 20),
                    
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          "Already have an account? ",
                          style: GoogleFonts.poppins(color: Colors.white70),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(
                            "Login",
                            style: GoogleFonts.poppins(
                              color: Color(0xFF5DADE2),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    
                    SizedBox(height: 30), // Extra padding at bottom
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(15),
      ),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        style: TextStyle(color: Colors.white),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return "$label is required";
          }
          if (label == "Email" && !value.contains('@')) {
            return "Enter a valid email";
          }
          return null;
        },
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Colors.white70),
          prefixIcon: Icon(icon, color: Colors.white70),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
          contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
      ),
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback toggle,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(15),
      ),
      child: TextFormField(
        controller: controller,
        obscureText: obscure,
        style: TextStyle(color: Colors.white),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return "$label is required";
          }
          if (value.length < 6) {
            return "Password must be at least 6 characters";
          }
          return null;
        },
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: Colors.white70),
          prefixIcon: Icon(Icons.lock_outline, color: Colors.white70),
          suffixIcon: IconButton(
            icon: Icon(
              obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              color: Colors.white70,
            ),
            onPressed: toggle,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
          contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
      ),
    );
  }
}