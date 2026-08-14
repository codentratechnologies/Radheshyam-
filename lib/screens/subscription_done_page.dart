import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class SubscriptionDonePage extends StatefulWidget {
  const SubscriptionDonePage({super.key});

  @override
  State<SubscriptionDonePage> createState() => _SubscriptionDonePageState();
}

class _SubscriptionDonePageState extends State<SubscriptionDonePage> with TickerProviderStateMixin {
  late AnimationController _checkController;
  late Animation<double> _checkScaleAnimation;
  late Animation<double> _checkRotateAnimation;

  late AnimationController _confettiController;

  @override
  void initState() {
    super.initState();

    // Checkmark animation: scale up and rotate slightly
    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _checkScaleAnimation = CurvedAnimation(
      parent: _checkController,
      curve: Curves.elasticOut,
    );
    _checkRotateAnimation = Tween<double>(begin: -0.2, end: 0.0).animate(
      CurvedAnimation(
        parent: _checkController,
        curve: Curves.easeOutCubic,
      ),
    );

    // Confetti animation controller: infinite loop or single fire
    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();

    // Trigger checkmark animation after a brief delay
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) {
        _checkController.forward();
      }
    });
  }

  @override
  void dispose() {
    _checkController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Retrieve arguments passed from Checkout
    final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>? ?? {};
    final planName = args['planName'] ?? 'Pro Access';
    final price = args['price'] ?? '9.99';
    final transactionId = 'TXN-${math.Random().nextInt(900000) + 100000}';
    final dateStr = DateFormat('MMMM dd, yyyy').format(DateTime.now());

    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFC),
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

          // Custom Confetti Layer
          AnimatedBuilder(
            animation: _confettiController,
            builder: (context, child) {
              return CustomPaint(
                painter: _ConfettiPainter(progress: _confettiController.value),
                child: Container(),
              );
            },
          ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),

                  // Glowing Checkmark
                  Center(
                    child: ScaleTransition(
                      scale: _checkScaleAnimation,
                      child: RotationTransition(
                        turns: _checkRotateAnimation,
                        child: Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [Colors.green.shade500, const Color(0xFF059669)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.green.shade500.withValues(alpha: 0.4),
                                blurRadius: 24,
                                spreadRadius: 4,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 56,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  Text(
                    'Upgrade Successful!',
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
                    'Welcome to Radhe Shyam Pro. Your account is now fully upgraded and all restrictions are lifted.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.blueGrey.shade500,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 36),

                  // Transaction Info Card
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.blueGrey.shade100),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TRANSACTION RECEIPT',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: Colors.blueGrey.shade400,
                                letterSpacing: 1.0,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'PAID',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.green.shade700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 32),
                        _buildReceiptRow('Plan Purchased', planName, isBold: true),
                        const SizedBox(height: 14),
                        _buildReceiptRow('Price Paid', '₹$price'),
                        const SizedBox(height: 14),
                        _buildReceiptRow('Date & Time', dateStr),
                        const SizedBox(height: 14),
                        _buildReceiptRow('Transaction ID', transactionId),
                      ],
                    ),
                  ),

                  const Spacer(flex: 2),

                  // Get Started / Unlock Dashboard Button
                  ElevatedButton(
                    onPressed: () {
                      // Navigate back to MainShell (which will recreate and load with isSubscribed = true)
                      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
                    },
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
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Get Started',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 20),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.blueGrey.shade500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
            color: Colors.blueGrey.shade800,
          ),
        ),
      ],
    );
  }
}

// Confetti Particle System Painter
class _ConfettiPainter extends CustomPainter {
  final double progress;
  final List<_ConfettiParticle> particles;

  _ConfettiPainter({required this.progress}) : particles = _generateParticles();

  static List<_ConfettiParticle> _generateParticles() {
    final random = math.Random(42); // Seed to keep particles consistent between rebuilds
    return List.generate(40, (index) {
      final color = [
        Colors.orange.shade400,
        Colors.amber.shade400,
        Colors.red.shade400,
        Colors.green.shade400,
        Colors.blue.shade400,
        Colors.pink.shade400,
      ][random.nextInt(6)];

      return _ConfettiParticle(
        x: random.nextDouble(),
        y: random.nextDouble() * -0.5, // Start above the screen
        speed: random.nextDouble() * 1.5 + 0.5,
        angle: random.nextDouble() * math.pi * 2,
        rotationSpeed: random.nextDouble() * 10 - 5,
        size: random.nextDouble() * 8 + 6,
        color: color,
        isCircle: random.nextBool(),
      );
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (var particle in particles) {
      // Calculate current vertical position based on progress
      double currentY = size.height * (particle.y + progress * particle.speed);
      
      // Wrap particles back to top if they fall off screen
      if (currentY > size.height) {
        currentY = (currentY % size.height) - 20;
      }

      // Horizontal sway
      double currentX = size.width * particle.x + math.sin(progress * 8 + particle.angle) * 20;

      final paint = Paint()
        ..color = particle.color
        ..style = PaintingStyle.fill;

      canvas.save();
      canvas.translate(currentX, currentY);
      canvas.rotate(progress * particle.rotationSpeed);

      if (particle.isCircle) {
        canvas.drawCircle(Offset.zero, particle.size / 2, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: particle.size, height: particle.size * 0.6),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => true;
}

class _ConfettiParticle {
  final double x;
  final double y;
  final double speed;
  final double angle;
  final double rotationSpeed;
  final double size;
  final Color color;
  final bool isCircle;

  _ConfettiParticle({
    required this.x,
    required this.y,
    required this.speed,
    required this.angle,
    required this.rotationSpeed,
    required this.size,
    required this.color,
    required this.isCircle,
  });
}
