import 'dart:math' as math;
import 'dart:ui';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:image_picker/image_picker.dart';
import '../utils/device_utils.dart';

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final _formKey = GlobalKey<FormState>();

  // Input Controllers
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _contactController = TextEditingController();
  final _companyNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // State Variables
  bool _isLoading = false;
  bool _isPasswordObscure = true;
  bool _isConfirmPasswordObscure = true;
  double _buttonScale = 1.0;

  // Upload Logo State
  String? _companyLogoName;
  String? _companyLogoLocalPath;
  String? _companyLogoBase64;
  bool _isUploadingLogo = false;
  String? _logoErrorText;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _contactController.dispose();
    _companyNameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // Pick a company logo file from camera or gallery
  void _pickCompanyLogo() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.blueGrey.shade100,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Choose Company Logo',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.blueGrey.shade900,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildPickerOption(
                      icon: Icons.photo_library_rounded,
                      label: 'Gallery',
                      onTap: () {
                        Navigator.pop(context);
                        _pickImage(ImageSource.gallery);
                      },
                    ),
                    _buildPickerOption(
                      icon: Icons.camera_alt_rounded,
                      label: 'Camera',
                      onTap: () {
                        Navigator.pop(context);
                        _pickImage(ImageSource.camera);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPickerOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 110,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.blueGrey.shade100,
            width: 1,
          ),
          color: Colors.white,
        ),
        child: Column(
          children: [
            Icon(icon, color: primaryColor, size: 32),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.blueGrey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isUploadingLogo) return;

    setState(() {
      _isUploadingLogo = true;
      _logoErrorText = null;
    });

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 400,
        maxHeight: 400,
        imageQuality: 70,
      );

      if (image != null) {
        final File file = File(image.path);
        final List<int> imageBytes = await file.readAsBytes();
        final String base64Image = base64Encode(imageBytes);

        setState(() {
          _companyLogoLocalPath = image.path;
          _companyLogoName = image.name;
          _companyLogoBase64 = base64Image;
          _isUploadingLogo = false;
        });
      } else {
        setState(() {
          _isUploadingLogo = false;
        });
      }
    } catch (e) {
      setState(() {
        _isUploadingLogo = false;
        _logoErrorText = 'Failed to pick image: ${e.toString()}';
      });
    }
  }

  void _removeCompanyLogo() {
    setState(() {
      _companyLogoName = null;
      _companyLogoLocalPath = null;
      _companyLogoBase64 = null;
    });
  }

  void _handleSignUp() async {
    // Validate logo separately as it's not a standard TextFormField
    bool isLogoValid = true;
    if (_companyLogoName == null) {
      setState(() {
        _logoErrorText = 'Company logo is required';
      });
      isLogoValid = false;
    }

    if (_formKey.currentState!.validate() && isLogoValid) {
      setState(() {
        _isLoading = true;
      });

      try {
        final email = _emailController.text.trim();
        final password = _passwordController.text;
        final username = _usernameController.text.trim();
        final contact = _contactController.text.trim();
        final companyName = _companyNameController.text.trim();
        final companyLogo = _companyLogoBase64 ?? '';

        // 1. Create Firebase Auth user
        final UserCredential userCredential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: password);

        final user = userCredential.user;
        if (user != null) {
          // Update display name in Firebase Auth
          await user.updateDisplayName(username);

          // Get device ID
          final currentDeviceId = await DeviceUtils.getOrCreateDeviceId();

          // 2. Save additional user details in Firebase Realtime Database
          final DatabaseReference userRef = FirebaseDatabase.instance.ref('users/${user.uid}');
          await userRef.set({
            'username': username,
            'email': email,
            'contactNumber': contact,
            'companyName': companyName,
            'companyLogo': companyLogo,
            'password': password, // Stored to allow OTP-based reset
            'isSubscribed': false,
            'activeDeviceId': currentDeviceId,
            'createdAt': ServerValue.timestamp,
          });

          // 3. Save to SharedPreferences for offline session persistence
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('isLoggedIn', true);
          await prefs.setString('user_uid', user.uid);
          await prefs.setString('user_email', email);
          await prefs.setString('user_username', username);
          await prefs.setString('user_contact', contact);
          await prefs.setString('user_company_name', companyName);
          await prefs.setString('user_company_logo', companyLogo);
          await prefs.setBool('isSubscribed', false);

          if (!mounted) return;

          setState(() {
            _isLoading = false;
          });

          // Show success snackbar
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Welcome, $username! Account created.'),
                  ),
                ],
              ),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              duration: const Duration(seconds: 2),
            ),
          );

          // Route directly to dashboard
          Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
        }
      } on FirebaseAuthException catch (e) {
        setState(() {
          _isLoading = false;
        });
        String message = 'An error occurred. Please try again.';
        if (e.code == 'weak-password') {
          message = 'The password provided is too weak.';
        } else if (e.code == 'email-already-in-use') {
          message = 'An account already exists for this email.';
        } else if (e.code == 'invalid-email') {
          message = 'The email address is not valid.';
        }
        
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(child: Text(message)),
              ],
            ),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      } catch (e) {
        setState(() {
          _isLoading = false;
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(child: Text('Error: ${e.toString()}')),
              ],
            ),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;
    final secondaryColor = theme.colorScheme.secondary;

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFC),
      body: Stack(
        children: [
          // Blurry orange and yellow theme color blobs in the background
          Positioned(
            top: -40,
            left: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.deepOrange.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned(
            top: 380,
            right: -90,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.amber.withValues(alpha: 0.15),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.deepOrange.withValues(alpha: 0.1),
              ),
            ),
          ),
          // Blur overlay to make background blobs very soft
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
              child: Container(color: Colors.transparent),
            ),
          ),
          SafeArea(
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),

                      // Updated Logo Image
                      Center(
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: primaryColor.withValues(alpha: 0.12),
                                blurRadius: 24,
                                spreadRadius: 4,
                              )
                            ],
                            image: const DecorationImage(
                              image: AssetImage('assets/images/logo.png'),
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Title
                      Text(
                        'Create your account',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Colors.blueGrey.shade900,
                          letterSpacing: -0.5,
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Glassmorphic Card Container for Form Content
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.deepOrange.withValues(alpha: 0.05),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Stack(
                            children: [
                              Positioned(
                                top: -30,
                                right: -20,
                                child: Container(
                                  width: 130,
                                  height: 130,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.amber.withValues(alpha: 0.18),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: -30,
                                left: -20,
                                child: Container(
                                  width: 140,
                                  height: 140,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.deepOrange.withValues(alpha: 0.15),
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                                  child: Container(color: Colors.transparent),
                                ),
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.45),
                                    width: 1.5,
                                  ),
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.75),
                                      Colors.white.withValues(alpha: 0.88),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    // Username Field
                                    _buildInputLabel('Username', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _usernameController,
                                      textInputAction: TextInputAction.next,
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 16),
                                      decoration: _buildInputDecoration(
                                        hintText: 'Enter your username',
                                        prefixIcon: Icons.person_outline_rounded,
                                      ),
                                      validator: (value) {
                                        if (value == null || value.trim().isEmpty) {
                                          return 'Username is required';
                                        }
                                        if (value.trim().length < 3) {
                                          return 'Username must be at least 3 characters';
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 20),

                                    // Email Field
                                    _buildInputLabel('Email Address', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _emailController,
                                      keyboardType: TextInputType.emailAddress,
                                      textInputAction: TextInputAction.next,
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 16),
                                      decoration: _buildInputDecoration(
                                        hintText: 'Enter your email',
                                        prefixIcon: Icons.email_outlined,
                                      ),
                                      validator: (value) {
                                        if (value == null || value.trim().isEmpty) {
                                          return 'Email is required';
                                        }
                                        final emailRegExp = RegExp(
                                            r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
                                        if (!emailRegExp.hasMatch(value.trim())) {
                                          return 'Enter a valid email address';
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 20),

                                    // Contact Number Field
                                    _buildInputLabel('Contact Number', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _contactController,
                                      keyboardType: TextInputType.phone,
                                      textInputAction: TextInputAction.next,
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 16),
                                      decoration: _buildInputDecoration(
                                        hintText: 'Enter contact number',
                                        prefixIcon: Icons.phone_android_outlined,
                                      ),
                                      validator: (value) {
                                        if (value == null || value.trim().isEmpty) {
                                          return 'Contact number is required';
                                        }
                                        final phoneRegExp = RegExp(r'^[0-9+\-\s()]{7,15}$');
                                        if (!phoneRegExp.hasMatch(value.trim())) {
                                          return 'Enter a valid phone number';
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 20),

                                    // Company Name Field
                                    _buildInputLabel('Company Name', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _companyNameController,
                                      textInputAction: TextInputAction.next,
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 16),
                                      decoration: _buildInputDecoration(
                                        hintText: 'Enter company name',
                                        prefixIcon: Icons.business_outlined,
                                      ),
                                      validator: (value) {
                                        if (value == null || value.trim().isEmpty) {
                                          return 'Company name is required';
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 20),

                                    // Company Logo Upload Field (Custom Picker UI)
                                    _buildInputLabel('Company Logo', isRequired: true),
                                    const SizedBox(height: 8),
                                    GestureDetector(
                                      onTap: _pickCompanyLogo,
                                      child: CustomPaint(
                                        painter: DashedBorderPainter(
                                          color: _logoErrorText != null
                                              ? Colors.red.shade400
                                              : _companyLogoName != null
                                                  ? Colors.green.shade400
                                                  : Colors.blueGrey.shade200,
                                        ),
                                        child: Container(
                                          height: 90,
                                          decoration: BoxDecoration(
                                            color: _companyLogoName != null
                                                ? Colors.green.withValues(alpha: 0.03)
                                                : Colors.blueGrey.withValues(alpha: 0.02),
                                            borderRadius: BorderRadius.circular(16),
                                          ),
                                          alignment: Alignment.center,
                                          child: _isUploadingLogo
                                              ? const SizedBox(
                                                  width: 24,
                                                  height: 24,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
                                                  ),
                                                )
                                              : _companyLogoName != null
                                                  ? Padding(
                                                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                                      child: Row(
                                                        children: [
                                                          Container(
                                                            width: 48,
                                                            height: 48,
                                                            decoration: BoxDecoration(
                                                              shape: BoxShape.circle,
                                                              boxShadow: [
                                                                BoxShadow(
                                                                  color: Colors.black.withValues(alpha: 0.08),
                                                                  blurRadius: 8,
                                                                  offset: const Offset(0, 2),
                                                                ),
                                                              ],
                                                            ),
                                                            child: ClipRRect(
                                                              borderRadius: BorderRadius.circular(24),
                                                              child: _companyLogoLocalPath != null
                                                                  ? Image.file(
                                                                      File(_companyLogoLocalPath!),
                                                                      fit: BoxFit.cover,
                                                                      width: 48,
                                                                      height: 48,
                                                                    )
                                                                  : Container(
                                                                      color: Colors.green.withValues(alpha: 0.1),
                                                                      child: const Icon(
                                                                        Icons.insert_drive_file_rounded,
                                                                        color: Colors.green,
                                                                        size: 24,
                                                                      ),
                                                                    ),
                                                            ),
                                                          ),
                                                          const SizedBox(width: 12),
                                                          Expanded(
                                                            child: Column(
                                                              mainAxisAlignment: MainAxisAlignment.center,
                                                              crossAxisAlignment: CrossAxisAlignment.start,
                                                              children: [
                                                                Text(
                                                                  _companyLogoName!,
                                                                  style: TextStyle(
                                                                    fontSize: 14,
                                                                    fontWeight: FontWeight.w600,
                                                                    color: Colors.blueGrey.shade800,
                                                                  ),
                                                                  maxLines: 1,
                                                                  overflow: TextOverflow.ellipsis,
                                                                ),
                                                                const SizedBox(height: 2),
                                                                const Text(
                                                                  'Logo uploaded successfully',
                                                                  style: TextStyle(
                                                                    fontSize: 12,
                                                                    color: Colors.green,
                                                                    fontWeight: FontWeight.w500,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                          IconButton(
                                                            icon: Icon(
                                                              Icons.delete_outline_rounded,
                                                              color: Colors.red.shade400,
                                                            ),
                                                            onPressed: _removeCompanyLogo,
                                                          ),
                                                        ],
                                                      ),
                                                    )
                                                  : Row(
                                                      mainAxisAlignment: MainAxisAlignment.center,
                                                      children: [
                                                        Icon(
                                                          Icons.add_photo_alternate_rounded,
                                                          color: Colors.blueGrey.shade400,
                                                          size: 24,
                                                        ),
                                                        const SizedBox(width: 10),
                                                        Text(
                                                          'Upload Company Logo',
                                                          style: TextStyle(
                                                            fontSize: 15,
                                                            fontWeight: FontWeight.w600,
                                                            color: Colors.blueGrey.shade500,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                        ),
                                      ),
                                    ),
                                    if (_logoErrorText != null) ...[
                                      const SizedBox(height: 6),
                                      Padding(
                                        padding: const EdgeInsets.only(left: 12.0),
                                        child: Text(
                                          _logoErrorText!,
                                          style: TextStyle(
                                            color: Colors.red.shade700,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],

                                    const SizedBox(height: 20),

                                    // Password Field
                                    _buildInputLabel('Password', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _passwordController,
                                      obscureText: _isPasswordObscure,
                                      textInputAction: TextInputAction.next,
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 16),
                                      decoration: _buildInputDecoration(
                                        hintText: '••••••••',
                                        prefixIcon: Icons.lock_outline_rounded,
                                        suffixIcon: IconButton(
                                          icon: Icon(
                                            _isPasswordObscure
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            color: Colors.grey.shade500,
                                            size: 22,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              _isPasswordObscure = !_isPasswordObscure;
                                            });
                                          },
                                        ),
                                      ),
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return 'Password is required';
                                        }
                                        if (value.length < 6) {
                                          return 'Password must be at least 6 characters';
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 20),

                                    // Confirm Password Field
                                    _buildInputLabel('Confirm Password', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _confirmPasswordController,
                                      obscureText: _isConfirmPasswordObscure,
                                      textInputAction: TextInputAction.done,
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 16),
                                      decoration: _buildInputDecoration(
                                        hintText: '••••••••',
                                        prefixIcon: Icons.lock_outline_rounded,
                                        suffixIcon: IconButton(
                                          icon: Icon(
                                            _isConfirmPasswordObscure
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            color: Colors.grey.shade500,
                                            size: 22,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              _isConfirmPasswordObscure = !_isConfirmPasswordObscure;
                                            });
                                          },
                                        ),
                                      ),
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return 'Please confirm your password';
                                        }
                                        if (value != _passwordController.text) {
                                          return 'Passwords do not match';
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 40),

                                    // Premium Animated Sign Up Button
                                    GestureDetector(
                                      onTapDown: (_) => setState(() => _buttonScale = 0.96),
                                      onTapUp: (_) => setState(() => _buttonScale = 1.0),
                                      onTapCancel: () => setState(() => _buttonScale = 1.0),
                                      onTap: _isLoading ? null : _handleSignUp,
                                      child: AnimatedScale(
                                        scale: _buttonScale,
                                        duration: const Duration(milliseconds: 100),
                                        curve: Curves.easeOut,
                                        child: Container(
                                          height: 56,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(16),
                                            boxShadow: [
                                              BoxShadow(
                                                color: primaryColor.withValues(alpha: 0.35),
                                                blurRadius: 16,
                                                offset: const Offset(0, 6),
                                              ),
                                            ],
                                            gradient: LinearGradient(
                                              colors: [
                                                primaryColor,
                                                secondaryColor,
                                              ],
                                              begin: Alignment.centerLeft,
                                              end: Alignment.centerRight,
                                            ),
                                          ),
                                          child: Center(
                                            child: _isLoading
                                                ? const SizedBox(
                                                    width: 24,
                                                    height: 24,
                                                    child: CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2.5,
                                                    ),
                                                  )
                                                : const Text(
                                                    'Register',
                                                    style: TextStyle(
                                                      fontSize: 18,
                                                      fontWeight: FontWeight.w700,
                                                      color: Colors.white,
                                                      letterSpacing: 0.2,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 24),

                                    // Go back to login
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          "Already have an account? ",
                                          style: TextStyle(
                                            fontSize: 15,
                                            color: Colors.blueGrey.shade600,
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () {
                                            Navigator.of(context).pop();
                                          },
                                          borderRadius: BorderRadius.circular(4),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6.0,
                                              vertical: 4.0,
                                            ),
                                            child: Text(
                                              'Log in',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: primaryColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputLabel(String labelText, {bool isRequired = false}) {
    return Row(
      children: [
        Text(
          labelText,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.blueGrey.shade800,
          ),
        ),
        if (isRequired) ...[
          const SizedBox(width: 4),
          const Text(
            '*',
            style: TextStyle(
              color: Colors.deepOrange,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ]
      ],
    );
  }

  InputDecoration _buildInputDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: Colors.blueGrey.shade300,
        fontSize: 15,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      prefixIcon: Icon(
        prefixIcon,
        color: Colors.blueGrey.shade400,
        size: 20,
      ),
      suffixIcon: suffixIcon,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: Colors.blueGrey.shade100,
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Colors.orange,
          width: 1.8,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: Colors.red.shade400,
          width: 1.2,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: Colors.red.shade500,
          width: 1.8,
        ),
      ),
      errorStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

// Re-implemented SunburstPainter to avoid circular dependency
class SunburstPainter extends CustomPainter {
  final Color centerColor;
  final Color spikeColorStart;
  final Color spikeColorEnd;

  SunburstPainter({
    required this.centerColor,
    required this.spikeColorStart,
    required this.spikeColorEnd,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.15;

    // Draw central node
    final centerPaint = Paint()
      ..color = centerColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, centerPaint);

    // Draw radiating spikes
    const int numSpikes = 36;
    final spikePaint = Paint()..style = PaintingStyle.fill;
    final maxSpikeLength = math.min(size.width, size.height) * 0.45;
    final minSpikeLength = radius * 1.2;

    for (int i = 0; i < numSpikes; i++) {
      final double angle = (i * 2 * math.pi) / numSpikes;
      final double startX = center.dx + minSpikeLength * math.cos(angle);
      final double startY = center.dy + minSpikeLength * math.sin(angle);
      final double endX = center.dx + maxSpikeLength * math.cos(angle);
      final double endY = center.dy + maxSpikeLength * math.sin(angle);

      // Create a gradient for each spike
      spikePaint.shader = LinearGradient(
        colors: [spikeColorStart, spikeColorEnd],
        begin: Alignment(
          (startX - center.dx) / maxSpikeLength,
          (startY - center.dy) / maxSpikeLength,
        ),
        end: Alignment(
          (endX - center.dx) / maxSpikeLength,
          (endY - center.dy) / maxSpikeLength,
        ),
      ).createShader(Rect.fromPoints(Offset(startX, startY), Offset(endX, endY)));

      // Draw custom spike shape (tapered)
      final Path path = Path();
      final double widthOffset = 1.6; // Tapering factor
      
      final double perpAngle = angle + math.pi / 2;
      final double offsetStartX = startX + widthOffset * math.cos(perpAngle);
      final double offsetStartY = startY + widthOffset * math.sin(perpAngle);
      final double offsetEndX = endX;
      final double offsetEndY = endY;
      final double offsetStart2X = startX - widthOffset * math.cos(perpAngle);
      final double offsetStart2Y = startY - widthOffset * math.sin(perpAngle);

      path.moveTo(offsetStartX, offsetStartY);
      path.lineTo(offsetEndX, offsetEndY);
      path.lineTo(offsetStart2X, offsetStart2Y);
      path.close();

      canvas.drawPath(path, spikePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// Dashed Border Painter for Company Logo Select UI
class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double gap;

  DashedBorderPainter({
    required this.color,
    this.strokeWidth = 1.5,
    this.gap = 5.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        const Radius.circular(16),
      ));

    final dashPath = Path();
    double distance = 0.0;
    for (final pathMetric in path.computeMetrics()) {
      while (distance < pathMetric.length) {
        dashPath.addPath(
          pathMetric.extractPath(distance, distance + gap),
          Offset.zero,
        );
        distance += gap * 2;
      }
    }
    canvas.drawPath(dashPath, paint);
  }

  @override
  bool shouldRepaint(covariant DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
