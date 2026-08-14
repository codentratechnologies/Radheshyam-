import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'customer_details_page.dart';
// share_plus removed — using native MethodChannel for direct WhatsApp sharing

class _SizeRow {
  final TextEditingController lengthController;
  final TextEditingController widthController;
  final FocusNode lengthFocusNode = FocusNode();
  final FocusNode widthFocusNode = FocusNode();
  String? lengthError;
  String? widthError;

  _SizeRow({
    required this.lengthController,
    required this.widthController,
  });

  void dispose() {
    lengthController.dispose();
    widthController.dispose();
    lengthFocusNode.dispose();
    widthFocusNode.dispose();
  }
}

class _SizeSection {
  final String defaultTitle;
  final TextEditingController titleController;
  final TextEditingController pricePerSqFtController;
  final FocusNode titleFocusNode = FocusNode();
  final FocusNode pricePerSqFtFocusNode = FocusNode();
  final List<_SizeRow> sizeRows;
  final List<Map<String, double>> sizes;
  double totalArea = 0.0;
  double totalPrice = 0.0;
  String? pricePerSqFtError;

  _SizeSection({
    required this.defaultTitle,
    String? title,
    List<_SizeRow>? sizeRows,
    List<Map<String, double>>? sizes,
    String? pricePerSqFt,
  })  : titleController = TextEditingController(text: title ?? ''),
        pricePerSqFtController = TextEditingController(text: pricePerSqFt ?? ''),
        sizeRows = sizeRows ?? [],
        sizes = sizes ?? [] {
    if (this.sizeRows.isEmpty) {
      this.sizeRows.add(_SizeRow(
        lengthController: TextEditingController(),
        widthController: TextEditingController(),
      ));
    }
  }

  void dispose() {
    titleController.dispose();
    pricePerSqFtController.dispose();
    titleFocusNode.dispose();
    pricePerSqFtFocusNode.dispose();
    for (final row in sizeRows) {
      row.dispose();
    }
  }
}

class _ExtraChargeRow {
  final TextEditingController titleController;
  final TextEditingController qtyController;
  final TextEditingController priceController;
  final TextEditingController totalController;
  final FocusNode titleFocusNode = FocusNode();
  final FocusNode qtyFocusNode = FocusNode();
  final FocusNode priceFocusNode = FocusNode();
  final FocusNode totalFocusNode = FocusNode(canRequestFocus: false, skipTraversal: true);
  String? qtyError;
  String? priceError;

  _ExtraChargeRow({
    required this.titleController,
    required this.qtyController,
    required this.priceController,
    required this.totalController,
  }) {
    qtyController.addListener(_updateTotal);
    priceController.addListener(_updateTotal);
  }

  void _updateTotal() {
    final qty = double.tryParse(qtyController.text.trim()) ?? 0.0;
    final price = double.tryParse(priceController.text.trim()) ?? 0.0;
    if (qty > 0 && price > 0) {
      totalController.text = (qty * price).round().toString();
    } else {
      totalController.text = '0';
    }
  }

  void dispose() {
    qtyController.removeListener(_updateTotal);
    priceController.removeListener(_updateTotal);
    titleController.dispose();
    qtyController.dispose();
    priceController.dispose();
    totalController.dispose();
    titleFocusNode.dispose();
    qtyFocusNode.dispose();
    priceFocusNode.dispose();
    totalFocusNode.dispose();
  }
}

class QuotationPage extends StatefulWidget {
  final String? initialName;
  final String? initialAddress;
  final String? initialWhatsapp;
  final Map<String, dynamic>? existingQuotation;

  const QuotationPage({
    super.key,
    this.initialName,
    this.initialAddress,
    this.initialWhatsapp,
    this.existingQuotation,
  });

  @override
  State<QuotationPage> createState() => _QuotationPageState();
}

class _QuotationPageState extends State<QuotationPage> {
  // Controllers
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _whatsappController = TextEditingController();

  // Focus Nodes
  final _nameFocusNode = FocusNode();
  final _addressFocusNode = FocusNode();
  final _whatsappFocusNode = FocusNode();

  // Dynamic Lists
  final List<_SizeSection> _sizeSections = [];
  final List<_ExtraChargeRow> _extraChargeRows = [];
  final List<Map<String, dynamic>> _extraCharges = [];

  // Summary Metrics
  double _totalArea = 0.0;
  double _totalPrice = 0.0;
  double _grandTotal = 0.0;
  bool _isSizeCalculationsCollapsed = true;
  bool _isCustomerDetailsCollapsed = true;
  bool _isExtraChargesCollapsed = true;

  // Validation errors
  String? _nameError;
  String? _whatsappError;

  _SizeSection _createSizeSection({
    required String defaultTitle,
    String? title,
    List<_SizeRow>? sizeRows,
    List<Map<String, double>>? sizes,
    String? pricePerSqFt,
  }) {
    final sec = _SizeSection(
      defaultTitle: defaultTitle,
      title: title,
      sizeRows: sizeRows,
      sizes: sizes,
      pricePerSqFt: pricePerSqFt,
    );
    sec.pricePerSqFtController.addListener(() {
      setState(() {
        _calculateSectionPriceSilently(sec);
      });
    });
    return sec;
  }

