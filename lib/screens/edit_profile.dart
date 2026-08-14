import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _contactController = TextEditingController();
  final _companyNameController = TextEditingController();
  
  final _usernameFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();
  final _contactFocusNode = FocusNode();
  final _companyNameFocusNode = FocusNode();
  
  String? _profilePictureBase64;
  String? _companyLogoBase64;
  bool _isLoading = false;
  bool _isFetching = true;
  bool _isGoogleUser = false;
  bool _isCompanyEdited = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _contactController.dispose();
    _companyNameController.dispose();
    _usernameFocusNode.dispose();
    _emailFocusNode.dispose();
    _contactFocusNode.dispose();
    _companyNameFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUid = prefs.getString('user_uid');
      final user = FirebaseAuth.instance.currentUser;
      final uid = savedUid ?? user?.uid;

      if (uid == null || uid.isEmpty) {
        setState(() => _isFetching = false);
        return;
      }
      
      final snap = await FirebaseDatabase.instance.ref('users/$uid').get();
      if (snap.exists && snap.value != null) {
        final data = snap.value as Map;
        setState(() {
          _usernameController.text = data['username']?.toString() ?? user?.displayName ?? '';
          _emailController.text = data['email']?.toString() ?? user?.email ?? '';
          _contactController.text = data['contactNumber']?.toString() ?? '';
          _profilePictureBase64 = data['profile_picture']?.toString() ?? data['profile_photo']?.toString();
          
          _isGoogleUser = data['isGoogleUser'] == true;
          _isCompanyEdited = data['companyEdited'] == true;
          _companyNameController.text = data['companyName']?.toString() ?? '';
          _companyLogoBase64 = data['companyLogo']?.toString() ?? '';
          
          _isFetching = false;
        });
      } else {
        setState(() => _isFetching = false);
      }
    } catch (e) {
      debugPrint('Error loading user: $e');
      setState(() => _isFetching = false);
    }
  }

  void _pickImage() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 5),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Colors.blueGrey),
              title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                _processImagePick(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: Colors.blueGrey),
              title: const Text('Take a Photo', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                _processImagePick(ImageSource.camera);
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _processImagePick(ImageSource source) async {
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
          _profilePictureBase64 = base64Image;
        });
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  void _pickCompanyLogo() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 5),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Colors.blueGrey),
              title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                _processCompanyLogoPick(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: Colors.blueGrey),
              title: const Text('Take a Photo', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                _processCompanyLogoPick(ImageSource.camera);
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _processCompanyLogoPick(ImageSource source) async {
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
          _companyLogoBase64 = base64Image;
        });
      }
    } catch (e) {
      debugPrint('Error picking company logo: $e');
    }
  }

  Uint8List? _decodeBase64(String? base64Str) {
    if (base64Str == null || base64Str.isEmpty) return null;
    try {
      final cleanStr = base64Str.contains(',') ? base64Str.split(',').last : base64Str;
      return base64Decode(cleanStr);
    } catch (_) {
      return null;
    }
  }

  void _saveProfile() async {
    if (_isGoogleUser && !_isCompanyEdited) {
      final cName = _companyNameController.text.trim();
      if (cName.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Please enter your Company Name'),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
        return;
      }
      if (_companyLogoBase64 == null || _companyLogoBase64!.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Please select/upload a Company Logo'),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
        return;
      }
    }

    setState(() => _isLoading = true);
    
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUid = prefs.getString('user_uid');
      final user = FirebaseAuth.instance.currentUser;
      final uid = savedUid ?? user?.uid;

      if (uid != null && uid.isNotEmpty) {
        final username = _usernameController.text.trim();
        final email = _emailController.text.trim();
        final contact = _contactController.text.trim();

        // Update Auth Display Name
        if (user != null) {
          try {
            await user.updateDisplayName(username);
          } catch (_) {}
        }

        // Update Realtime Database
        final userRef = FirebaseDatabase.instance.ref('users/$uid');
        final Map<String, dynamic> dbUpdates = {
          'username': username,
          'email': email,
          'contactNumber': contact,
          if (_profilePictureBase64 != null) 'profile_picture': _profilePictureBase64,
          if (_profilePictureBase64 != null) 'profile_photo': _profilePictureBase64,
        };

        if (_isGoogleUser && !_isCompanyEdited) {
          dbUpdates['companyName'] = _companyNameController.text.trim();
          if (_companyLogoBase64 != null) {
            dbUpdates['companyLogo'] = _companyLogoBase64;
          }
          dbUpdates['companyEdited'] = true;
        }

        await userRef.update(dbUpdates);

        // Update SharedPreferences
        await prefs.setString('user_username', username);
        await prefs.setString('user_email', email);
        if (_profilePictureBase64 != null) {
          await prefs.setString('user_profile_picture', _profilePictureBase64!);
        }

        if (_isGoogleUser && !_isCompanyEdited) {
          final cName = _companyNameController.text.trim();
          await prefs.setString('user_company_name', cName);
          if (_companyLogoBase64 != null) {
            await prefs.setString('user_company_logo', _companyLogoBase64!);
          }
          await prefs.setBool('user_company_edited', true);
        }
      }
      
      setState(() => _isLoading = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white),
                const SizedBox(width: 12),
                const Expanded(child: Text('Profile updated successfully.')),
              ],
            ),
            backgroundColor: Colors.green.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
         ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text('Error saving profile: $e'), backgroundColor: Colors.red)
         );
      }
    }
  }

  InputDecoration _buildInputDecoration({
    required String hintText,
    required IconData icon,
    required Color primaryColor,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: Colors.blueGrey.shade400, fontSize: 14),
      prefixIcon: Icon(icon, color: Colors.blueGrey.shade400, size: 20),
      prefixIconConstraints: const BoxConstraints(minWidth: 44),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      filled: true,
      fillColor: Colors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: Colors.blueGrey.shade100.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: primaryColor,
          width: 1.8,
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    ImageProvider? bgImage;
    if (_profilePictureBase64 != null && _profilePictureBase64!.isNotEmpty) {
      try {
        bgImage = MemoryImage(base64Decode(_profilePictureBase64!));
      } catch (_) {}
    }

    if (bgImage == null) {
      final nameUri = Uri.encodeComponent(_usernameController.text.isNotEmpty ? _usernameController.text : 'User');
      bgImage = NetworkImage('https://ui-avatars.com/api/?name=$nameUri&background=random&size=200');
    }

    return CircleAvatar(
      radius: 55,
      backgroundColor: Colors.white,
      backgroundImage: bgImage,
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary; // Deep Orange
    final secondaryColor = Theme.of(context).colorScheme.secondary; // Amber

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Colors.blueGrey.shade800),
        title: Text(
          'Edit Profile',
          style: TextStyle(
            color: Colors.blueGrey.shade900,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // Background Blobs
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
            top: 300,
            right: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.amber.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
              child: Container(color: Colors.transparent),
            ),
          ),

          if (_isFetching)
            Center(child: CircularProgressIndicator(color: primaryColor))
          else
            SafeArea(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Profile Photo
                    Center(
                      child: GestureDetector(
                        onTap: _pickImage,
                        child: Column(
                          children: [
                            Stack(
                              alignment: Alignment.bottomRight,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: [primaryColor, secondaryColor],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                  child: _buildAvatar(),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.1),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      )
                                    ],
                                  ),
                                  child: Icon(Icons.camera_alt_rounded, size: 18, color: primaryColor),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Tap on the photo to change',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),

                    // Username
                    Text(
                      'Username',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.blueGrey.shade600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _usernameController,
                      focusNode: _usernameFocusNode,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _emailFocusNode.requestFocus(),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.blueGrey.shade900,
                      ),
                      decoration: _buildInputDecoration(
                        hintText: 'Enter username',
                        icon: Icons.person_outline_rounded,
                        primaryColor: primaryColor,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Email
                    Text(
                      'Email',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.blueGrey.shade600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _emailController,
                      focusNode: _emailFocusNode,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _contactFocusNode.requestFocus(),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.blueGrey.shade900,
                      ),
                      decoration: _buildInputDecoration(
                        hintText: 'Enter email address',
                        icon: Icons.mail_outline_rounded,
                        primaryColor: primaryColor,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Contact Number
                    Text(
                      'Contact Number',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.blueGrey.shade600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _contactController,
                      focusNode: _contactFocusNode,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => FocusScope.of(context).unfocus(),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.blueGrey.shade900,
                      ),
                      decoration: _buildInputDecoration(
                        hintText: 'Enter contact number',
                        icon: Icons.phone_outlined,
                        primaryColor: primaryColor,
                      ),
                    ),
                    if (_isGoogleUser) ...[
                      const SizedBox(height: 24),
                      Text(
                        'Company Name',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.blueGrey.shade600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _companyNameController,
                        focusNode: _companyNameFocusNode,
                        enabled: !_isCompanyEdited,
                        textInputAction: TextInputAction.next,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _isCompanyEdited ? Colors.blueGrey.shade500 : Colors.blueGrey.shade900,
                        ),
                        decoration: _buildInputDecoration(
                          hintText: 'Enter company name',
                          icon: Icons.business_outlined,
                          primaryColor: primaryColor,
                        ).copyWith(
                          filled: true,
                          fillColor: _isCompanyEdited ? Colors.blueGrey.shade50.withValues(alpha: 0.5) : Colors.white,
                          suffixIcon: _isCompanyEdited
                              ? Icon(Icons.lock_outline_rounded, color: Colors.blueGrey.shade300, size: 20)
                              : null,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Text(
                            'Company Logo',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.blueGrey.shade600,
                            ),
                          ),
                          if (_isCompanyEdited) ...[
                            const SizedBox(width: 8),
                            Icon(Icons.lock_outline_rounded, color: Colors.blueGrey.shade400, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              'Locked',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey.shade400,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: _isCompanyEdited ? null : _pickCompanyLogo,
                        child: Container(
                          height: 120,
                          decoration: BoxDecoration(
                            color: _isCompanyEdited ? Colors.blueGrey.shade50.withValues(alpha: 0.3) : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _isCompanyEdited
                                  ? Colors.blueGrey.shade200.withValues(alpha: 0.5)
                                  : Colors.blueGrey.shade100.withValues(alpha: 0.5),
                              width: 1.5,
                            ),
                          ),
                          child: () {
                            final logoBytes = _decodeBase64(_companyLogoBase64);
                            return logoBytes != null
                                ? Stack(
                                    children: [
                                      Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(12.0),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(12),
                                            child: Image.memory(
                                              logoBytes,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (!_isCompanyEdited)
                                        Positioned(
                                          right: 8,
                                          bottom: 8,
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: primaryColor,
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black.withValues(alpha: 0.1),
                                                  blurRadius: 4,
                                                  offset: const Offset(0, 2),
                                                )
                                              ],
                                            ),
                                            child: const Icon(Icons.edit_rounded, size: 16, color: Colors.white),
                                          ),
                                        ),
                                    ],
                                  )
                                : Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.add_photo_alternate_outlined,
                                          size: 40,
                                          color: _isCompanyEdited ? Colors.blueGrey.shade300 : primaryColor,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          _isCompanyEdited ? 'No Company Logo Set' : 'Tap to upload Company Logo',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.blueGrey.shade500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                          }(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),

                    // Save Changes Button
                    SizedBox(
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _saveProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 4,
                          shadowColor: primaryColor.withValues(alpha: 0.4),
                        ),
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
                                'Save Changes',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
