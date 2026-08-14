import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../utils/device_utils.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isPasswordObscure = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  double _buttonScale = 1.0;
  double _googleButtonScale = 1.0;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleSignIn() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      final input = _usernameController.text.trim();
      final password = _passwordController.text;
      String email = input;

      final projectId = FirebaseAuth.instance.app.options.projectId;
      final currentUserBefore = FirebaseAuth.instance.currentUser;

      debugPrint("=== START OF SIGN-IN ATTEMPT ===");
      debugPrint("Firebase Project ID: '$projectId'");
      debugPrint("Current Firebase User: '${currentUserBefore?.uid ?? "None"}'");
      debugPrint("Entered input (email/username): '$input'");
      debugPrint("Entered password: '$password'");

      try {
        // If it's a username (no '@'), search database for corresponding email
        if (!input.contains('@')) {
          final ref = FirebaseDatabase.instance.ref('users');
          final query = ref.orderByChild('username').equalTo(input);
          debugPrint("Database Path Queried: 'users' (Filtering by child 'username' equal to '$input')");
          final snapshot = await query.get();

          if (snapshot.exists && snapshot.value != null) {
            debugPrint("Query Result: MATCH FOUND");
            final dynamic rawValue = snapshot.value;
            if (rawValue is Map) {
              final users = rawValue;
              final uid = users.keys.first.toString();
              final dynamic rawUserMap = users[uid];
              if (rawUserMap is Map) {
                final userMap = rawUserMap;
                email = userMap['email']?.toString() ?? '';
                debugPrint("Matched User Data (DB): $userMap");
                debugPrint("Found username mapping in DB: email is '$email'");
              }
            }
          } else {
            debugPrint("Query Result: NO RECORD FOUND");
            throw FirebaseAuthException(
              code: 'user-not-found',
              message: 'No user found for that username.',
            );
          }
        }

        if (email.isEmpty) {
          throw FirebaseAuthException(
            code: 'invalid-email',
            message: 'Email address is empty.',
          );
        }

        debugPrint("Attempting Firebase Auth sign-in with email: '$email'");
        final UserCredential userCredential = await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: email, password: password);

        final user = userCredential.user;
        if (user != null) {
          debugPrint("Firebase Auth sign-in succeeded for UID: ${user.uid}");
          debugPrint("Authentication Result: SUCCESS (Firebase Auth)");

          // Resolve database UID by querying users node by email
          String dbUid = user.uid;
          try {
            final emailQuery = FirebaseDatabase.instance.ref('users').orderByChild('email').equalTo(email);
            final querySnap = await emailQuery.get();
            if (querySnap.exists && querySnap.value != null) {
              final dynamic rawValue = querySnap.value;
              if (rawValue is Map) {
                dbUid = rawValue.keys.first.toString();
                debugPrint("Resolved DB UID from email query: '$dbUid' (instead of Auth UID: '${user.uid}')");
              }
            }
          } catch (e) {
            debugPrint("Error resolving DB UID via email: $e");
          }

          // Fetch additional details from Realtime Database
          final DatabaseReference userRef = FirebaseDatabase.instance.ref('users/$dbUid');
          debugPrint("Database Path Queried: 'users/$dbUid'");
          final snapshot = await userRef.get();
          
          String username = user.displayName ?? '';
          String contact = '';
          String companyName = '';
          String companyLogo = '';
          bool isSubscribed = false;
          String? dbActiveDeviceId;
          
          if (snapshot.exists) {
            final data = snapshot.value as Map?;
            if (data != null) {
              debugPrint("Query Result (User Details): $data");
              username = data['username'] ?? username;
              contact = data['contactNumber'] ?? '';
              companyName = data['companyName'] ?? '';
              companyLogo = data['companyLogo'] ?? '';
              isSubscribed = data['isSubscribed'] ?? false;
              dbActiveDeviceId = data['activeDeviceId']?.toString();
            }
          }

          final currentDeviceId = await DeviceUtils.getOrCreateDeviceId();
          debugPrint("Device ID session validation - Current: '$currentDeviceId', Active in DB: '$dbActiveDeviceId'");
          if (dbActiveDeviceId != null && dbActiveDeviceId.isNotEmpty && dbActiveDeviceId != currentDeviceId) {
            await FirebaseAuth.instance.signOut();
            setState(() {
              _isLoading = false;
            });
            if (!mounted) return;
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (context) {
                return AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  title: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.deepOrange, size: 28),
                      const SizedBox(width: 10),
                      const Text('Already Logged In', style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  content: const Text(
                    'This account is already logged in on another device. Please log out from that device first.',
                    style: TextStyle(fontSize: 14),
                  ),
                  actions: [
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepOrange,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Okay'),
                    ),
                  ],
                );
              },
            );
            return;
          }

          // Update activeDeviceId in Database
          await userRef.child('activeDeviceId').set(currentDeviceId);

          final Map? data = snapshot.exists ? snapshot.value as Map? : null;
          final bool isGoogleUser = data?['isGoogleUser'] == true;
          final bool companyEdited = data?['companyEdited'] == true;

          // Save login state in SharedPreferences
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('isLoggedIn', true);
          await prefs.setString('user_uid', dbUid);
          await prefs.setString('user_email', email);
          await prefs.setString('user_username', username);
          await prefs.setString('user_contact', contact);
          await prefs.setString('user_company_name', companyName);
          await prefs.setString('user_company_logo', companyLogo);
          await prefs.setBool('isSubscribed', isSubscribed);
          await prefs.setBool('user_is_google_user', isGoogleUser);
          await prefs.setBool('user_company_edited', companyEdited);

          if (!mounted) return;

          setState(() {
            _isLoading = false;
          });

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Welcome back, $username!'),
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

          Navigator.of(context).pushReplacementNamed('/home');
        }
      } on FirebaseAuthException catch (e) {
        debugPrint("FirebaseAuthException caught during standard Auth sign-in: Code: '${e.code}', Message: '${e.message}'");
        debugPrint("Attempting Realtime Database verification fallback...");

        try {
          final ref = FirebaseDatabase.instance.ref('users');
          Query query;
          if (input.contains('@')) {
            query = ref.orderByChild('email').equalTo(input);
            debugPrint("Database Path Queried: 'users' (Filtering by child 'email' equal to '$input')");
          } else {
            query = ref.orderByChild('username').equalTo(input);
            debugPrint("Database Path Queried: 'users' (Filtering by child 'username' equal to '$input')");
          }

          final snapshot = await query.get();
          debugPrint("Database snapshot exists: ${snapshot.exists}");
          if (snapshot.exists && snapshot.value != null) {
            final dynamic rawValue = snapshot.value;
            if (rawValue is Map) {
              final users = rawValue;
              final uid = users.keys.first.toString();
              final dynamic rawUserMap = users[uid];
              if (rawUserMap is Map) {
                final userMap = rawUserMap;
                debugPrint("Query Result (Matched User Record): $userMap");

                final dbEmail = userMap['email']?.toString() ?? '';
                final dbUsername = userMap['username']?.toString() ?? '';
                final dbPassword = userMap['password']?.toString() ?? '';

                debugPrint("Firebase Database matching record details:");
                debugPrint("Firebase email: '$dbEmail'");
                debugPrint("Firebase username: '$dbUsername'");
                debugPrint("Firebase password: '$dbPassword'");

                if (dbPassword.isNotEmpty && dbPassword == password) {
                  debugPrint("Database plain-text password verification succeeded!");
                  debugPrint("Authentication Result: SUCCESS (Realtime Database Fallback)");
                  
                  String contact = userMap['contactNumber']?.toString() ?? '';
                  String companyName = userMap['companyName']?.toString() ?? '';
                  String companyLogo = userMap['companyLogo']?.toString() ?? '';
                  bool isSubscribed = userMap['isSubscribed'] ?? false;
                  String? dbActiveDeviceId = userMap['activeDeviceId']?.toString();
                  bool companyEdited = userMap['companyEdited'] == true;

                  final currentDeviceId = await DeviceUtils.getOrCreateDeviceId();
                  debugPrint("Device ID session validation - Current: '$currentDeviceId', Active in DB: '$dbActiveDeviceId'");

                  if (dbActiveDeviceId != null && dbActiveDeviceId.isNotEmpty && dbActiveDeviceId != currentDeviceId) {
                    setState(() {
                      _isLoading = false;
                    });
                    if (!mounted) return;
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) {
                        return AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          title: Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: Colors.deepOrange, size: 28),
                              const SizedBox(width: 10),
                              const Text('Already Logged In', style: TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                          content: const Text(
                            'This account is already logged in on another device. Please log out from that device first.',
                            style: TextStyle(fontSize: 14),
                          ),
                          actions: [
                            ElevatedButton(
                              onPressed: () => Navigator.pop(context),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.deepOrange,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Okay'),
                            ),
                          ],
                        );
                      },
                    );
                    return;
                  }

                  // Update activeDeviceId in Database
                  await FirebaseDatabase.instance.ref('users/$uid/activeDeviceId').set(currentDeviceId);

                  // Save login state in SharedPreferences
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('isLoggedIn', true);
                  await prefs.setString('user_uid', uid);
                  await prefs.setString('user_email', dbEmail);
                  await prefs.setString('user_username', dbUsername);
                  await prefs.setString('user_contact', contact);
                  await prefs.setString('user_company_name', companyName);
                  await prefs.setString('user_company_logo', companyLogo);
                  await prefs.setBool('isSubscribed', isSubscribed);
                  await prefs.setBool('user_is_google_user', false);
                  await prefs.setBool('user_company_edited', companyEdited);

                  if (!mounted) return;

                  setState(() {
                    _isLoading = false;
                  });

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          const Icon(Icons.check_circle, color: Colors.white),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text('Welcome back, $dbUsername!'),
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

                  Navigator.of(context).pushReplacementNamed('/home');
                  return;
                } else {
                  debugPrint("Database password mismatch or password field empty in database.");
                }
              }
            }
          } else {
            debugPrint("Query Result: NO RECORD FOUND");
          }
        } catch (dbErr) {
          debugPrint("Exception during database fallback validation: $dbErr");
        }

        setState(() {
          _isLoading = false;
        });
        String message = 'Invalid username/email or password.';
        if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-credential') {
          message = 'Invalid username/email or password.';
        } else if (e.code == 'invalid-email') {
          message = 'Please enter a valid email address.';
        } else if (e.code == 'user-disabled') {
          message = 'This user account has been disabled.';
        }

        debugPrint("Authentication Result: FAILURE");
        debugPrint("Authentication failed. Reason: $message (Firebase Auth Exception code: ${e.code})");
        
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
        debugPrint("Authentication Result: FAILURE");
        debugPrint("General exception caught during login: $e");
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

  void _handleGoogleSignIn() async {
    setState(() {
      _isGoogleLoading = true;
    });

    try {
      // Use new google_sign_in v7 API — throws on cancellation, does not return null
      final GoogleSignInAccount googleUser =
          await GoogleSignIn.instance.authenticate();

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      // In v7, only idToken is available by default (no accessToken without scopes)
      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final user = userCredential.user;

      if (user != null) {
        // Resolve database UID by querying users node by email
        String dbUid = user.uid;
        final email = user.email ?? googleUser.email;
        try {
          final emailQuery = FirebaseDatabase.instance.ref('users').orderByChild('email').equalTo(email);
          final querySnap = await emailQuery.get();
          if (querySnap.exists && querySnap.value != null) {
            final dynamic rawValue = querySnap.value;
            if (rawValue is Map) {
              dbUid = rawValue.keys.first.toString();
              debugPrint("Resolved DB UID from email query for Google login: '$dbUid' (instead of Auth UID: '${user.uid}')");
            }
          }
        } catch (e) {
          debugPrint("Error resolving DB UID via email for Google login: $e");
        }

        // Fetch or create user record in Realtime Database
        final DatabaseReference userRef = FirebaseDatabase.instance.ref('users/$dbUid');
        final snapshot = await userRef.get();

        String username = user.displayName ?? googleUser.displayName ?? '';
        String contact = user.phoneNumber ?? '';
        String companyName = 'Google Account';
        String companyLogo = 'logo_firm_header.png';
        bool isSubscribed = false;
        String? dbActiveDeviceId;

        if (snapshot.exists) {
          final data = snapshot.value as Map?;
          if (data != null) {
            username = data['username'] ?? username;
            contact = data['contactNumber'] ?? contact;
            companyName = data['companyName'] ?? companyName;
            companyLogo = data['companyLogo'] ?? companyLogo;
            isSubscribed = data['isSubscribed'] ?? false;
            dbActiveDeviceId = data['activeDeviceId']?.toString();
          }
        }

        final currentDeviceId = await DeviceUtils.getOrCreateDeviceId();
        if (dbActiveDeviceId != null && dbActiveDeviceId.isNotEmpty && dbActiveDeviceId != currentDeviceId) {
          await FirebaseAuth.instance.signOut();
          await GoogleSignIn.instance.signOut();
          setState(() {
            _isGoogleLoading = false;
          });
          if (!mounted) return;
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (context) {
              return AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                title: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.deepOrange, size: 28),
                    const SizedBox(width: 10),
                    const Text('Already Logged In', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                content: const Text(
                  'This account is already logged in on another device. Please log out from that device first.',
                  style: TextStyle(fontSize: 14),
                ),
                actions: [
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Okay'),
                  ),
                ],
              );
            },
          );
          return;
        }

        if (!snapshot.exists) {
          // Set new Google user info in database
          await userRef.set({
            'username': username,
            'email': email,
            'contactNumber': contact,
            'companyName': companyName,
            'companyLogo': companyLogo,
            'isSubscribed': false,
            'isGoogleUser': true,
            'activeDeviceId': currentDeviceId,
            'createdAt': ServerValue.timestamp,
          });
        } else {
          // Update the active device ID in Firebase Realtime Database
          await userRef.child('activeDeviceId').set(currentDeviceId);
        }

        final bool companyEdited = snapshot.exists && (snapshot.value as Map?)?['companyEdited'] == true;

        // Save login state in SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('isLoggedIn', true);
        await prefs.setString('user_uid', dbUid);
        await prefs.setString('user_email', email);
        await prefs.setString('user_username', username);
        await prefs.setString('user_contact', contact);
        await prefs.setString('user_company_name', companyName);
        await prefs.setString('user_company_logo', companyLogo);
        await prefs.setBool('isSubscribed', isSubscribed);
        await prefs.setBool('user_is_google_user', true);
        await prefs.setBool('user_company_edited', companyEdited);

        if (!mounted) return;

        setState(() {
          _isGoogleLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Welcome, $username! Signed in with Google.'),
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

        Navigator.of(context).pushReplacementNamed('/home');
      }
    } catch (e) {
      setState(() {
        _isGoogleLoading = false;
      });
      if (!mounted) return;

      // Do not show an error if the user manually cancelled the Google Sign-in flow
      final isCancelled = (e is GoogleSignInException &&
              e.code == GoogleSignInExceptionCode.canceled) ||
          (e is PlatformException &&
              (e.code == 'sign_in_canceled' || e.code == 'canceled')) ||
          e.toString().contains('GoogleSignInExceptionCode.canceled') ||
          e.toString().contains('sign_in_canceled');

      if (isCancelled) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(child: Text('Google Sign-In failed: ${e.toString()}')),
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
              onTap: () => FocusScope.of(context).unfocus(), // Dismiss keyboard on background tap
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 36),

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
                                color: Colors.orange.withValues(alpha: 0.12),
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

                      // Title Text
                      Text(
                        'Log in to your account',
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
                                    _buildInputLabel('Username or Email', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _usernameController,
                                      keyboardType: TextInputType.emailAddress,
                                      textInputAction: TextInputAction.next,
                                      autovalidateMode: AutovalidateMode.onUserInteraction,
                                      style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 16),
                                      decoration: _buildInputDecoration(
                                        hintText: 'Enter username or email',
                                        prefixIcon: Icons.person_outline_rounded,
                                      ),
                                      validator: (value) {
                                        if (value == null || value.trim().isEmpty) {
                                          return 'Username or email is required';
                                        }
                                        final trimmed = value.trim();
                                        if (trimmed.contains('@')) {
                                          final emailRegExp = RegExp(
                                              r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
                                          if (!emailRegExp.hasMatch(trimmed)) {
                                            return 'Enter a valid email address';
                                          }
                                        } else {
                                          if (trimmed.length < 3) {
                                            return 'Username must be at least 3 characters';
                                          }
                                        }
                                        return null;
                                      },
                                    ),

                                    const SizedBox(height: 20),

                                    // Password Field
                                    _buildInputLabel('Password', isRequired: true),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _passwordController,
                                      obscureText: _isPasswordObscure,
                                      textInputAction: TextInputAction.done,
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
                                      onFieldSubmitted: (_) => _handleSignIn(),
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

                                    const SizedBox(height: 16),

                                    // Forgot Password Link
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: InkWell(
                                        onTap: () {
                                          Navigator.of(context).pushNamed('/mail_verification');
                                        },
                                        borderRadius: BorderRadius.circular(4),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 2.0),
                                          child: Text(
                                            'Forgot password?',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              color: primaryColor,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 36),

                                    // Premium Animated Sign In Button
                                    GestureDetector(
                                      onTapDown: (_) => setState(() => _buttonScale = 0.96),
                                      onTapUp: (_) => setState(() => _buttonScale = 1.0),
                                      onTapCancel: () => setState(() => _buttonScale = 1.0),
                                      onTap: _isLoading ? null : _handleSignIn,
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
                                                    'Log in',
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

                                    const SizedBox(height: 20),

                                    // OR divider
                                    Row(
                                      children: [
                                        Expanded(child: Divider(color: Colors.blueGrey.shade200, thickness: 1)),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                          child: Text(
                                            'OR',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.blueGrey.shade400,
                                            ),
                                          ),
                                        ),
                                        Expanded(child: Divider(color: Colors.blueGrey.shade200, thickness: 1)),
                                      ],
                                    ),

                                    const SizedBox(height: 20),

                                    // Google Sign In Button
                                    GestureDetector(
                                      onTapDown: (_) => setState(() => _googleButtonScale = 0.96),
                                      onTapUp: (_) => setState(() => _googleButtonScale = 1.0),
                                      onTapCancel: () => setState(() => _googleButtonScale = 1.0),
                                      onTap: _isGoogleLoading ? null : _handleGoogleSignIn,
                                      child: AnimatedScale(
                                        scale: _googleButtonScale,
                                        duration: const Duration(milliseconds: 100),
                                        curve: Curves.easeOut,
                                        child: Container(
                                          height: 56,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(
                                              color: Colors.blueGrey.shade200,
                                              width: 1.2,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(alpha: 0.04),
                                                blurRadius: 10,
                                                offset: const Offset(0, 4),
                                              ),
                                            ],
                                          ),
                                          child: Center(
                                            child: _isGoogleLoading
                                                ? const SizedBox(
                                                    width: 24,
                                                    height: 24,
                                                    child: CircularProgressIndicator(
                                                      color: Colors.deepOrange,
                                                      strokeWidth: 2.5,
                                                    ),
                                                  )
                                                : Row(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      Image.network(
                                                        'https://www.gstatic.com/images/branding/googleg/1x/googleg_standard_color_128dp.png',
                                                        height: 24,
                                                        width: 24,
                                                        errorBuilder: (context, error, stackTrace) {
                                                          return const Icon(Icons.g_mobiledata, size: 28, color: Colors.blue);
                                                        },
                                                      ),
                                                      const SizedBox(width: 12),
                                                      const Text(
                                                        'Sign in with Google',
                                                        style: TextStyle(
                                                          fontSize: 16,
                                                          fontWeight: FontWeight.w600,
                                                          color: Color(0xFF37474F),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 24),

                                    // Sign Up Option
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          "Don't have an account? ",
                                          style: TextStyle(
                                            fontSize: 15,
                                            color: Colors.blueGrey.shade600,
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () {
                                            Navigator.of(context).pushNamed('/signup');
                                          },
                                          borderRadius: BorderRadius.circular(4),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6.0,
                                              vertical: 4.0,
                                            ),
                                            child: Text(
                                              'Sign up',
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
    final double radius = size.width / 8; // central hub circle
    final double innerSpikeRadius = radius * 1.35; // gap before spikes start
    final double outerSpikeRadius = size.width * 0.44; // outward spike limit

    // Central hub paint
    final centerPaint = Paint()
      ..color = centerColor
      ..style = PaintingStyle.fill;

    // Draw central hub
    canvas.drawCircle(center, radius, centerPaint);

    // Spikes paint (36 rays)
    const int spikeCount = 36;
    for (int i = 0; i < spikeCount; i++) {
      final double angle = (i * 360 / spikeCount) * math.pi / 180;
      final double cosAngle = math.cos(angle);
      final double sinAngle = math.sin(angle);

      final startOffset = Offset(
        center.dx + innerSpikeRadius * cosAngle,
        center.dy + innerSpikeRadius * sinAngle,
      );
      final endOffset = Offset(
        center.dx + outerSpikeRadius * cosAngle,
        center.dy + outerSpikeRadius * sinAngle,
      );

      final spikePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [spikeColorStart, spikeColorEnd],
          begin: Alignment.center,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromPoints(startOffset, endOffset));

      canvas.drawLine(startOffset, endOffset, spikePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
