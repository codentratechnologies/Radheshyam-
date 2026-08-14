import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import '../widgets/global_footer.dart';
import '../widgets/global_header.dart';
import '../utils/subscription_manager.dart';
import '../utils/device_utils.dart';
import 'home_page.dart';
import 'quotation_page.dart';
import 'customer_page.dart';
import 'profile_page.dart';
import 'edit_profile.dart';
  
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  bool _isSubscribed = true;
  @override
  void initState() {
    super.initState();
    _checkSubscriptionStatus();
    _checkGoogleProfileUpdate();
    _checkDeviceSession();
  }

  void _checkDeviceSession() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('user_uid');
    if (uid != null && uid.isNotEmpty) {
      final currentDeviceId = await DeviceUtils.getOrCreateDeviceId();
      final userRef = FirebaseDatabase.instance.ref('users/$uid/activeDeviceId');
      final snapshot = await userRef.get();
      if (!snapshot.exists || snapshot.value == null || snapshot.value.toString().isEmpty) {
        // Silently register this device if no device is registered yet
        await userRef.set(currentDeviceId);
      } else {
        final dbDeviceId = snapshot.value.toString();
        if (dbDeviceId != currentDeviceId) {
          // Silently sign out if another device is registered, without showing a dialog
          _silentlyLogout();
        }
      }
    }
  }

  void _silentlyLogout() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isLoggedIn', false);
    await prefs.remove('user_uid');
    await prefs.remove('user_email');
    await prefs.remove('user_username');
    await prefs.remove('user_contact');
    await prefs.remove('user_company_name');
    await prefs.remove('user_company_logo');
    await prefs.remove('user_profile_picture');

    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
  }

  Future<void> _checkGoogleProfileUpdate() async {
    final prefs = await SharedPreferences.getInstance();
    final bool isGoogleUser = prefs.getBool('user_is_google_user') ?? false;
    final bool companyEdited = prefs.getBool('user_company_edited') ?? false;

    if (isGoogleUser && !companyEdited) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (context) => const EditProfilePage()),
          );
        }
      });
    }
  }

  Future<void> _checkSubscriptionStatus() async {
    final localSub = await SubscriptionManager.isSubscribedLocal();
    if (mounted) {
      setState(() {
        _isSubscribed = localSub;
      });
    }

    final remoteSub = await SubscriptionManager.checkSubscriptionRemote();
    if (mounted && remoteSub != localSub) {
      setState(() {
        _isSubscribed = remoteSub;
      });
    }
  }

  Future<void> _navigateToTab(int index) async {
    if (!_isSubscribed && index != 0) {
      final result = await Navigator.of(context).pushNamed('/subscription');
      if (result == true || await SubscriptionManager.isSubscribedLocal()) {
        _checkSubscriptionStatus();
      }
      return;
    }
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      HomePage(
        key: const ValueKey<int>(0),
        onTabChanged: _navigateToTab,
      ),
      const QuotationPage(key: ValueKey<int>(1)),
      const CustomerPage(key: ValueKey<int>(2)),
      const ProfilePage(key: ValueKey<int>(3)),
    ];

    return Scaffold(
      appBar: GlobalHeader(selectedIndex: _selectedIndex),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                ),
              ),
              child: child,
            ),
          );
        },
        layoutBuilder: (Widget? currentChild, List<Widget> previousChildren) {
          return Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: <Widget>[
              ...previousChildren,
              if (currentChild != null) currentChild,
            ],
          );
        },
        child: pages[_selectedIndex],
      ),
      bottomNavigationBar: GlobalFooter(
        selectedIndex: _selectedIndex,
        onTap: _navigateToTab,
      ),
    );
  }
}
