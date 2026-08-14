import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'quotation_page.dart';
import 'quotation_details_page.dart';

class CustomerDetailsPage extends StatefulWidget {
  final Map<String, dynamic> customer;

  const CustomerDetailsPage({super.key, required this.customer});

  @override
  State<CustomerDetailsPage> createState() => _CustomerDetailsPageState();
}

class _CustomerDetailsPageState extends State<CustomerDetailsPage> {
  List<Map<String, dynamic>> _forms = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadForms();
  }

  Future<String> _resolveUserId() async {
    final prefs = await SharedPreferences.getInstance();
    
    // 1. Check SharedPreferences user_uid (our primary session mapping)
    final savedUid = prefs.getString('user_uid');
    if (savedUid != null && savedUid.isNotEmpty) {
      return savedUid;
    }

    // 2. Fallback to Firebase Auth user UID
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      return currentUser.uid;
    }

    // 3. Fallback to querying by username if SharedPreferences is empty but username exists
    final creatorName = prefs.getString('user_username') ?? '';
    if (creatorName.isNotEmpty && creatorName.toLowerCase() != 'anonymous') {
      try {
        final ref = FirebaseDatabase.instance.ref('users');
        final event = await ref
            .orderByChild('username')
            .equalTo(creatorName)
            .once()
            .timeout(const Duration(milliseconds: 1500));
        if (event.snapshot.exists && event.snapshot.value != null) {
          final usersMap = event.snapshot.value as Map;
          return usersMap.keys.first.toString();
        }
      } catch (e) {
        debugPrint('Error fetching userId by username: $e');
      }
    }

    return 'anonymous';
  }

  Future<void> _loadForms() async {
    try {
      final customerId = widget.customer['id'];
      if (customerId == null || customerId.toString().isEmpty) {
        setState(() => _isLoading = false);
        return;
      }

      final userId = await _resolveUserId();
      final ref = FirebaseDatabase.instance.ref('quotations/$userId/$customerId');
      final snapshot = await ref.get();
      
      List<Map<String, dynamic>> parsed = [];
      if (snapshot.exists && snapshot.value != null) {
        final data = snapshot.value as Map<dynamic, dynamic>;
        
        data.forEach((key, value) {
          try {
            final q = Map<String, dynamic>.from(value as Map);
            parsed.add(q);
          } catch (_) {}
        });
      }

      // Sort by date descending (Newest first)
      parsed.sort((a, b) {
        final dateA = DateTime.tryParse(a['date'] ?? '') ?? DateTime.now();
        final dateB = DateTime.tryParse(b['date'] ?? '') ?? DateTime.now();
        return dateB.compareTo(dateA);
      });

      // Limit to showing only the latest 20 quotations
      if (parsed.length > 20) {
        parsed = parsed.take(20).toList();
      }

      // Inject displayId based on customer name and chronological order
      String getInitials(String name) {
        List<String> parts = name.trim().split(RegExp(r'\s+'));
        String initials = '';
        if (parts.isNotEmpty) {
          if (parts.length == 1) {
            initials = parts[0].substring(0, math.min(2, parts[0].length)).toUpperCase();
          } else {
            initials = parts[0].substring(0, 1).toUpperCase() + parts[parts.length - 1].substring(0, 1).toUpperCase();
          }
        }
        return initials.padRight(2, 'X').substring(0, 2);
      }
      
      final customerName = widget.customer['name'] ?? 'Unknown';
      final initials = getInitials(customerName);

      // parsed is sorted descending, so the oldest is at the end.
      // the oldest should be 0001
      for (int i = 0; i < parsed.length; i++) {
        final formNumber = parsed.length - i;
        parsed[i]['displayId'] = '#$initials${formNumber.toString().padLeft(4, '0')}';
      }

      if (mounted) {
        setState(() {
          _forms = parsed;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading forms from Firebase: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _formatDate(dynamic dateString, {bool includeTime = false}) {
    if (dateString == null) return 'N/A';
    try {
      DateTime dt;
      if (dateString is int) {
        dt = DateTime.fromMillisecondsSinceEpoch(dateString);
      } else {
        dt = DateTime.parse(dateString.toString());
      }
      final months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      final datePart = '${dt.day} ${months[dt.month - 1]} ${dt.year}';
      if (includeTime) {
        final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
        final minute = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour >= 12 ? 'PM' : 'AM';
        return '$datePart, $hour:$minute $ampm';
      }
      return datePart;
    } catch (_) {
      return 'N/A';
    }
  }

  Widget _buildInfoRow(IconData icon, String title, String value, {bool isLast = false}) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.deepOrange.shade600, size: 24),
              const SizedBox(width: 16),
              SizedBox(
                width: 100,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2.0),
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.blueGrey.shade400,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2.0),
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.blueGrey.shade900,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          Divider(height: 1, color: Colors.blueGrey.shade50, indent: 20, endIndent: 20),
      ],
    );
  }

  void _confirmDeleteCustomer(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.delete_outline_rounded,
                  color: Colors.red.shade500, size: 22),
            ),
            const SizedBox(width: 12),
            const Text('Delete Customer',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ],
        ),
        content: RichText(
          text: TextSpan(
            style: TextStyle(
                fontSize: 14,
                color: Colors.blueGrey.shade700,
                height: 1.5),
            children: [
              const TextSpan(text: 'Are you sure you want to delete this customer and all their associated quotation forms? This action cannot be undone.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(
                foregroundColor: Colors.blueGrey.shade600),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _deleteCustomerFromDb();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade500,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Delete',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCustomerFromDb() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          elevation: 8,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 28.0, vertical: 20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Colors.deepOrange),
                SizedBox(height: 16),
                Text('Deleting Customer...', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final customerId = widget.customer['id']?.toString() ?? '';
      if (customerId.isNotEmpty) {
        final userId = await _resolveUserId();

        await FirebaseDatabase.instance.ref('customers/$userId/$customerId').remove();
        await FirebaseDatabase.instance.ref('quotations/$userId/$customerId').remove();

        final prefs = await SharedPreferences.getInstance();
        final list = prefs.getStringList('saved_quotations') ?? [];
        final updatedList = list.where((item) {
          try {
            final map = jsonDecode(item) as Map;
            return map['customerId']?.toString() != customerId;
          } catch (_) {
            return true;
          }
        }).toList();
        await prefs.setStringList('saved_quotations', updatedList);
      }

      if (mounted) {
        Navigator.of(context).pop(); // close loading dialog
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Customer and calculations deleted successfully.'),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );

        Navigator.of(context).pop(); // Back to list page
      }
    } catch (e) {
      debugPrint('Error deleting customer: $e');
      if (mounted) {
        Navigator.of(context).pop(); // close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete customer: $e'),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.customer['name'] ?? 'Unknown';
    final whatsapp = widget.customer['whatsapp'] ?? 'No Contact';

    final address = widget.customer['address'] ?? 'Not provided';
    final createdAt = widget.customer['createdAt'];

    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFC),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Customer',
          style: TextStyle(
            color: Colors.blueGrey.shade900,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.arrow_back_ios_new_rounded, color: Colors.blueGrey.shade900, size: 18),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (context) => QuotationPage(
                    initialName: name,
                    initialAddress: address,
                    initialWhatsapp: whatsapp,
                  ),
                ));
              },
              icon: const Icon(Icons.add, size: 18, color: Colors.white),
              label: const Text('Add Form', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange.shade600,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Background blobs for the theme
          Positioned(
            top: -40,
            left: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.deepOrange.withValues(alpha: 0.08),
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
                color: Colors.amber.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
              child: Container(color: Colors.transparent),
            ),
          ),
          SafeArea(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: Colors.deepOrange.shade600))
                : RefreshIndicator(
                    onRefresh: _loadForms,
                    color: Colors.deepOrange.shade600,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Profile Header Card
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                            border: Border.all(color: Colors.blueGrey.shade50),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: Colors.deepOrange.shade50,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.person, color: Colors.deepOrange.shade600, size: 32),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.blueGrey.shade900,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Icon(Icons.phone, size: 14, color: Colors.blueGrey.shade400),
                                        const SizedBox(width: 6),
                                        Text(
                                          whatsapp,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                            color: Colors.blueGrey.shade400,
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
                        const SizedBox(height: 16),

                        // Info Card
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                            border: Border.all(color: Colors.blueGrey.shade50),
                          ),
                          child: Column(
                            children: [

                              _buildInfoRow(Icons.location_on_outlined, 'Address', address),
                              _buildInfoRow(Icons.calendar_month_outlined, 'Joined Date', _formatDate(createdAt)),
                              _buildInfoRow(Icons.receipt_long_outlined, 'Total Forms', '${_forms.length} Calculations', isLast: true),
                            ],
                          ),
                        ),

                        const SizedBox(height: 32),

                        // History Title
                        Text(
                          'History',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.blueGrey.shade900,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // History Card
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.02),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                            border: Border.all(color: Colors.blueGrey.shade50),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // History Header
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.deepOrange.shade50,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(Icons.description_outlined, color: Colors.deepOrange.shade600, size: 24),
                                    ),
                                    const SizedBox(width: 16),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Total Calculation Forms',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: Colors.blueGrey.shade400,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${_forms.length}',
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.blueGrey.shade900,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Divider(height: 1, color: Colors.blueGrey.shade50),

                              // Form List
                              if (_forms.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(32.0),
                                  child: Center(
                                    child: Text(
                                      'No calculation forms yet.',
                                      style: TextStyle(color: Colors.blueGrey.shade400),
                                    ),
                                  ),
                                )
                              else
                                Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Stack(
                                    children: [
                                      // Timeline vertical line
                                      Positioned(
                                        left: 4,
                                        top: 10,
                                        bottom: 20,
                                        child: Container(
                                          width: 1.5,
                                          color: Colors.blueGrey.shade100,
                                        ),
                                      ),
                                      Column(
                                        children: List.generate(_forms.length, (index) {
                                          final form = _forms[index];
                                          final formIdStr = form['id']?.toString() ?? '';
                                          final fallbackId = formIdStr.length > 6 
                                              ? '#${formIdStr.substring(formIdStr.length - 6)}' 
                                              : (formIdStr.isNotEmpty ? '#$formIdStr' : '');
                                          final formId = form['displayId'] ?? fallbackId;
                                          final isLast = index == _forms.length - 1;

                                          return Column(
                                            children: [
                                              InkWell(
                                                onTap: () async {
                                                  await Navigator.of(context).push(MaterialPageRoute(
                                                    builder: (context) => QuotationDetailsPage(quotation: form),
                                                  ));
                                                  _loadForms();
                                                },
                                                borderRadius: BorderRadius.circular(12),
                                                child: Padding(
                                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                                  child: Row(
                                                    children: [
                                                      // Timeline dot
                                                      Container(
                                                        width: 10,
                                                        height: 10,
                                                        decoration: BoxDecoration(
                                                          color: Colors.deepOrange.shade600,
                                                          shape: BoxShape.circle,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 16),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Text(
                                                              'Calculation Form $formId',
                                                              style: TextStyle(
                                                                fontSize: 14,
                                                                fontWeight: FontWeight.w700,
                                                                color: Colors.blueGrey.shade900,
                                                              ),
                                                            ),
                                                            const SizedBox(height: 4),
                                                            Text(
                                                              _formatDate(form['date'], includeTime: true),
                                                              style: TextStyle(
                                                                fontSize: 12,
                                                                fontWeight: FontWeight.w500,
                                                                color: Colors.blueGrey.shade400,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      Icon(Icons.chevron_right_rounded, color: Colors.blueGrey.shade300, size: 20),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              if (!isLast)
                                                Padding(
                                                  padding: const EdgeInsets.only(left: 26, top: 16, bottom: 16),
                                                  child: Divider(height: 1, color: Colors.blueGrey.shade50),
                                                ),
                                            ],
                                          );
                                        }),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        OutlinedButton.icon(
                          onPressed: () => _confirmDeleteCustomer(context),
                          icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade600, size: 20),
                          label: Text(
                            'Delete Customer',
                            style: TextStyle(
                              color: Colors.red.shade600,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.red.shade200, width: 1.5),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            backgroundColor: Colors.red.shade50.withValues(alpha: 0.5),
                            elevation: 0,
                          ),
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
