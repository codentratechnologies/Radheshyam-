import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../utils/subscription_manager.dart';

class SubscriptionPage extends StatefulWidget {
  const SubscriptionPage({super.key});

  @override
  State<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends State<SubscriptionPage> {
  bool _isProcessing = false;
  String _processingStep = '';
  late Razorpay _razorpay;

  // Razorpay Constants Configuration
  static const String _razorpayKeyId = 'rzp_live_SvtziXEwcJYP5m'; // Default live key ID

  String _currentKeyId = _razorpayKeyId;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _currentKeyId = prefs.getString('razorpay_key_id') ?? _razorpayKeyId;
      });
    } catch (_) {}
  }

  Future<void> _showKeyConfigDialog() async {
    final keyController = TextEditingController(text: _currentKeyId);

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Icon(Icons.settings_suggest_rounded, color: Colors.deepOrange, size: 28),
              const SizedBox(width: 10),
              const Text(
                'Developer Config',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Configure your Razorpay Key ID for one-time payments.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: keyController,
                  decoration: const InputDecoration(
                    labelText: 'Razorpay Key ID',
                    hintText: 'rzp_live_... or rzp_test_...',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.key),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('razorpay_key_id', keyController.text.trim());

                setState(() {
                  _currentKeyId = keyController.text.trim();
                });

                navigator.pop();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Razorpay settings saved successfully!'),
                    backgroundColor: Colors.green,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleLogout() async {
    try {
      final navigator = Navigator.of(context);
      final prefs = await SharedPreferences.getInstance();
      final savedUid = prefs.getString('user_uid');
      final user = FirebaseAuth.instance.currentUser;
      final uid = savedUid ?? user?.uid;
      
      if (uid != null && uid.isNotEmpty) {
        final DatabaseReference userRef = FirebaseDatabase.instance.ref('users/$uid');
        await userRef.child('activeDeviceId').set(null);
      }
      await FirebaseAuth.instance.signOut();
      await prefs.clear();
      navigator.pushNamedAndRemoveUntil('/login', (route) => false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error logging out: $e')),
        );
      }
    }
  }

  Future<void> _startPayment() async {
    setState(() {
      _isProcessing = true;
      _processingStep = 'Creating secure transaction...';
    });

    // Prefill details dynamically
    String name = 'User';
    String email = 'user@example.com';
    String contact = '9876543210';
    try {
      final prefs = await SharedPreferences.getInstance();
      name = prefs.getString('user_username') ?? name;
      email = prefs.getString('user_email') ?? email;
      contact = prefs.getString('user_contact') ?? contact;
    } catch (_) {}

    var options = {
      'key': _currentKeyId,
      'amount': 19900, // ₹199 in paisa
      'currency': 'INR',
      'name': 'Radhe Shyam',
      'description': 'Lifetime Pro Access One-Time Payment',
      'prefill': {
        'name': name,
        'contact': contact,
        'email': email,
      },
      'theme': {
        'color': '#FF5722' // Deep Orange theme color
      }
    };

    try {
      debugPrint("=== RAZORPAY CHECKOUT INITIATED ===");
      debugPrint("Key ID: $_currentKeyId");
      debugPrint("Checkout Mode: One-Time Order Payment");
      debugPrint("Amount: ₹199 (19900 paisa)");
      debugPrint("Prefilled customer details: Name: $name, Email: $email, Contact: $contact");
      debugPrint("Options: $options");
      debugPrint("===================================");

      _razorpay.open(options);
      setState(() {
        _isProcessing = false;
      });
    } catch (e, stacktrace) {
      debugPrint("=== RAZORPAY LAUNCH EXCEPTION ===");
      debugPrint("Exception: $e");
      debugPrint("Stacktrace: $stacktrace");
      debugPrint("=================================");

      setState(() {
        _isProcessing = false;
      });
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.error_outline, color: Colors.red.shade600),
                const SizedBox(width: 8),
                const Text('SDK Launch Error'),
              ],
            ),
            content: Text('Failed to open Razorpay payment gateway: $e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              )
            ],
          ),
        );
      }
    }
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) async {
    debugPrint("=== RAZORPAY PAYMENT SUCCESS ===");
    debugPrint("Payment ID: ${response.paymentId}");
    debugPrint("Order ID: ${response.orderId}");
    debugPrint("Signature: ${response.signature}");
    debugPrint("================================");

    setState(() {
      _isProcessing = true;
      _processingStep = 'Completing subscription...';
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      if (response.paymentId != null) {
        await prefs.setString('razorpay_payment_id', response.paymentId!);
      }
    } catch (_) {}
    
    await SubscriptionManager.subscribe();
    
    setState(() {
      _isProcessing = false;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payment Successful! ID: ${response.paymentId}'),
          backgroundColor: Colors.green.shade600,
        ),
      );

      Navigator.of(context).pushReplacementNamed(
        '/subscription_done',
        arguments: {
          'planName': 'Lifetime Pro Access',
          'price': '199',
          'billingPeriod': 'one-time',
        },
      );
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    debugPrint("=== RAZORPAY PAYMENT FAILURE ===");
    debugPrint("Error Code: ${response.code}");
    debugPrint("Error Message: ${response.message}");
    debugPrint("=================================");

    setState(() {
      _isProcessing = false;
    });
    
    if (mounted) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.error_outline, color: Colors.red.shade600),
              const SizedBox(width: 8),
              const Text('Payment Failed'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('An error occurred during payment processing.'),
              const SizedBox(height: 12),
              Text(
                'Error Code: ${response.code}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                'Details: ${response.message ?? "No additional details provided."}',
                style: TextStyle(color: Colors.red.shade800, fontSize: 13),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    debugPrint("=== RAZORPAY EXTERNAL WALLET ===");
    debugPrint("Wallet Name: ${response.walletName}");
    debugPrint("================================");

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('External Wallet Selected: ${response.walletName}'),
          backgroundColor: Colors.blue.shade600,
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
      appBar: AppBar(
        title: Text(
          'Upgrade to Premium',
          style: TextStyle(
            color: Colors.blueGrey.shade900,
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_suggest_rounded, color: Colors.deepOrange),
            tooltip: 'Configure Razorpay Settings',
            onPressed: _showKeyConfigDialog,
          ),
          TextButton.icon(
            onPressed: _handleLogout,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Log out', style: TextStyle(fontWeight: FontWeight.bold)),
            style: TextButton.styleFrom(
              foregroundColor: Colors.red.shade600,
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          )
        ],
      ),
      body: Stack(
        children: [
          // Background blobs
          Positioned(
            top: -40,
            left: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.deepOrange.withValues(alpha: 0.1),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            right: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.amber.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
              child: Container(color: Colors.transparent),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  // Premium Icon Badge
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(alpha: 0.15),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: ShaderMask(
                        shaderCallback: (bounds) => LinearGradient(
                          colors: [primaryColor, secondaryColor],
                        ).createShader(bounds),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          size: 48,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Unlock Radhe Shyam Pro',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: Colors.blueGrey.shade900,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Create unlimited estimates, custom PDF reports, and sync your data in the cloud.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.blueGrey.shade500,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Plans Section
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Features list
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.blueGrey.shade100, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _buildFeatureRow('Unlimited Quotations', 'Unlock unlimited quotations (After 20 quotation your first quotation will be deleted)'),
                            const Divider(height: 24),
                            _buildFeatureRow('Unlimited Notes', 'Unlock unlimited notes (After 10 notes your first note will be deleted)'),
                            const Divider(height: 24),
                            _buildFeatureRow('Client database', 'Store contact information and logos for easy access'),
                            const Divider(height: 24),
                            _buildFeatureRow('Premium PDF styles', 'Generate stunning branded summaries for clients'),
                            const Divider(height: 24),
                            _buildFeatureRow('Real-time Cloud Sync', 'Automatic cloud database backup and multi-device support'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Plan Choice Details Box
                      _buildPlanDetailsBox(primaryColor, secondaryColor),
                      const SizedBox(height: 32),

                      // Checkout Trigger Button
                      ElevatedButton(
                        onPressed: _startPayment,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 8,
                          shadowColor: primaryColor.withValues(alpha: 0.4),
                        ),
                        child: const Text(
                          'Proceed to Checkout',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'One-time payment. Lifetime usage terms apply.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.blueGrey.shade400,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Full-screen loading spinner
          if (_isProcessing)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.7),
                child: Center(
                  child: Card(
                    margin: const EdgeInsets.symmetric(horizontal: 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(
                            strokeWidth: 3.5,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.deepOrange),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Processing Payment',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.blueGrey.shade900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _processingStep,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.blueGrey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFeatureRow(String title, String subtitle) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.check_rounded,
            size: 16,
            color: primaryColor,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.blueGrey.shade800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.blueGrey.shade400,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlanDetailsBox(Color primaryColor, Color secondaryColor) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [
            primaryColor.withValues(alpha: 0.08),
            secondaryColor.withValues(alpha: 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: primaryColor.withValues(alpha: 0.25), width: 1.5),
      ),
      padding: const EdgeInsets.all(24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'LIFETIME ACCESS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: primaryColor,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'One-Time Subscription',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Colors.blueGrey.shade800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pay once, enjoy forever',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.blueGrey.shade500,
                ),
              ),
            ],
          ),
          Text(
            '₹199',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              color: Colors.blueGrey.shade900,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}
