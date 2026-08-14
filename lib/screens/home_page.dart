import 'dart:ui';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/pdf_report_generator.dart';
import '../utils/subscription_manager.dart';


class HomePage extends StatefulWidget {
  final ValueChanged<int> onTabChanged;

  const HomePage({super.key, required this.onTabChanged});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _quotationCount = 0;
  int _customerCount = 0;
  double _increasePercentage = 0.0;
  bool _isLoadingStats = true;
  List<double> _dailyQuotationCount = [];
  List<double> _monthlyRevenue = [];
  List<MapEntry<String, double>> _topCustomers = [];
  int _selectedMonth = DateTime.now().month;
  int _selectedYear = DateTime.now().year;
  bool _isSubscribed = true;

  @override
  void initState() {
    super.initState();
    _loadSubscriptionStatus();
    _loadStats();
  }

  Future<void> _loadSubscriptionStatus() async {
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

  Future<bool> _checkSubscriptionAndRedirect() async {
    if (!_isSubscribed) {
      final result = await Navigator.of(context).pushNamed('/subscription');
      if (result == true || await SubscriptionManager.isSubscribedLocal()) {
        await _loadSubscriptionStatus();
        return true;
      }
      return false;
    }
    return true;
  }

  String get _increaseText {
    final prefix = _increasePercentage > 0 ? '+' : '';
    final changeText = _increasePercentage >= 0 ? 'increase' : 'decrease';
    return '$prefix${_increasePercentage.toStringAsFixed(1)}% $changeText in sales activity this week';
  }

  Future<void> _loadStats() async {
    if (!mounted) return;
    setState(() => _isLoadingStats = true);
    
    int qCount = 0;
    int cCount = 0;
    int thisWeekCount = 0;
    int lastWeekCount = 0;
    
    final daysInSelectedMonth = DateTime(_selectedYear, _selectedMonth + 1, 0).day;
    List<double> tempDailyQuotations = List.filled(daysInSelectedMonth, 0.0);
    List<double> tempMonthlyRevenue = List.filled(daysInSelectedMonth, 0.0);
    
    Map<String, double> customerTotals = {};
    final now = DateTime.now();
    final thisWeekStart = now.subtract(const Duration(days: 7));
    final lastWeekStart = now.subtract(const Duration(days: 14));
    
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUid = prefs.getString('user_uid');
      final user = FirebaseAuth.instance.currentUser;
      final uid = savedUid ?? user?.uid;

      if (uid != null) {
        // Fetch Customers count
        final custSnap = await FirebaseDatabase.instance.ref('customers/$uid').get();
        if (custSnap.exists && custSnap.value != null) {
          final custMap = custSnap.value as Map;
          cCount = custMap.length;
        }
        
        // Fetch Quotations count
        final quotSnap = await FirebaseDatabase.instance.ref('quotations/$uid').get();
        if (quotSnap.exists && quotSnap.value != null) {
          final quotMap = quotSnap.value as Map;
          for (final customerQuotations in quotMap.values) {
            if (customerQuotations is Map) {
              qCount += customerQuotations.length;
              
              for (final quotation in customerQuotations.values) {
                if (quotation is Map && quotation['date'] != null) {
                  try {
                    final qDate = DateTime.parse(quotation['date'].toString());
                    
                    final grandTotal = double.tryParse(quotation['grandTotal']?.toString() ?? '0') ?? 0.0;
                    final customerName = quotation['name']?.toString() ?? 'Unknown';

                    if (qDate.year == _selectedYear && qDate.month == _selectedMonth) {
                      customerTotals[customerName] = (customerTotals[customerName] ?? 0.0) + grandTotal;
                      tempDailyQuotations[qDate.day - 1] += 1;
                      tempMonthlyRevenue[qDate.day - 1] += grandTotal;
                    }

                    if (qDate.isAfter(thisWeekStart)) {
                      thisWeekCount++;
                    } else if (qDate.isAfter(lastWeekStart) && qDate.isBefore(thisWeekStart)) {
                      lastWeekCount++;
                    }
                  } catch (_) {}
                }
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading stats from Firebase in home: $e');
      final prefs = await SharedPreferences.getInstance();
      qCount = (prefs.getStringList('saved_quotations') ?? []).length;
      cCount = (prefs.getStringList('saved_customers') ?? []).length;
    }
    
    double calculatedIncrease = 0.0;
    if (lastWeekCount == 0) {
      calculatedIncrease = thisWeekCount > 0 ? 100.0 : 0.0;
    } else {
      calculatedIncrease = ((thisWeekCount - lastWeekCount) / lastWeekCount) * 100.0;
    }

    var sortedCustomers = customerTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    var top5Customers = sortedCustomers.take(5).toList();

    if (!mounted) return;
    setState(() {
      _quotationCount = qCount;
      _customerCount = cCount;
      _increasePercentage = calculatedIncrease;
      _dailyQuotationCount = tempDailyQuotations;
      _monthlyRevenue = tempMonthlyRevenue;
      _topCustomers = top5Customers;
      _isLoadingStats = false;
    });
  }

  Widget _buildFilterDropdown({
    required int value,
    required List<DropdownMenuItem<int>> items,
    required ValueChanged<int?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blueGrey.shade100),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value,
          isDense: true,
          icon: const Icon(Icons.arrow_drop_down_rounded, color: Colors.blueGrey),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.blueGrey.shade800,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary; // Deep Orange
    final secondaryColor = Theme.of(context).colorScheme.secondary; // Amber

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFC), // Off-white clean background matching Login Page
      body: Stack(
        children: [
          // Blurry orange and yellow theme color blobs in the background
          Positioned(
            top: 60,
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
            bottom: 30,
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
          SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20), // Standardized 28px padding
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Featured Summary Banner ────────────────────────────────
            _buildFeaturedSummaryBanner(context, primaryColor, secondaryColor),
              const SizedBox(height: 28),

              // ── Quick Actions Section Header ──────────────────────────
              Text(
                'Quick Action',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.blueGrey.shade900,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 14),

              // ── Highly Attractive Quick Action Buttons ────────────────
              Row(
                children: [
                  Expanded(
                    child: _QuickActionCard(
                      icon: Icons.person_add_rounded,
                      label: 'Add Client',
                      description: 'Manage clients',
                      gradient: const [Color(0xFFFF7043), Color(0xFFFFAB91)],
                      shadowColor: const Color(0xFFFF7043),
                      onTap: () => widget.onTabChanged(2), // Switches to Customer page
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionCard(
                      icon: Icons.calculate_rounded,
                      label: 'Quotation',
                      description: 'Create estimates',
                      gradient: const [Color(0xFFFFC107), Color(0xFFFFE082)],
                      shadowColor: const Color(0xFFFFC107),
                      onTap: () => widget.onTabChanged(1), // Switches to Quotation/Add page
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionCard(
                      icon: Icons.description_rounded,
                      label: 'Reports',
                      description: 'Sales summary',
                      gradient: const [Color(0xFF009688), Color(0xFF4DB6AC)],
                      shadowColor: const Color(0xFF009688),
                      onTap: () async {
                        if (await _checkSubscriptionAndRedirect()) {
                          if (mounted) {
                            _showDownloadDialog(context, primaryColor);
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Analytics Filter',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.blueGrey.shade900,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Row(
                    children: [
                      _buildFilterDropdown(
                        value: _selectedMonth,
                        items: List.generate(12, (index) {
                          return DropdownMenuItem(
                            value: index + 1,
                            child: Text(DateFormat('MMM').format(DateTime(0, index + 1))),
                          );
                        }),
                        onChanged: (val) async {
                          if (await _checkSubscriptionAndRedirect()) {
                            if (val != null && mounted) {
                              setState(() => _selectedMonth = val);
                              _loadStats();
                            }
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildFilterDropdown(
                        value: _selectedYear,
                        items: List.generate(5, (index) {
                          int year = DateTime.now().year - index;
                          return DropdownMenuItem(
                            value: year,
                            child: Text(year.toString()),
                          );
                        }),
                        onChanged: (val) async {
                          if (await _checkSubscriptionAndRedirect()) {
                            if (val != null && mounted) {
                              setState(() => _selectedYear = val);
                              _loadStats();
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _DailyQuotationsFlChart(
                primaryColor: primaryColor,
                secondaryColor: secondaryColor,
                dailyQuotations: _dailyQuotationCount,
                selectedMonth: _selectedMonth,
                selectedYear: _selectedYear,
              ),
              const SizedBox(height: 20),
              
              _MonthlyRevenueFlChart(
                primaryColor: primaryColor,
                secondaryColor: secondaryColor,
                monthlyRevenue: _monthlyRevenue,
                selectedMonth: _selectedMonth,
                selectedYear: _selectedYear,
              ),
              const SizedBox(height: 20),
              
              _TopCustomersBarChart(
                primaryColor: primaryColor,
                secondaryColor: secondaryColor,
                topCustomers: _topCustomers,
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ],
    ),
  );
}

  Widget _buildFeaturedSummaryBanner(
      BuildContext context, Color primaryColor, Color secondaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'BUSINESS SUMMARY',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: Colors.blueGrey.shade500,
                letterSpacing: 1.2,
              ),
            ),
            Icon(
              Icons.analytics_outlined,
              color: Colors.blueGrey.shade500,
              size: 18,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildSummaryBox(
                title: 'Active Customers',
                value: _customerCount.toString(),
                icon: Icons.people_alt_rounded,
                primaryColor: primaryColor,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildSummaryBox(
                title: 'Total Quotations',
                value: _quotationCount.toString(),
                icon: Icons.receipt_long_rounded,
                primaryColor: primaryColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: (_increasePercentage >= 0 ? Colors.green : Colors.red).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _increasePercentage >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                color: _increasePercentage >= 0 ? Colors.green.shade700 : Colors.red.shade700,
                size: 20,
              ),
              const SizedBox(width: 8),
              _isLoadingStats
                ? const SizedBox(
                    width: 14, 
                    height: 14, 
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.blueGrey)
                  )
                : Text(
                    _increaseText,
                    style: TextStyle(
                      color: _increasePercentage >= 0 ? Colors.green.shade800 : Colors.red.shade800,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryBox({
    required String title,
    required String value,
    required IconData icon,
    required Color primaryColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.05), // Light color for the box
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: primaryColor.withValues(alpha: 0.15), width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center, // Centered output value
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: primaryColor.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: primaryColor, size: 28),
          ),
          const SizedBox(height: 16),
          _isLoadingStats
              ? const SizedBox(
                  height: 36,
                  width: 36,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  value,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: Colors.blueGrey.shade900,
                    height: 1.1,
                  ),
                ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.blueGrey.shade600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showDownloadDialog(BuildContext context, Color primaryColor) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return _DownloadProgressDialog(
          primaryColor: primaryColor,
          monthlyRevenue: _monthlyRevenue,
          topCustomers: _topCustomers,
          dailyQuotations: _dailyQuotationCount,
          selectedMonth: _selectedMonth,
          selectedYear: _selectedYear,
        );
      },
    );
  }
}

// ── Highly Attractive Quick Action Card Component ────────────────────
class _QuickActionCard extends StatefulWidget {
  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;
  final Color shadowColor;
  final List<Color> gradient;

  const _QuickActionCard({
    required this.icon,
    required this.label,
    required this.description,
    required this.onTap,
    required this.shadowColor,
    required this.gradient,
  });

  @override
  State<_QuickActionCard> createState() => _QuickActionCardState();
}

class _QuickActionCardState extends State<_QuickActionCard> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.94).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _isPressed = true);
        _controller.forward();
      },
      onTapUp: (_) {
        setState(() => _isPressed = false);
        _controller.reverse();
        widget.onTap();
      },
      onTapCancel: () {
        setState(() => _isPressed = false);
        _controller.reverse();
      },
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          height: 155,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              colors: widget.gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.35),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.shadowColor.withValues(alpha: _isPressed ? 0.45 : 0.25),
                blurRadius: _isPressed ? 12 : 16,
                offset: _isPressed ? const Offset(0, 4) : const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              children: [
                // Translucent circle background element 1 (bottom right)
                Positioned(
                  right: -24,
                  bottom: -24,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                // Translucent circle background element 2 (top left offset)
                Positioned(
                  left: -15,
                  top: -15,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Floating semi-transparent glass icon container
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                            width: 1.0,
                          ),
                        ),
                        child: Center(
                          child: Icon(widget.icon, color: Colors.white, size: 20),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.2,
                              letterSpacing: -0.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.description,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.85),
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: _isPressed ? 0.35 : 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.chevron_right_rounded,
                              color: Colors.white,
                              size: 16,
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
      ),
    );
  }
}

// ── Mock Download Progress Dialog ─────────────────────────────────────
class _DownloadProgressDialog extends StatefulWidget {
  final Color primaryColor;
  final List<double> monthlyRevenue;
  final List<MapEntry<String, double>> topCustomers;
  final List<double> dailyQuotations;
  final int selectedMonth;
  final int selectedYear;

  const _DownloadProgressDialog({
    required this.primaryColor,
    required this.monthlyRevenue,
    required this.topCustomers,
    required this.dailyQuotations,
    required this.selectedMonth,
    required this.selectedYear,
  });

  @override
  State<_DownloadProgressDialog> createState() => _DownloadProgressDialogState();
}

class _DownloadProgressDialogState extends State<_DownloadProgressDialog> {
  double _progress = 0.0;
  bool _isFinished = false;
  String _statusMessage = 'Preparing data...';

  @override
  void initState() {
    super.initState();
    _startDownloadProgress();
  }

  void _startDownloadProgress() async {
    if (!mounted) return;
    setState(() {
      _progress = 0.3;
      _statusMessage = 'Generating charts...';
    });
    
    // Slight delay for UI to update
    await Future.delayed(const Duration(milliseconds: 500));

    if (!mounted) return;
    setState(() {
      _progress = 0.6;
      _statusMessage = 'Building PDF document...';
    });

    try {
      await PdfReportGenerator.generateAndShareReport(
        monthlyRevenue: widget.monthlyRevenue,
        topCustomers: widget.topCustomers,
        dailyQuotations: widget.dailyQuotations,
        selectedMonth: widget.selectedMonth,
        selectedYear: widget.selectedYear,
      );

      if (!mounted) return;
      setState(() {
        _progress = 1.0;
        _isFinished = true;
        _statusMessage = 'PDF Generated Successfully!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isFinished = true;
        _statusMessage = 'Error generating PDF: $e';
      });
    }

    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _isFinished
                  ? const CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.green,
                      child: Icon(Icons.check_rounded, color: Colors.white, size: 36),
                    )
                  : SizedBox(
                      width: 56,
                      height: 56,
                      child: CircularProgressIndicator(
                        value: _progress,
                        strokeWidth: 5,
                        color: widget.primaryColor,
                        backgroundColor: widget.primaryColor.withValues(alpha: 0.1),
                      ),
                    ),
            ),
            const SizedBox(height: 20),
            Text(
              _isFinished ? _statusMessage : _statusMessage,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.blueGrey.shade800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _isFinished
                  ? 'Your PDF report is ready and saved.'
                  : 'Fetching latest sales and Quotations.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Colors.blueGrey.shade500,
              ),
            ),
            const SizedBox(height: 10),
            if (!_isFinished)
              Text(
                '${(_progress * 100).toInt()}%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: widget.primaryColor,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Monthly Revenue Chart Widget using fl_chart ──────────────────────────────
class _MonthlyRevenueFlChart extends StatelessWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final List<double> monthlyRevenue;
  final int selectedMonth;
  final int selectedYear;

  const _MonthlyRevenueFlChart({
    required this.primaryColor,
    required this.secondaryColor,
    required this.monthlyRevenue,
    required this.selectedMonth,
    required this.selectedYear,
  });

  @override
  Widget build(BuildContext context) {
    final totalRevenue = monthlyRevenue.fold(0.0, (sum, item) => sum + item);
    if (totalRevenue == 0) {
      return Container(
        width: double.infinity,
        height: 120,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: Colors.white.withValues(alpha: 0.85),
          border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.5),
          boxShadow: [BoxShadow(color: Colors.deepOrange.withValues(alpha: 0.04), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Monthly Revenue Analytics',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.blueGrey.shade800),
            ),
            const Expanded(
              child: Center(
                child: Text('No data available', style: TextStyle(color: Colors.blueGrey)),
              ),
            ),
          ],
        ),
      );
    }

    double maxRevenue = monthlyRevenue.isEmpty ? 0 : monthlyRevenue.reduce((a, b) => a > b ? a : b);
    if (maxRevenue == 0) maxRevenue = 100; // default max if no data

    final List<FlSpot> spots = [];
    for (int i = 0; i < monthlyRevenue.length; i++) {
      spots.add(FlSpot(i.toDouble(), monthlyRevenue[i]));
    }

    return Container(
      width: double.infinity,
      height: 280,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.white.withValues(alpha: 0.85),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.deepOrange.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Monthly Revenue Analytics',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.blueGrey.shade800,
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: Builder(
              builder: (context) {
                final lineBarData = LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  color: primaryColor,
                  barWidth: 3.5,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, barData, index) {
                      return FlDotCirclePainter(
                        radius: 3.5,
                        color: primaryColor,
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      );
                    },
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    color: primaryColor.withValues(alpha: 0.15),
                  ),
                );

                return SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  physics: const BouncingScrollPhysics(),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: SizedBox(
                      width: math.max(MediaQuery.of(context).size.width, monthlyRevenue.length * 45.0),
                      height: math.max(250.0, 200.0), // Fixed inner height for chart
                      child: LineChart(
                        LineChartData(
                          lineTouchData: LineTouchData(
                            enabled: false,
                            touchTooltipData: LineTouchTooltipData(
                              getTooltipColor: (touchedSpot) => Colors.transparent,
                              tooltipPadding: EdgeInsets.zero,
                              tooltipMargin: 8,
                              getTooltipItems: (List<LineBarSpot> touchedSpots) {
                                final numberFormat = NumberFormat('##,##,##0');
                                return touchedSpots.map((LineBarSpot touchedSpot) {
                                  return LineTooltipItem(
                                    numberFormat.format(touchedSpot.y),
                                    TextStyle(
                                      color: primaryColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 10,
                                    ),
                                  );
                                }).toList();
                              },
                            ),
                          ),
                          showingTooltipIndicators: spots
                              .where((spot) => spot.y > 0)
                              .map((spot) => ShowingTooltipIndicators([
                                    LineBarSpot(lineBarData, 0, spot),
                                  ]))
                              .toList(),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: maxRevenue / 4 > 0 ? maxRevenue / 4 : 25,
                            getDrawingHorizontalLine: (value) {
                              return FlLine(
                                color: Colors.blueGrey.shade100.withValues(alpha: 0.5),
                                strokeWidth: 1,
                              );
                            },
                          ),
                          titlesData: FlTitlesData(
                            show: true,
                            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 32,
                                interval: 1,
                                getTitlesWidget: (value, meta) {
                                  final index = value.toInt();
                                  if (index >= 0 && index < monthlyRevenue.length) {
                                    final date = DateTime(selectedYear, selectedMonth, index + 1);
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 8.0),
                                      child: Text(
                                        DateFormat('dd\nMMM').format(date),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.blueGrey.shade500,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          height: 1.1,
                                        ),
                                      ),
                                    );
                                  }
                                  return const Text('');
                                },
                              ),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                interval: maxRevenue / 4 > 0 ? maxRevenue / 4 : 25,
                                reservedSize: 52,
                                getTitlesWidget: (value, meta) {
                                  if (value == 0) return const Text('');
                                  final numberFormat = NumberFormat.compact();
                                  return Text(
                                    numberFormat.format(value),
                                    style: TextStyle(
                                      color: Colors.blueGrey.shade400,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          minX: 0,
                          maxX: (monthlyRevenue.isNotEmpty ? monthlyRevenue.length - 1 : 0).toDouble(),
                          minY: 0,
                          maxY: maxRevenue * 1.25, // expanded Y to fit tooltips
                          lineBarsData: [lineBarData],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Daily Quotations Chart Widget using fl_chart ──────────────────────────────
class _DailyQuotationsFlChart extends StatelessWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final List<double> dailyQuotations;
  final int selectedMonth;
  final int selectedYear;

  const _DailyQuotationsFlChart({
    required this.primaryColor,
    required this.secondaryColor,
    required this.dailyQuotations,
    required this.selectedMonth,
    required this.selectedYear,
  });

  @override
  Widget build(BuildContext context) {
    final totalCount = dailyQuotations.fold(0.0, (sum, item) => sum + item);
    if (totalCount == 0) {
      return Container(
        width: double.infinity,
        height: 120,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: Colors.white.withValues(alpha: 0.85),
          border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.5),
          boxShadow: [BoxShadow(color: Colors.deepOrange.withValues(alpha: 0.04), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Daily Quotations Analytics',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.blueGrey.shade800),
            ),
            const Expanded(
              child: Center(
                child: Text('No data available', style: TextStyle(color: Colors.blueGrey)),
              ),
            ),
          ],
        ),
      );
    }

    double maxCount = dailyQuotations.isEmpty ? 0 : dailyQuotations.reduce((a, b) => a > b ? a : b);
    if (maxCount == 0) maxCount = 10;

    return Container(
      width: double.infinity,
      height: 380, // Fixed height, list view inside will scroll
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.white.withValues(alpha: 0.85),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.deepOrange.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Daily Quotations Analytics',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.blueGrey.shade800,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              physics: const BouncingScrollPhysics(),
              itemCount: dailyQuotations.length,
              itemBuilder: (context, index) {
                final date = DateTime(selectedYear, selectedMonth, index + 1);
                final dateStr = DateFormat('dd MMM').format(date);
                final count = dailyQuotations[index];
                
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Row(
                    children: [
                      // Y-Axis (Date)
                      SizedBox(
                        width: 50,
                        child: Text(
                          dateStr,
                          style: TextStyle(
                            color: Colors.blueGrey.shade600,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // X-Axis (Bar + Count)
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final barWidth = maxCount > 0 
                                ? (count / maxCount) * (constraints.maxWidth - 40) // Leave space for text
                                : 0.0;
                            return Row(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 500),
                                  curve: Curves.easeOutCubic,
                                  height: 24,
                                  width: count == 0 ? 0 : math.max(barWidth, 4.0),
                                  decoration: BoxDecoration(
                                    color: primaryColor.withValues(alpha: count > 0 ? 0.85 : 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                if (count > 0) const SizedBox(width: 8),
                                if (count > 0)
                                  Text(
                                    count.toInt().toString(),
                                    style: TextStyle(
                                      color: Colors.blueGrey.shade800,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Top 5 Customers Bar Chart ─────────────────────────────────────────
class _TopCustomersBarChart extends StatelessWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final List<MapEntry<String, double>> topCustomers;

  const _TopCustomersBarChart({
    required this.primaryColor,
    required this.secondaryColor,
    required this.topCustomers,
  });

  @override
  Widget build(BuildContext context) {
    if (topCustomers.isEmpty) {
      return Container(
        width: double.infinity,
        height: 120,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: Colors.white.withValues(alpha: 0.85),
          border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.5),
          boxShadow: [BoxShadow(color: Colors.deepOrange.withValues(alpha: 0.04), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Top 5 Customers',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.blueGrey.shade800),
            ),
            const Expanded(
              child: Center(
                child: Text('No data available', style: TextStyle(color: Colors.blueGrey)),
              ),
            ),
          ],
        ),
      );
    }

    double maxTotal = topCustomers.isEmpty ? 0 : topCustomers.first.value;
    if (maxTotal == 0) maxTotal = 100;

    final List<BarChartGroupData> barGroups = [];
    for (int i = 0; i < topCustomers.length; i++) {
      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: topCustomers[i].value,
              gradient: LinearGradient(
                colors: [primaryColor, secondaryColor],
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
              ),
              width: 16,
              borderRadius: BorderRadius.circular(4),
              backDrawRodData: BackgroundBarChartRodData(
                show: true,
                toY: maxTotal * 1.2,
                color: primaryColor.withValues(alpha: 0.1),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      height: 320,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Colors.white.withValues(alpha: 0.85),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.deepOrange.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top 5 Customers',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.blueGrey.shade800,
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxTotal * 1.2,
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (group) => Colors.blueGrey.shade900.withValues(alpha: 0.9),
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final numberFormat = NumberFormat('##,##,##0');
                      return BarTooltipItem(
                        '${topCustomers[groupIndex].key}\n₹${numberFormat.format(rod.toY)}',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index >= 0 && index < topCustomers.length) {
                          String name = topCustomers[index].key;
                          if (name.length > 8) name = '${name.substring(0, 8)}..';
                          return Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              name,
                              style: TextStyle(
                                color: Colors.blueGrey.shade600,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          );
                        }
                        return const Text('');
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 52,
                      interval: maxTotal / 4 > 0 ? maxTotal / 4 : 25,
                      getTitlesWidget: (value, meta) {
                        if (value == 0) return const Text('');
                        final numberFormat = NumberFormat.compact();
                        return Text(
                          numberFormat.format(value),
                          style: TextStyle(
                            color: Colors.blueGrey.shade400,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxTotal / 4 > 0 ? maxTotal / 4 : 25,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: Colors.blueGrey.shade100.withValues(alpha: 0.5),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: barGroups,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
