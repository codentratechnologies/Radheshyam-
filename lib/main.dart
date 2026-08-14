import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'auth/login_page.dart';
import 'auth/signup_page.dart';
import 'auth/mail_verification_page.dart';
import 'screens/main_shell.dart';
import 'screens/note_page.dart';
import 'screens/subscription_page.dart';
import 'screens/subscription_done_page.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('Firebase initialization warning: $e');
  }

  // Initialize Google Sign-In (required for google_sign_in v7.x)
  await GoogleSignIn.instance.initialize();

  final prefs = await SharedPreferences.getInstance();
  final bool isLoggedIn = prefs.getBool('isLoggedIn') ?? false;

  runApp(MyApp(isLoggedIn: isLoggedIn));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;

  const MyApp({super.key, required this.isLoggedIn});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Radhe Shyam',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepOrange,
          primary: Colors.deepOrange,
          secondary: Colors.amber,
        ),
        useMaterial3: true,
      ),
      home: isLoggedIn ? const MainShell() : const LoginPage(),
      routes: {
        '/login': (context) => const LoginPage(),
        '/home': (context) => const MainShell(),
        '/signup': (context) => const SignupPage(),
        '/mail_verification': (context) => const MailVerificationPage(),
        '/notes': (context) => const NotePage(),
        '/subscription': (context) => const SubscriptionPage(),
        '/subscription_done': (context) => const SubscriptionDonePage(),
      },
    );
  }
}