  @override
  void initState() {
    super.initState();
    
    if (widget.existingQuotation != null) {
      final q = widget.existingQuotation!;
      _nameController.text = q['name']?.toString() ?? '';
      _addressController.text = q['address']?.toString() ?? '';
      _whatsappController.text = q['contactNumber']?.toString() ?? q['whatsapp']?.toString() ?? '';
      
      final sectionsData = q['sizeSections'] as List<dynamic>?;
      if (sectionsData != null && sectionsData.isNotEmpty) {
        for (var sec in sectionsData) {
          final rowList = <_SizeRow>[];
          final sizesList = <Map<String, double>>[];
          final secSizes = sec['sizes'] as List<dynamic>? ?? [];
          for (var s in secSizes) {
            rowList.add(_SizeRow(
              lengthController: TextEditingController(text: s['length']?.toString() ?? ''),
              widthController: TextEditingController(text: s['width']?.toString() ?? ''),
            ));
            sizesList.add({
              'length': double.tryParse(s['length']?.toString() ?? '0.0') ?? 0.0,
              'width': double.tryParse(s['width']?.toString() ?? '0.0') ?? 0.0,
              'area': double.tryParse(s['area']?.toString() ?? '0.0') ?? 0.0,
            });
          }
          if (rowList.isEmpty) {
            rowList.add(_SizeRow(
              lengthController: TextEditingController(),
              widthController: TextEditingController(),
            ));
          }
          _sizeSections.add(_createSizeSection(
            defaultTitle: sec['title']?.toString() ?? 'Size Calculation ${_sizeSections.length + 1}',
            title: sec['title']?.toString(),
            pricePerSqFt: sec['pricePerSqFt']?.toString() ?? '',
            sizeRows: rowList,
            sizes: sizesList,
          ));
        }
      } else {
        // Fallback for older legacy quotations
        final sizes = q['sizes'] as List<dynamic>? ?? [];
        final rowList = <_SizeRow>[];
        final sizesList = <Map<String, double>>[];
        for (var s in sizes) {
          rowList.add(_SizeRow(
            lengthController: TextEditingController(text: s['length']?.toString() ?? ''),
            widthController: TextEditingController(text: s['width']?.toString() ?? ''),
          ));
          sizesList.add({
            'length': double.tryParse(s['length']?.toString() ?? '0.0') ?? 0.0,
            'width': double.tryParse(s['width']?.toString() ?? '0.0') ?? 0.0,
            'area': double.tryParse(s['area']?.toString() ?? '0.0') ?? 0.0,
          });
        }
        if (rowList.isEmpty) {
          rowList.add(_SizeRow(
            lengthController: TextEditingController(),
            widthController: TextEditingController(),
          ));
        }
        _sizeSections.add(_createSizeSection(
          defaultTitle: 'Size Calculation 1',
          pricePerSqFt: q['pricePerSqFt']?.toString() ?? '',
          sizeRows: rowList,
          sizes: sizesList,
        ));
      }
      
      final charges = q['extraCharges'] as List<dynamic>? ?? [];
      for (var c in charges) {
        _extraChargeRows.add(_ExtraChargeRow(
          titleController: TextEditingController(text: c['title']?.toString() ?? ''),
          qtyController: TextEditingController(text: c['qty']?.toString() ?? ''),
          priceController: TextEditingController(text: c['price']?.toString() ?? ''),
          totalController: TextEditingController(text: c['total']?.toString() ?? '0.00'),
        ));
      }
      if (_extraChargeRows.isEmpty) {
        _extraChargeRows.add(_ExtraChargeRow(
          titleController: TextEditingController(),
          qtyController: TextEditingController(),
          priceController: TextEditingController(),
          totalController: TextEditingController(text: '0.00'),
        ));
      }
      
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final sec in _sizeSections) {
          _calculateSectionPriceSilently(sec);
        }
        _calculateGrandTotal();
      });
    } else {
      _nameController.text = widget.initialName ?? '';
      _addressController.text = widget.initialAddress ?? '';
      _whatsappController.text = widget.initialWhatsapp ?? '';
      
      _sizeSections.add(_createSizeSection(
        defaultTitle: 'Size Calculation 1',
      ));
      
      _extraChargeRows.add(_ExtraChargeRow(
        titleController: TextEditingController(),
        qtyController: TextEditingController(),
        priceController: TextEditingController(),
        totalController: TextEditingController(text: '0.00'),
      ));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _whatsappController.dispose();
    _nameFocusNode.dispose();
    _addressFocusNode.dispose();
    _whatsappFocusNode.dispose();
    for (final sec in _sizeSections) {
      sec.dispose();
    }
    for (final row in _extraChargeRows) {
      row.dispose();
    }
    super.dispose();
  }

  void _calculateSectionPriceSilently(_SizeSection sec) {
    final pricePerSqFt = double.tryParse(sec.pricePerSqFtController.text.trim()) ?? 0.0;
    double totalArea = 0.0;
    for (final size in sec.sizes) {
      totalArea += size['area']!;
    }
    sec.totalArea = double.parse(totalArea.toStringAsFixed(2));
    sec.totalPrice = (sec.totalArea * pricePerSqFt).round().toDouble();
    _recalculateTotalsSilently();
  }

  void _recalculateTotalsSilently() {
    double totalArea = 0.0;
    double totalPrice = 0.0;
    for (final sec in _sizeSections) {
      totalArea += sec.totalArea;
      totalPrice += sec.totalPrice;
    }
    _totalArea = double.parse(totalArea.toStringAsFixed(2));
    _totalPrice = totalPrice;
    _calculateGrandTotalSilently();
  }

  void _addSection() {
    setState(() {
      _sizeSections.add(_createSizeSection(
        defaultTitle: 'Size Calculation ${_sizeSections.length + 1}',
      ));
      _recalculateTotalsSilently();
    });
  }

  void _removeSizeSection(int index) {
    if (_sizeSections.length <= 1) return;
    setState(() {
      _sizeSections[index].dispose();
      _sizeSections.removeAt(index);
      _recalculateTotalsSilently();
    });
  }

  void _addSizeRowToSection(_SizeSection sec) {
    setState(() {
      sec.sizeRows.add(_SizeRow(
        lengthController: TextEditingController(),
        widthController: TextEditingController(),
      ));
    });
  }

  void _removeSizeRowFromSection(_SizeSection sec, int index) {
    if (sec.sizeRows.length <= 1) return;
    setState(() {
      sec.sizeRows[index].dispose();
      sec.sizeRows.removeAt(index);
      if (index < sec.sizes.length) {
        sec.sizes.removeAt(index);
        _calculateSectionPriceSilently(sec);
      } else {
        _calculateSectionPriceSilently(sec);
      }
    });
  }

  void _removeSizeFromSection(_SizeSection sec, int index) {
    setState(() {
      sec.sizes.removeAt(index);
      if (index < sec.sizeRows.length) {
        sec.sizeRows[index].dispose();
        sec.sizeRows.removeAt(index);
      }
      if (sec.sizeRows.isEmpty) {
        sec.sizeRows.add(_SizeRow(
          lengthController: TextEditingController(),
          widthController: TextEditingController(),
        ));
      }
      _calculateSectionPriceSilently(sec);
    });
  }

  bool _calculateSectionPrice(_SizeSection sec) {
    setState(() {
      sec.pricePerSqFtError = null;
      for (final row in sec.sizeRows) {
        row.lengthError = null;
        row.widthError = null;
      }
    });

    bool hasError = false;
    for (int i = 0; i < sec.sizeRows.length; i++) {
      final row = sec.sizeRows[i];
      final lengthStr = row.lengthController.text.trim();
      final widthStr = row.widthController.text.trim();

      final length = double.tryParse(lengthStr);
      final width = double.tryParse(widthStr);

      if (lengthStr.isEmpty || length == null || length <= 0) {
        setState(() {
          row.lengthError = 'Enter length > 0';
        });
        hasError = true;
      }
      if (widthStr.isEmpty || width == null || width <= 0) {
        setState(() {
          row.widthError = 'Enter width > 0';
        });
        hasError = true;
      }
    }

    final priceStr = sec.pricePerSqFtController.text.trim();
    final price = double.tryParse(priceStr);

    if (priceStr.isEmpty || price == null || price <= 0) {
      setState(() {
        sec.pricePerSqFtError = 'Enter price > 0';
      });
      hasError = true;
    }

    if (hasError) return false;

    setState(() {
      sec.sizes.clear();
      for (final row in sec.sizeRows) {
        final length = double.parse(row.lengthController.text.trim());
        final width = double.parse(row.widthController.text.trim());
        final area = (length * width) / 144.0;
        sec.sizes.add({
          'length': double.parse(length.toStringAsFixed(2)),
          'width': double.parse(width.toStringAsFixed(2)),
          'area': double.parse(area.toStringAsFixed(2)),
        });
      }
      _calculateSectionPriceSilently(sec);
    });
    return true;
  }

  bool _calculateAllSizeSections() {
    bool hasError = false;
    for (final sec in _sizeSections) {
      if (!_calculateSectionPrice(sec)) {
        hasError = true;
      }
    }
    return !hasError;
  }

  void _addExtraCharge() {
    setState(() {
      _extraChargeRows.add(_ExtraChargeRow(
        titleController: TextEditingController(),
        qtyController: TextEditingController(),
        priceController: TextEditingController(),
        totalController: TextEditingController(text: '0'),
      ));
    });
  }

  void _removeExtraChargeRow(int index) {
    if (_extraChargeRows.length <= 1) return;
    setState(() {
      _extraChargeRows[index].dispose();
      _extraChargeRows.removeAt(index);
      if (index < _extraCharges.length) {
        _extraCharges.removeAt(index);
        _calculateGrandTotalSilently();
      } else {
        _calculateGrandTotalSilently();
      }
    });
  }

  void _removeExtraCharge(int index) {
    setState(() {
      _extraCharges.removeAt(index);
      if (index < _extraChargeRows.length) {
        _extraChargeRows[index].dispose();
        _extraChargeRows.removeAt(index);
      }
      if (_extraChargeRows.isEmpty) {
        _extraChargeRows.add(_ExtraChargeRow(
          titleController: TextEditingController(),
          qtyController: TextEditingController(),
          priceController: TextEditingController(),
          totalController: TextEditingController(text: '0'),
        ));
      }
      _calculateGrandTotalSilently();
    });
  }

  void _calculateGrandTotalSilently() {
    double extraTotal = 0.0;
    for (final charge in _extraCharges) {
      extraTotal += charge['total']!;
    }
    _grandTotal = (_totalPrice + extraTotal).round().toDouble(); // Enforce integer price values
  }

  bool _calculateGrandTotal() {
    setState(() {
      for (final row in _extraChargeRows) {
        row.qtyError = null;
        row.priceError = null;
      }
    });

    bool hasError = false;
    for (int i = 0; i < _extraChargeRows.length; i++) {
      final row = _extraChargeRows[i];
      final qtyStr = row.qtyController.text.trim();
      final priceStr = row.priceController.text.trim();

      // If the row is completely empty, we can skip it.
      if (qtyStr.isEmpty && priceStr.isEmpty) {
        continue;
      }

      final qty = double.tryParse(qtyStr);
      final price = double.tryParse(priceStr);

      if (qtyStr.isEmpty || qty == null || qty <= 0) {
        setState(() {
          row.qtyError = 'Enter qty > 0';
        });
        hasError = true;
      }
      if (priceStr.isEmpty || price == null || price <= 0) {
        setState(() {
          row.priceError = 'Enter price > 0';
        });
        hasError = true;
      }
    }

    if (hasError) return false;

    setState(() {
      _extraCharges.clear();
      for (int i = 0; i < _extraChargeRows.length; i++) {
        final row = _extraChargeRows[i];
        final qtyStr = row.qtyController.text.trim();
        final priceStr = row.priceController.text.trim();

        if (qtyStr.isEmpty && priceStr.isEmpty) {
          continue;
        }

        final qty = double.parse(qtyStr);
        final price = double.parse(priceStr);
        final total = (qty * price).round().toDouble(); // Calculated price -> integer
        final title = row.titleController.text.trim();
        _extraCharges.add({
          'title': title.isNotEmpty ? title : 'Extra Charge ${i + 1}',
          'qty': double.parse(qty.toStringAsFixed(2)),
          'price': double.parse(price.toStringAsFixed(2)),
          'total': total,
        });
      }
      _calculateGrandTotalSilently();
    });
    return true;
  }

  void _clearAll() {
    setState(() {
      _nameController.clear();
      _addressController.clear();
      _whatsappController.clear();
      
      for (final sec in _sizeSections) {
        sec.dispose();
      }
      _sizeSections.clear();
      _sizeSections.add(_createSizeSection(
        defaultTitle: 'Size Calculation 1',
      ));

      for (final row in _extraChargeRows) {
        row.dispose();
      }
      _extraChargeRows.clear();
      _extraChargeRows.add(_ExtraChargeRow(
        titleController: TextEditingController(),
        qtyController: TextEditingController(),
        priceController: TextEditingController(),
        totalController: TextEditingController(text: '0.00'),
      ));

      _extraCharges.clear();

      _totalArea = 0.0;
      _totalPrice = 0.0;
      _grandTotal = 0.0;

      _nameError = null;
      _whatsappError = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Quotation form cleared.'),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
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

  Future<String?> _saveToFirebase(Map<String, dynamic> newQuotation, String name, String whatsapp, String address, String quotationId, String userId) async {
    try {
      final customersRef = FirebaseDatabase.instance.ref('customers/$userId');
      String? customerId;
      final event = await customersRef.once();
      
      if (event.snapshot.exists && event.snapshot.value != null) {
        final customersMap = event.snapshot.value as Map;
        final targetName = name.toLowerCase().trim();
        final targetWhatsapp = whatsapp.trim();
        
        for (final entry in customersMap.entries) {
          final cid = entry.key.toString();
          final data = entry.value as Map;
          
          final cName = (data['username']?.toString() ?? '').toLowerCase().trim();
          final cWhatsapp = (data['contactNumber']?.toString() ?? '').trim();
          
          if (targetWhatsapp.isNotEmpty && cWhatsapp == targetWhatsapp) {
            customerId = cid;
            break;
          } else if (targetName.isNotEmpty && cName == targetName) {
            customerId = cid;
            break;
          }
        }
      }

      if (customerId == null) {
        final newCustomerRef = customersRef.push();
        customerId = newCustomerRef.key;
        if (customerId != null) {
          await newCustomerRef.set({
            'username': name,
            'contactNumber': whatsapp,
            'address': address,
            'createdAt': DateTime.now().toIso8601String(),
          });
        }
      } else {
        await customersRef.child(customerId).update({
          'username': name,
          'contactNumber': whatsapp,
          if (address.isNotEmpty) 'address': address,
        });
      }

      if (customerId != null) {
        newQuotation['customerId'] = customerId;
        final quotRef = FirebaseDatabase.instance.ref('quotations/$userId/$customerId');
        
        // 1. Save/Update the current quotation
        await quotRef
            .child(quotationId)
            .set(newQuotation)
            .timeout(const Duration(milliseconds: 1500));

        // 2. Enforce 20-quotation limit per customer
        try {
          final snapshot = await quotRef.get();
          if (snapshot.exists && snapshot.value != null) {
            final data = snapshot.value as Map<dynamic, dynamic>;
            if (data.length > 20) {
              // Convert to list and sort by date to find the oldest
              final entries = data.entries.toList();
              entries.sort((a, b) {
                final dateA = DateTime.tryParse(a.value['date']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
                final dateB = DateTime.tryParse(b.value['date']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
                return dateA.compareTo(dateB); // Oldest first
              });

              // Delete oldest quotations until only 20 remain
              final int toDelete = entries.length - 20;
              for (int i = 0; i < toDelete; i++) {
                final keyToDelete = entries[i].key.toString();
                await quotRef.child(keyToDelete).remove();
              }
            }
          }
        } catch (e) {
          debugPrint('Error enforcing quotation limit: $e');
        }

        return customerId;
      }
      return null;
    } catch (e) {
      debugPrint('Cloud save error: $e');
      return null;
    }
  }

  bool _validateCustomerDetails() {
    setState(() {
      _nameError = null;
      _whatsappError = null;
    });

    final name = _nameController.text.trim();
    final whatsapp = _whatsappController.text.trim();
    bool hasError = false;

    if (name.isEmpty) {
      setState(() {
        _nameError = 'Enter customer name';
      });
      hasError = true;
    }

    if (whatsapp.isEmpty) {
      setState(() {
        _whatsappError = 'Enter WhatsApp number';
      });
      hasError = true;
    } else {
      final phoneRegex = RegExp(r'^\+?[0-9\-\s]{7,15}$');
      if (!phoneRegex.hasMatch(whatsapp)) {
        setState(() {
          _whatsappError = 'Enter a valid WhatsApp number';
        });
        hasError = true;
      }
    }

    return !hasError;
  }

  Future<void> _saveQuotation() async {
    if (!_validateCustomerDetails()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please check Customer Details validation errors.'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    if (!_calculateAllSizeSections() || !_calculateGrandTotal()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please check Size Calculation and Extra Charges validation errors.'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    final name = _nameController.text.trim();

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
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Saving Quotation...', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('saved_quotations') ?? [];

    final quotationId = widget.existingQuotation?['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString();
    // Resolve userId from Firebase users table by username, falling back to auth UID
    final userId = await _resolveUserId();
    final creatorName = prefs.getString('user_username') ?? 'Anonymous';

    // Flatten all sizes for legacy compatibility
    final legacySizes = _sizeSections.expand((sec) => sec.sizes).toList();
    final legacyPricePerSqFt = _sizeSections.isNotEmpty
        ? double.parse((double.tryParse(_sizeSections.first.pricePerSqFtController.text.trim()) ?? 0.0).toStringAsFixed(2))
        : 0.0;

    // Enforce decimal constraints (max 2 decimal places for floats/doubles, and rounded integers for calculated prices)
    final newQuotation = {
      'id': quotationId,
      'name': name,
      'address': _addressController.text.trim(),
      'whatsapp': _whatsappController.text.trim(),
      'date': DateTime.now().toIso8601String(),
      'sizes': legacySizes.map((s) => {
        'length': double.parse(s['length']!.toStringAsFixed(2)),
        'width': double.parse(s['width']!.toStringAsFixed(2)),
        'area': double.parse(s['area']!.toStringAsFixed(2)), // Limit to two values after point
      }).toList(),
      'pricePerSqFt': legacyPricePerSqFt,
      'totalArea': double.parse(_totalArea.toStringAsFixed(2)),
      'totalPrice': _totalPrice.round(), // Calculated price -> integer
      'sizeSections': _sizeSections.map((sec) => {
        'title': sec.titleController.text.trim().isNotEmpty ? sec.titleController.text.trim() : sec.defaultTitle,
        'sizes': sec.sizes.map((s) => {
          'length': double.parse(s['length']!.toStringAsFixed(2)),
          'width': double.parse(s['width']!.toStringAsFixed(2)),
          'area': double.parse(s['area']!.toStringAsFixed(2)),
        }).toList(),
        'pricePerSqFt': double.parse((double.tryParse(sec.pricePerSqFtController.text.trim()) ?? 0.0).toStringAsFixed(2)),
        'totalArea': double.parse(sec.totalArea.toStringAsFixed(2)),
        'totalPrice': sec.totalPrice.round(),
      }).toList(),
      'extraCharges': _extraCharges.map((ec) => {
        'title': ec['title'],
        'qty': double.parse(ec['qty']!.toStringAsFixed(2)),
        'price': double.parse(ec['price']!.toStringAsFixed(2)),
        'total': ec['total']!.round(), // Calculated price -> integer
      }).toList(),
      'grandTotal': _grandTotal.round(), // Calculated price -> integer
      'createdBy': userId,
      'creatorName': creatorName,
    };

    // 1. Save locally to SharedPreferences first
    if (widget.existingQuotation != null) {
      final existingId = widget.existingQuotation!['id']?.toString();
      list.removeWhere((item) {
        try {
          final map = jsonDecode(item) as Map;
          return map['id']?.toString() == existingId;
        } catch (_) { return false; }
      });
    }
    list.insert(0, jsonEncode(newQuotation));
    await prefs.setStringList('saved_quotations', list);

    // 2. Upload to Firebase Realtime Database and create/update Customer
    String? customerId = await _saveToFirebase(
      newQuotation,
      name,
      _whatsappController.text.trim(),
      _addressController.text.trim(),
      quotationId,
      userId,
    );
    bool savedToCloud = customerId != null;
    String? cloudError;
    if (!savedToCloud) cloudError = "Failed to sync to cloud";

    if (!mounted) return;
    Navigator.of(context).pop(); // Close spinner dialog

    if (savedToCloud) {
      final successMessage = widget.existingQuotation != null ? 'Quotation Updated Successfully' : 'Quotation Saved Successfully';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(successMessage),
              ),
            ],
          ),
          backgroundColor: Colors.green.shade600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Saved locally, but failed to save to cloud: $cloudError'),
              ),
            ],
          ),
          backgroundColor: Colors.amber.shade800,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }

    if (widget.existingQuotation != null) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) Navigator.of(context)..pop()..pop();
      });
    } else if (savedToCloud) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          final customer = {
            'id': customerId,
            'name': name,
            'whatsapp': _whatsappController.text.trim(),
            'address': _addressController.text.trim(),
            'createdAt': DateTime.now().toIso8601String(),
          };
          
          if (widget.existingQuotation == null) {
            _clearAll();
          }
          
          Navigator.of(context).popUntil((route) => route.isFirst);
          Navigator.of(context).push(MaterialPageRoute(
            builder: (context) => CustomerDetailsPage(customer: customer),
          ));
        }
      });
    } else {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) Navigator.of(context).pop();
      });
    }
  }

  Future<Uint8List> _generatePdfData() async {
    final pdf = pw.Document();

    // Load company info from Firebase or SharedPreferences
    String companyName = 'RADHE SHYAM';
    String companyLogoBase64 = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUid = prefs.getString('user_uid');
      final user = FirebaseAuth.instance.currentUser;
      final uid = savedUid ?? user?.uid;

      if (uid != null) {
        final snap = await FirebaseDatabase.instance
            .ref('users/$uid')
            .get()
            .timeout(const Duration(seconds: 3));
        if (snap.exists && snap.value != null) {
          final data = snap.value as Map;
          companyName = (data['companyName']?.toString() ?? '').isNotEmpty
              ? data['companyName'].toString().toUpperCase()
              : companyName;
          companyLogoBase64 = data['companyLogo']?.toString() ?? '';
        }
      }
      if (companyLogoBase64.isEmpty) {
        final prefs = await SharedPreferences.getInstance();
        final cachedLogo = prefs.getString('user_company_logo') ?? '';
        if (cachedLogo.isNotEmpty) companyLogoBase64 = cachedLogo;
      }
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final cachedName = prefs.getString('user_company_name') ?? '';
      if (cachedName.isNotEmpty) companyName = cachedName.toUpperCase();
      companyLogoBase64 = prefs.getString('user_company_logo') ?? '';
    }

    // Decode company logo if available
    pw.MemoryImage? companyLogoImage;
    if (companyLogoBase64.isNotEmpty) {
      try {
        // Strip data URI prefix if present
        final base64Str = companyLogoBase64.contains(',')
            ? companyLogoBase64.split(',').last
            : companyLogoBase64;
        final bytes = base64Decode(base64Str);
        companyLogoImage = pw.MemoryImage(bytes);
      } catch (_) {
        companyLogoImage = null;
      }
    }
    
    final name = _nameController.text.trim();
    final address = _addressController.text.trim();
    final whatsapp = _whatsappController.text.trim();
    
    final primaryColor = PdfColor.fromHex('0F172A'); // Slate 900
    final secondaryColor = PdfColor.fromHex('475569'); // Slate 600
    final accentColor = PdfColor.fromHex('EA580C'); // Orange 600
    final lightBgColor = PdfColor.fromHex('F8FAFC'); // Slate 50
    final borderBgColor = PdfColor.fromHex('E2E8F0'); // Slate 200

    final headerStyle = pw.TextStyle(
      fontWeight: pw.FontWeight.bold,
      fontSize: 10,
      color: PdfColors.white,
    );
    
    final tableRowStyle = pw.TextStyle(
      fontSize: 9,
      color: primaryColor,
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (pw.Context context) {
          return [
            // Modern Header Section
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    // Company Logo or initial circle
                    if (companyLogoImage != null) ...[
                      pw.Container(
                        width: 52,
                        height: 52,
                        decoration: pw.BoxDecoration(
                          borderRadius: pw.BorderRadius.circular(8),
                          border: pw.Border.all(color: accentColor, width: 1.5),
                        ),
                        child: pw.ClipRRect(
                          horizontalRadius: 8,
                          verticalRadius: 8,
                          child: pw.Image(companyLogoImage, fit: pw.BoxFit.contain),
                        ),
                      ),
                      pw.SizedBox(width: 10),
                    ] else ...[
                      pw.Container(
                        width: 52,
                        height: 52,
                        decoration: pw.BoxDecoration(
                          color: accentColor,
                          borderRadius: pw.BorderRadius.circular(8),
                        ),
                        alignment: pw.Alignment.center,
                        child: pw.Text(
                          companyName.isNotEmpty ? companyName[0] : 'C',
                          style: pw.TextStyle(
                            fontSize: 26,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                      ),
                      pw.SizedBox(width: 10),
                    ],
                    pw.Text(
                      companyName,
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'QUOTATION',
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: primaryColor,
                        letterSpacing: 1,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      children: [
                        pw.Text(
                          'DATE: ',
                          style: pw.TextStyle(fontSize: 9, color: secondaryColor, fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Text(
                          DateTime.now().toLocal().toString().split(' ')[0],
                          style: pw.TextStyle(fontSize: 9, color: primaryColor, fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      children: [
                        pw.Text(
                          'QUOTATION ID: ',
                          style: pw.TextStyle(fontSize: 8, color: secondaryColor),
                        ),
                        pw.Text(
                          widget.existingQuotation?['displayId'] ?? (widget.existingQuotation?['id'] != null 
                              ? '#${widget.existingQuotation!['id'].toString().length > 6 ? widget.existingQuotation!['id'].toString().substring(widget.existingQuotation!['id'].toString().length - 6) : widget.existingQuotation!['id'].toString()}'
                              : '#${DateTime.now().millisecondsSinceEpoch.toString().substring(DateTime.now().millisecondsSinceEpoch.toString().length - 6)}'),
                          style: pw.TextStyle(fontSize: 8, color: primaryColor, fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            
            pw.SizedBox(height: 16),
            pw.Divider(color: borderBgColor, thickness: 1),
            pw.SizedBox(height: 16),

            // Customer Info card
            pw.Container(
              decoration: pw.BoxDecoration(
                color: lightBgColor,
                border: pw.Border(
                  left: pw.BorderSide(color: accentColor, width: 4),
                  top: pw.BorderSide(color: borderBgColor, width: 1),
                  right: pw.BorderSide(color: borderBgColor, width: 1),
                  bottom: pw.BorderSide(color: borderBgColor, width: 1),
                ),
              ),
              padding: const pw.EdgeInsets.all(12),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'QUOTATION PREPARED FOR:',
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: secondaryColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        name,
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                      if (address.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text(
                          address,
                          style: pw.TextStyle(fontSize: 9, color: secondaryColor),
                        ),
                      ],
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'WhatsApp: $whatsapp',
                        style: pw.TextStyle(fontSize: 9, color: secondaryColor, fontWeight: pw.FontWeight.bold),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'STATUS',
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: secondaryColor,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: pw.BoxDecoration(
                          color: PdfColor.fromHex('FEF3C7'), // Light yellow alert background
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          'ESTIMATE / PENDING',
                          style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('D97706'), // Warm yellow text
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            
            pw.SizedBox(height: 24),

            // Size Calculations Table
            if (_sizeSections.isNotEmpty) ...[
              pw.Row(
                children: [
                  pw.Container(
                    width: 3,
                    height: 12,
                    color: accentColor,
                  ),
                  pw.SizedBox(width: 6),
                  pw.Text(
                    'SIZE CALCULATIONS & METRICS',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: primaryColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8),

              pw.Table(
                border: pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: borderBgColor, width: 0.5),
                  bottom: pw.BorderSide(color: borderBgColor, width: 1),
                ),
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(2),
                  2: const pw.FlexColumnWidth(2.5),
                  3: const pw.FlexColumnWidth(2),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: primaryColor,
                      borderRadius: const pw.BorderRadius.only(
                        topLeft: pw.Radius.circular(4),
                        topRight: pw.Radius.circular(4),
                      ),
                    ),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('ITEM / DESCRIPTION', style: headerStyle, textAlign: pw.TextAlign.left),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('AREA (SQ. FT)', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('RATE (RS / SQ. FT)', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('SUBTOTAL (RS)', style: headerStyle, textAlign: pw.TextAlign.right),
                      ),
                    ],
                  ),
                  ...List.generate(_sizeSections.length, (index) {
                    final sec = _sizeSections[index];
                    final isEven = index % 2 == 0;
                    final title = sec.titleController.text.trim().isNotEmpty ? sec.titleController.text.trim() : sec.defaultTitle;
                    final secArea = sec.totalArea;
                    final secRate = double.tryParse(sec.pricePerSqFtController.text.trim()) ?? 0.0;
                    final secTotal = sec.totalPrice;
                    
                    return pw.TableRow(
                      decoration: pw.BoxDecoration(
                        color: isEven ? PdfColors.white : lightBgColor,
                      ),
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text(title, style: tableRowStyle, textAlign: pw.TextAlign.left),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text('${secArea.toStringAsFixed(2)} Sq.Ft', style: tableRowStyle, textAlign: pw.TextAlign.center),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text(secRate.toStringAsFixed(2), style: tableRowStyle, textAlign: pw.TextAlign.center),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text('${secTotal.round()}', style: tableRowStyle, textAlign: pw.TextAlign.right),
                        ),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 8),

              // Summary row for all sizes combined
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: pw.BoxDecoration(
                  color: lightBgColor,
                  border: pw.Border.all(color: borderBgColor, width: 1),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'TOTAL COMBINED DIMENSIONS SUMMARY',
                      style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: secondaryColor),
                    ),
                    pw.Text(
                      'Total Area: ${_totalArea.toStringAsFixed(2)} Sq.Ft   |   Subtotal: Rs. ${_totalPrice.round()}',
                      style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: accentColor),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),
            ],

            // Extra Charges Table
            if (_extraCharges.isNotEmpty) ...[
              pw.Row(
                children: [
                  pw.Container(
                    width: 3,
                    height: 12,
                    color: accentColor,
                  ),
                  pw.SizedBox(width: 6),
                  pw.Text(
                    'ADDITIONAL & CUSTOM CHARGES',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: primaryColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              
              pw.Table(
                border: pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: borderBgColor, width: 0.5),
                  bottom: pw.BorderSide(color: borderBgColor, width: 1),
                ),
                columnWidths: {
                  0: const pw.FlexColumnWidth(3),
                  1: const pw.FlexColumnWidth(1),
                  2: const pw.FlexColumnWidth(1.2),
                  3: const pw.FlexColumnWidth(1.2),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: secondaryColor,
                      borderRadius: const pw.BorderRadius.only(
                        topLeft: pw.Radius.circular(4),
                        topRight: pw.Radius.circular(4),
                      ),
                    ),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('CHARGE NAME', style: headerStyle, textAlign: pw.TextAlign.left),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('QTY', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('PRICE', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('TOTAL', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                    ],
                  ),
                  ...List.generate(_extraCharges.length, (index) {
                    final ec = _extraCharges[index];
                    final isEven = index % 2 == 0;
                    return pw.TableRow(
                      decoration: pw.BoxDecoration(
                        color: isEven ? PdfColors.white : lightBgColor,
                      ),
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text(ec['title']?.toString() ?? 'Item', style: tableRowStyle, textAlign: pw.TextAlign.left),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text(ec['qty']!.toStringAsFixed(2), style: tableRowStyle, textAlign: pw.TextAlign.center),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text(ec['price']!.toStringAsFixed(2), style: tableRowStyle, textAlign: pw.TextAlign.center),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text('${ec['total']!.round()}', style: tableRowStyle, textAlign: pw.TextAlign.center),
                        ),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 20),
            ],

            // Decorative spacer and grand total box
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Terms & Notes Box
                pw.Container(
                  width: 310,
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    color: lightBgColor,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: borderBgColor, width: 0.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'TERMS & CONDITIONS:',
                        style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: secondaryColor),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '1. 50% payment must be made in advance.',
                        style: pw.TextStyle(fontSize: 6.5, color: secondaryColor),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '2. Measurements taken are for an initial estimate only. Final measurements will be taken after work completion, and the final bill will be based on those exact measurements.',
                        style: pw.TextStyle(fontSize: 6.5, color: secondaryColor),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '3. The remaining payment must be cleared immediately upon completion.',
                        style: pw.TextStyle(fontSize: 6.5, color: secondaryColor),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '4. Please inspect the work upon completion; no disputes or complaints will be entertained afterward.',
                        style: pw.TextStyle(fontSize: 6.5, color: secondaryColor),
                      ),
                    ],
                  ),
                ),
                
                // Prominent Grand Total Block
                pw.Container(
                  width: 180,
                  padding: const pw.EdgeInsets.symmetric(vertical: 14),
                  decoration: pw.BoxDecoration(
                    color: accentColor,
                    borderRadius: pw.BorderRadius.circular(8),
                    boxShadow: [
                      pw.BoxShadow(
                        color: PdfColor.fromHex('EA580C'),
                        blurRadius: 4,
                        offset: const PdfPoint(0, 2),
                      ),
                    ],
                  ),
                  child: pw.Column(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text(
                        'GRAND TOTAL',
                        style: pw.TextStyle(
                          color: PdfColor.fromHex('FFEDD5'), // Soft warm white/orange
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 10,
                          letterSpacing: 1.2,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        'Rs. ${_grandTotal.round()}',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 22,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            
            pw.Spacer(),

            // Professional closing and signature section
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Prepared By:',
                      style: pw.TextStyle(fontSize: 8, color: secondaryColor, fontStyle: pw.FontStyle.italic),
                    ),
                    pw.SizedBox(height: 20),
                    pw.Container(
                      width: 120,
                      height: 0.5,
                      color: secondaryColor,
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      companyName,
                      style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: primaryColor),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Customer Acceptance:',
                      style: pw.TextStyle(fontSize: 8, color: secondaryColor, fontStyle: pw.FontStyle.italic),
                    ),
                    pw.SizedBox(height: 20),
                    pw.Container(
                      width: 120,
                      height: 0.5,
                      color: secondaryColor,
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Authorized Signatory',
                      style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: primaryColor),
                    ),
                  ],
                ),
              ],
            ),
            
            pw.SizedBox(height: 24),
            
            // Footer Note
            pw.Container(
              alignment: pw.Alignment.center,
              padding: const pw.EdgeInsets.only(top: 8),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  top: pw.BorderSide(color: borderBgColor, width: 0.5),
                ),
              ),
              child: pw.Text(
                'Thank you for your business! For inquiries, email support@radheshyam.com or contact us on WhatsApp.',
                style: pw.TextStyle(fontSize: 7.5, color: secondaryColor, fontStyle: pw.FontStyle.italic),
              ),
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  Future<void> _sendQuotation() async {
    if (!_validateCustomerDetails()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please check Customer Details validation errors.'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    if (!_calculateAllSizeSections() || !_calculateGrandTotal()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please check Size Calculation and Extra Charges validation errors.'),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    final name = _nameController.text.trim();
    final whatsapp = _whatsappController.text.trim();

    // Show a premium loading spinner dialog to keep user informed of background processing
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Center(
        child: Card(
          elevation: 12,
          shadowColor: Colors.black26,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: 240,
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 28.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  height: 48,
                  width: 48,
                  child: CircularProgressIndicator(
                    strokeWidth: 4,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.deepOrange),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Preparing Quotation...',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: Colors.black87,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Saving & Generating PDF',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade500,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final quotationId = widget.existingQuotation?['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString();
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('saved_quotations') ?? [];
      // Resolve userId from Firebase users table by username, falling back to auth UID
      final userId = await _resolveUserId();
      final creatorName = prefs.getString('user_username') ?? 'Anonymous';

      // Flatten all sizes for legacy compatibility
      final legacySizes = _sizeSections.expand((sec) => sec.sizes).toList();
      final legacyPricePerSqFt = _sizeSections.isNotEmpty
          ? double.parse((double.tryParse(_sizeSections.first.pricePerSqFtController.text.trim()) ?? 0.0).toStringAsFixed(2))
          : 0.0;

      // Structure database payload strictly and format float/double to max 2 decimal places
      final newQuotation = {
        'id': quotationId,
        'name': name,
        'address': _addressController.text.trim(),
        'whatsapp': whatsapp,
        'date': DateTime.now().toIso8601String(),
        'sizes': legacySizes.map((s) => {
          'length': double.parse(s['length']!.toStringAsFixed(2)),
          'width': double.parse(s['width']!.toStringAsFixed(2)),
          'area': double.parse(s['area']!.toStringAsFixed(2)),
        }).toList(),
        'pricePerSqFt': legacyPricePerSqFt,
        'totalArea': double.parse(_totalArea.toStringAsFixed(2)),
        'totalPrice': _totalPrice.round(),
        'sizeSections': _sizeSections.map((sec) => {
          'title': sec.titleController.text.trim().isNotEmpty ? sec.titleController.text.trim() : sec.defaultTitle,
          'sizes': sec.sizes.map((s) => {
            'length': double.parse(s['length']!.toStringAsFixed(2)),
            'width': double.parse(s['width']!.toStringAsFixed(2)),
            'area': double.parse(s['area']!.toStringAsFixed(2)),
          }).toList(),
          'pricePerSqFt': double.parse((double.tryParse(sec.pricePerSqFtController.text.trim()) ?? 0.0).toStringAsFixed(2)),
          'totalArea': double.parse(sec.totalArea.toStringAsFixed(2)),
          'totalPrice': sec.totalPrice.round(),
        }).toList(),
        'extraCharges': _extraCharges.map((ec) => {
          'title': ec['title'],
          'qty': double.parse(ec['qty']!.toStringAsFixed(2)),
          'price': double.parse(ec['price']!.toStringAsFixed(2)),
          'total': ec['total']!.round(),
        }).toList(),
        'grandTotal': _grandTotal.round(),
        'createdBy': userId,
        'creatorName': creatorName,
      };

      // 1. Save locally to SharedPreferences first
      if (widget.existingQuotation != null) {
        final existingId = widget.existingQuotation!['id']?.toString();
        list.removeWhere((item) {
          try {
            final map = jsonDecode(item) as Map;
            return map['id']?.toString() == existingId;
          } catch (_) { return false; }
        });
      }
      list.insert(0, jsonEncode(newQuotation));
      await prefs.setStringList('saved_quotations', list);

      // 2. Upload to Firebase Realtime Database and create/update Customer
      //    Offline caching handles eventual sync, so do not block flow if cloud times out
      await _saveToFirebase(
        newQuotation,
        name,
        whatsapp,
        _addressController.text.trim(),
        quotationId,
        userId,
      );

      // 3. Generate beautiful premium PDF
      final pdfData = await _generatePdfData();
      final tempDir = await getTemporaryDirectory();
      final sanitizedName = name.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
      final pdfPath = '${tempDir.path}/Quotation_$sanitizedName.pdf';
      final file = File(pdfPath);
      await file.writeAsBytes(pdfData);

      // 4. Copy text message to clipboard for backup/compatibility (ensures customer is addressed nicely)
      final textCaption = '$name, Your quotation';
      await Clipboard.setData(ClipboardData(text: textCaption));

      // Dismiss the spinner dialog immediately before bringing up the share sheet
      if (mounted) {
        Navigator.of(context).pop();
      }

      // 5. Send PDF directly to WhatsApp via native Android MethodChannel
      //    This bypasses the OS share sheet and opens WhatsApp contact picker directly.
      const whatsappChannel = MethodChannel('com.example.radhe_shyam/whatsapp');

      // Normalize phone: strip non-digits, strip leading zeros, and handle country code
      String rawPhone = whatsapp.replaceAll(RegExp(r'[^\d]'), '');
      while (rawPhone.startsWith('0')) {
        rawPhone = rawPhone.substring(1);
      }
      String normalizedPhone = rawPhone;
      if (rawPhone.length == 10) {
        normalizedPhone = '91$rawPhone';
      } else if (rawPhone.length > 10 && !rawPhone.startsWith('91')) {
        normalizedPhone = '91$rawPhone';
      }

      await whatsappChannel.invokeMethod('shareToWhatsApp', {
        'filePath': pdfPath,
        'text': textCaption,
        'phone': normalizedPhone,
      });

      // Show a floating green snackbar confirming successful action
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Quotation saved & shared successfully!',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );

        if (widget.existingQuotation != null) {
          Future.delayed(const Duration(milliseconds: 1000), () {
            if (mounted) {
              Navigator.of(context)..pop()..pop();
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Dismiss spinner
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error preparing quotation: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    }
  }

  InputDecoration _buildInputDecoration({
    required String hintText,
    IconData? prefixIcon,
    String? errorText,
    Widget? suffixIcon,
    Color? fillColor,
    EdgeInsetsGeometry? contentPadding,
    BoxConstraints? prefixIconConstraints,
  }) {
    return InputDecoration(
      hintText: hintText,
      errorText: errorText,
      hintStyle: TextStyle(
        color: Colors.blueGrey.shade300,
        fontSize: 13,
      ),
      filled: true,
      fillColor: fillColor ?? const Color(0xFFF8FAFC),
      contentPadding: contentPadding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      prefixIcon: prefixIcon != null
          ? (prefixIconConstraints != null
              ? Padding(
                  padding: const EdgeInsets.only(left: 8, right: 4),
                  child: Icon(
                    prefixIcon,
                    color: Colors.blueGrey.shade400,
                    size: 16,
                  ),
                )
              : Icon(
                  prefixIcon,
                  color: Colors.blueGrey.shade400,
                  size: 18,
                ))
          : null,
      prefixIconConstraints: prefixIconConstraints,
      suffixIcon: suffixIcon,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Colors.blueGrey.shade100,
          width: 1.0,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Colors.deepOrange,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Colors.red.shade400,
          width: 1.0,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Colors.red.shade400,
          width: 1.5,
        ),
      ),
    );
  }

  Widget _buildLabeledTextField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    IconData? prefixIcon,
    String? errorText,
    TextInputType? keyboardType,
    bool readOnly = false,
    Color? fillColor,
    List<TextInputFormatter>? inputFormatters,
    FocusNode? focusNode,
    VoidCallback? onSubmitted,
    TextInputAction textInputAction = TextInputAction.next,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.blueGrey.shade900,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          focusNode: focusNode,
          readOnly: readOnly,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          textInputAction: textInputAction,
          onSubmitted: (_) {
            if (onSubmitted != null) {
              onSubmitted();
            } else {
              FocusScope.of(context).nextFocus();
            }
          },
          style: TextStyle(
            color: readOnly ? Colors.blueGrey.shade700 : Colors.black87,
            fontWeight: readOnly ? FontWeight.w700 : FontWeight.normal,
            fontSize: 14,
          ),
          decoration: _buildInputDecoration(
            hintText: hintText,
            prefixIcon: prefixIcon,
            errorText: errorText,
            fillColor: fillColor,
          ),
        ),
      ],
    );
  }

  Widget _buildSectionCard({
    required String title,
    required String description,
    required IconData icon,
    required String index,
    required Color accentColor,
    required Widget child,
    VoidCallback? onDelete,
    bool isCollapsed = false,
    VoidCallback? onToggleCollapse,
    Widget? collapsedSummary,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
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
            // Local blurry blobs inside the card background
            Positioned(
              top: -40,
              right: -30,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.amber.withValues(alpha: 0.22),
                ),
              ),
            ),
            Positioned(
              bottom: -50,
              left: -30,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.deepOrange.withValues(alpha: 0.18),
                ),
              ),
            ),
            // BackdropFilter to blur the circles and merge them
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: Container(color: Colors.transparent),
              ),
            ),
            // Semi-transparent gradient container for content
            Container(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: accentColor, width: 5),
                ),
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.72),
                    Colors.white.withValues(alpha: 0.85),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: onToggleCollapse != null ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
                          onTap: onToggleCollapse,
                          child: Row(
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: accentColor.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Icon(icon, color: accentColor, size: 22),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.blueGrey.shade900,
                                              letterSpacing: -0.2,
                                            ),
                                          ),
                                          Text(
                                            description,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.blueGrey.shade500,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.blueGrey.shade50.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  index,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.blueGrey.shade700,
                                  ),
                                ),
                              ),
                              if (onToggleCollapse != null) ...[
                                const SizedBox(width: 8),
                                Icon(
                                  isCollapsed
                                      ? Icons.keyboard_arrow_down_rounded
                                      : Icons.keyboard_arrow_up_rounded,
                                  color: Colors.blueGrey.shade600,
                                  size: 24,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (onDelete != null) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade600, size: 20),
                          onPressed: onDelete,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          splashRadius: 20,
                        ),
                      ],
                    ],
                  ),
                  if (isCollapsed) ...[
                    collapsedSummary ?? const SizedBox.shrink(),
                  ] else ...[
                    const SizedBox(height: 20),
                    child,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardActionButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    required Color color,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.5), width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          backgroundColor: color.withValues(alpha: 0.01),
        ),
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.1,
          ),
        ),
      ),
    );
  }

  Widget _buildCalculationButton({
    required String label,
    required VoidCallback onPressed,
    required Color color,
  }) {
    return Container(
      width: double.infinity,
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [color, color.withValues(alpha: 0.85)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }

  Widget _buildAddedSizesListForSection(_SizeSection sec) {
    if (sec.sizes.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Added Dimensions (${sec.sizes.length})',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.blueGrey.shade700,
              ),
            ),
            Icon(Icons.check_circle_rounded, color: Colors.green.shade600, size: 16),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.blueGrey.shade100, width: 1),
          ),
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.blueGrey.shade50.withValues(alpha: 0.5),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        'DIMENSION SIZE',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueGrey.shade700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Text(
                        'AREA',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueGrey.shade700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 32),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sec.sizes.length,
                separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                itemBuilder: (context, index) {
                  final size = sec.sizes[index];
                  final length = size['length']!;
                  final width = size['width']!;
                  final area = size['area']!;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${length.toStringAsFixed(1)}" × ${width.toStringAsFixed(1)}"',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.blueGrey.shade900,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Dimension ${index + 1}',
                                style: TextStyle(
                                  color: Colors.blueGrey.shade400,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 4,
                          child: Text(
                            '${area.toStringAsFixed(2)} Sq.Ft',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Colors.blueGrey.shade900,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Material(
                            color: Colors.transparent,
                            child: IconButton(
                              icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade400, size: 18),
                              onPressed: () => _removeSizeFromSection(sec, index),
                              splashRadius: 18,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAddedChargesList() {
    if (_extraCharges.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Added Extra Charges (${_extraCharges.length})',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.blueGrey.shade700,
              ),
            ),
            Icon(Icons.payments_outlined, color: Colors.amber.shade700, size: 16),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.blueGrey.shade100, width: 1),
          ),
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.blueGrey.shade50.withValues(alpha: 0.5),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        'CHARGE DETAILS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueGrey.shade700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'QTY × RATE',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueGrey.shade700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'TOTAL',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueGrey.shade700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 32),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _extraCharges.length,
                separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                itemBuilder: (context, index) {
                  final charge = _extraCharges[index];
                  final title = charge['title'] ?? 'Extra Charge';
                  final qty = charge['qty']!;
                  final price = charge['price']!;
                  final total = charge['total']!;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.blueGrey.shade900,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Extra Charge ${index + 1}',
                                style: TextStyle(
                                  color: Colors.blueGrey.shade400,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            '${qty.toStringAsFixed(1)} × ₹${price.toStringAsFixed(2)}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.blueGrey.shade600,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            '₹ ${total.toStringAsFixed(2)}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Colors.blueGrey.shade900,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Material(
                            color: Colors.transparent,
                            child: IconButton(
                              icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade400, size: 18),
                              onPressed: () => _removeExtraCharge(index),
                              splashRadius: 18,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSoftResultsBox({
    required String label1,
    required String value1,
    required String label2,
    required String value2,
  }) {
    const boxColor = Color(0xFF0A3C7A);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: boxColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: boxColor.withValues(alpha: 0.18), width: 1.2),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueGrey.shade700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    value1,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: boxColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label2,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueGrey.shade700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    value2,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: boxColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSoftGrandTotalBox() {
    const boxColor = Color(0xFF0A3C7A);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: boxColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: boxColor.withValues(alpha: 0.18), width: 1.2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              'Grand Total:',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.blueGrey.shade800,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '₹ ${_grandTotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: boxColor,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFC),
      body: Stack(
        children: [
          // Blurry orange and yellow theme color blobs in the background
          Positioned(
            top: 80,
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
            top: 450,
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
            bottom: 50,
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
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title & Clear Header Action
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Calculation',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.blueGrey.shade900,
                    letterSpacing: -0.5,
                  ),
                ),
                TextButton.icon(
                  onPressed: _clearAll,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text(
                    'Clear',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Card 1: Customer Details
            _buildSectionCard(
              title: 'Customer Details',
              description: 'Client name, delivery address, and WhatsApp info',
              icon: Icons.person_pin_rounded,
              index: '01',
              accentColor: primaryColor,
              isCollapsed: _isCustomerDetailsCollapsed,
              onToggleCollapse: () {
                setState(() {
                  _isCustomerDetailsCollapsed = !_isCustomerDetailsCollapsed;
                });
              },
              child: Column(
                children: [
                  _buildLabeledTextField(
                    label: 'Customer Name',
                    controller: _nameController,
                    focusNode: _nameFocusNode,
                    onSubmitted: () => _addressFocusNode.requestFocus(),
                    hintText: 'Enter Customer Name',
                    prefixIcon: Icons.person_rounded,
                    errorText: _nameError,
                  ),
                  const SizedBox(height: 14),
                  _buildLabeledTextField(
                    label: 'Address',
                    controller: _addressController,
                    focusNode: _addressFocusNode,
                    onSubmitted: () => _whatsappFocusNode.requestFocus(),
                    hintText: 'Enter Address',
                    prefixIcon: Icons.location_on_rounded,
                  ),
                  const SizedBox(height: 14),
                  _buildLabeledTextField(
                    label: 'WhatsApp Number',
                    controller: _whatsappController,
                    focusNode: _whatsappFocusNode,
                    textInputAction: TextInputAction.done,
                    onSubmitted: () => FocusScope.of(context).unfocus(),
                    keyboardType: TextInputType.phone,
                    hintText: 'Enter WhatsApp Number',
                    prefixIcon: Icons.phone_iphone_rounded,
                    errorText: _whatsappError,
                  ),
                ],
              ),
            ),

            // Card 2: Size Calculations
            _buildSectionCard(
              title: 'Size Calculations',
              description: 'Calculate dimension area and standard rates for all sections',
              icon: Icons.square_foot_rounded,
              index: '02',
              accentColor: primaryColor,
              isCollapsed: _isSizeCalculationsCollapsed,
              onToggleCollapse: () {
                setState(() {
                  _isSizeCalculationsCollapsed = !_isSizeCalculationsCollapsed;
                });
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._sizeSections.map((sec) {
                    final sectionIndex = _sizeSections.indexOf(sec);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.blueGrey.shade50.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.blueGrey.shade100),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _buildLabeledTextField(
                                  label: 'Section Label / Name',
                                  controller: sec.titleController,
                                  focusNode: sec.titleFocusNode,
                                  onSubmitted: () => sec.sizeRows.first.lengthFocusNode.requestFocus(),
                                  hintText: 'e.g. Window 1, Door, etc.',
                                  prefixIcon: Icons.label_important_outline_rounded,
                                ),
                              ),
                              if (_sizeSections.length > 1) ...[
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(top: 24),
                                  child: IconButton(
                                    icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade600, size: 24),
                                    onPressed: () => _removeSizeSection(sectionIndex),
                                    splashRadius: 22,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 16),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Header Row
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Length (Inch)',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blueGrey.shade900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Width (Inch)',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blueGrey.shade900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 40), // matching minus button width (32px + 8px space)
                                ],
                              ),
                              const SizedBox(height: 8),
                              // Dynamic Size Input Rows
                              Column(
                                children: List.generate(sec.sizeRows.length, (index) {
                                  final row = sec.sizeRows[index];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: row.lengthController,
                                            focusNode: row.lengthFocusNode,
                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                            textInputAction: TextInputAction.next,
                                            onSubmitted: (_) => row.widthFocusNode.requestFocus(),
                                            style: const TextStyle(
                                              color: Colors.black87,
                                              fontSize: 14,
                                            ),
                                            decoration: _buildInputDecoration(
                                              hintText: 'e.g. 12',
                                              prefixIcon: Icons.straighten_rounded,
                                              errorText: row.lengthError,
                                              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                              prefixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: TextField(
                                            controller: row.widthController,
                                            focusNode: row.widthFocusNode,
                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                            textInputAction: TextInputAction.next,
                                            onSubmitted: (_) {
                                              if (index + 1 < sec.sizeRows.length) {
                                                sec.sizeRows[index + 1].lengthFocusNode.requestFocus();
                                              } else {
                                                sec.pricePerSqFtFocusNode.requestFocus();
                                              }
                                            },
                                            style: const TextStyle(
                                              color: Colors.black87,
                                              fontSize: 14,
                                            ),
                                            decoration: _buildInputDecoration(
                                              hintText: 'e.g. 12',
                                              prefixIcon: Icons.straighten_rounded,
                                              errorText: row.widthError,
                                              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                              prefixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 32,
                                          height: 48, // matching text field default height
                                          child: sec.sizeRows.length > 1
                                              ? Padding(
                                                  padding: const EdgeInsets.only(top: 4),
                                                  child: Material(
                                                    color: Colors.transparent,
                                                    child: IconButton(
                                                      icon: Icon(
                                                        Icons.remove_circle_outline_rounded,
                                                        color: Colors.red.shade400,
                                                        size: 22,
                                                      ),
                                                      onPressed: () => _removeSizeRowFromSection(sec, index),
                                                      splashRadius: 20,
                                                      padding: EdgeInsets.zero,
                                                      constraints: const BoxConstraints(),
                                                    ),
                                                  ),
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _buildCardActionButton(
                            label: 'Add Size',
                            icon: Icons.add_rounded,
                            onPressed: () => _addSizeRowToSection(sec),
                            color: primaryColor,
                          ),
                          _buildAddedSizesListForSection(sec),
                          const SizedBox(height: 18),
                          _buildLabeledTextField(
                            label: 'Price Per Sq.Ft',
                            controller: sec.pricePerSqFtController,
                            focusNode: sec.pricePerSqFtFocusNode,
                            textInputAction: TextInputAction.done,
                            onSubmitted: () => FocusScope.of(context).unfocus(),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            hintText: 'e.g. 45.00',
                            prefixIcon: Icons.currency_rupee_rounded,
                            errorText: sec.pricePerSqFtError,
                          ),
                          const SizedBox(height: 14),
                          _buildCalculationButton(
                            label: 'Calculate',
                            onPressed: () => _calculateSectionPrice(sec),
                            color: const Color(0xFF0A3C7A),
                          ),
                          const SizedBox(height: 16),
                          _buildSoftResultsBox(
                            label1: 'Total Area:',
                            value1: '${sec.totalArea.toStringAsFixed(2)} Sq.Ft',
                            label2: 'Total Price:',
                            value2: '₹ ${sec.totalPrice.toStringAsFixed(2)}',
                          ),
                        ],
                      ),
                    );
                  }),
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    child: _buildCardActionButton(
                      label: 'Add Size Calculation Section',
                      icon: Icons.add_circle_outline_rounded,
                      onPressed: _addSection,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),

            // Card 3: Extra Charges
            _buildSectionCard(
              title: 'Extra Charges',
              description: 'Additional materials, service fees, or customizations',
              icon: Icons.payments_rounded,
              index: '03',
              accentColor: primaryColor,
              isCollapsed: _isExtraChargesCollapsed,
              onToggleCollapse: () {
                setState(() {
                  _isExtraChargesCollapsed = !_isExtraChargesCollapsed;
                });
              },
              child: Column(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Dynamic Extra Charge Input Rows
                      Column(
                        children: List.generate(_extraChargeRows.length, (index) {
                          final row = _extraChargeRows[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: row.titleController,
                                        focusNode: row.titleFocusNode,
                                        textInputAction: TextInputAction.next,
                                        onSubmitted: (_) => row.qtyFocusNode.requestFocus(),
                                        style: const TextStyle(
                                          color: Colors.black87,
                                          fontSize: 14,
                                        ),
                                        decoration: _buildInputDecoration(
                                          hintText: 'Enter Charge Name (e.g. Transport, Installation)',
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                        ),
                                      ),
                                    ),
                                    if (_extraChargeRows.length > 1) ...[
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 32,
                                        height: 48,
                                        child: Material(
                                          color: Colors.transparent,
                                          child: IconButton(
                                            icon: Icon(
                                              Icons.remove_circle_outline_rounded,
                                              color: Colors.red.shade600,
                                              size: 20,
                                            ),
                                            onPressed: () => _removeExtraChargeRow(index),
                                            splashRadius: 16,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 8),
                                // Local headers
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        'Qty',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blueGrey.shade600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        'Price',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blueGrey.shade600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        'Total',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blueGrey.shade600,
                                        ),
                                      ),
                                    ),
                                    if (_extraChargeRows.length > 1) const SizedBox(width: 40),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: row.qtyController,
                                        focusNode: row.qtyFocusNode,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        textInputAction: TextInputAction.next,
                                        onSubmitted: (_) => row.priceFocusNode.requestFocus(),
                                        style: const TextStyle(
                                          color: Colors.black87,
                                          fontSize: 14,
                                        ),
                                        decoration: _buildInputDecoration(
                                          hintText: '1.0',
                                          errorText: row.qtyError,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 3,
                                      child: TextField(
                                        controller: row.priceController,
                                        focusNode: row.priceFocusNode,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        textInputAction: index == _extraChargeRows.length - 1
                                            ? TextInputAction.done
                                            : TextInputAction.next,
                                        onSubmitted: (_) {
                                          if (index + 1 < _extraChargeRows.length) {
                                            _extraChargeRows[index + 1].titleFocusNode.requestFocus();
                                          } else {
                                            FocusScope.of(context).unfocus();
                                          }
                                        },
                                        style: const TextStyle(
                                          color: Colors.black87,
                                          fontSize: 14,
                                        ),
                                        decoration: _buildInputDecoration(
                                          hintText: 'e.g. 100',
                                          prefixIcon: Icons.currency_rupee_rounded,
                                          errorText: row.priceError,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                          prefixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 3,
                                      child: TextField(
                                        controller: row.totalController,
                                        readOnly: true,
                                        focusNode: row.totalFocusNode,
                                        style: TextStyle(
                                          color: Colors.blueGrey.shade700,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                        decoration: _buildInputDecoration(
                                          hintText: '0.00',
                                          prefixIcon: Icons.currency_rupee_rounded,
                                          fillColor: Colors.blueGrey.shade50.withValues(alpha: 0.35),
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                          prefixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                        ),
                                      ),
                                    ),
                                    if (_extraChargeRows.length > 1) const SizedBox(width: 40),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildCardActionButton(
                    label: 'Add Extra Charge',
                    icon: Icons.add_rounded,
                    onPressed: _addExtraCharge,
                    color: primaryColor,
                  ),
                  _buildAddedChargesList(),
                  const SizedBox(height: 18),
                  _buildCalculationButton(
                    label: 'Calculate Grand Total',
                    onPressed: _calculateGrandTotal,
                    color: const Color(0xFF0A3C7A),
                  ),
                  const SizedBox(height: 16),
                  _buildSoftGrandTotalBox(),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Bottom Actions (Horizontal Row, side-by-side solid orange buttons)
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [Colors.deepOrange, Color(0xFFFFA000)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.deepOrange.withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: TextButton.icon(
                      onPressed: _saveQuotation,
                      icon: const Icon(Icons.save_rounded, color: Colors.white, size: 20),
                      label: const Text(
                        'Save',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [Colors.deepOrange, Color(0xFFFFA000)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.deepOrange.withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: TextButton.icon(
                      onPressed: _sendQuotation,
                      icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                      label: const Text(
                        'Send',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 48),
          ],
        ),
      ),
        ],
      ),
    );
  }
}
