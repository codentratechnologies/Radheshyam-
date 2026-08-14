import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../utils/pdf_generator.dart';
import 'quotation_page.dart';

class QuotationDetailsPage extends StatefulWidget {
  final Map<String, dynamic> quotation;

  const QuotationDetailsPage({super.key, required this.quotation});

  @override
  State<QuotationDetailsPage> createState() => _QuotationDetailsPageState();
}

class _QuotationDetailsPageState extends State<QuotationDetailsPage> {
  late Map<String, dynamic> quotation;

  @override
  void initState() {
    super.initState();
    quotation = widget.quotation;
  }

  String _formatDate(String? isoDate) {
    if (isoDate == null) return '';
    try {
      final dt = DateTime.parse(isoDate);
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      
      final day = dt.day.toString().padLeft(2, '0');
      final month = months[dt.month - 1];
      final year = dt.year;
      
      int hour = dt.hour;
      final minute = dt.minute.toString().padLeft(2, '0');
      final ampm = hour >= 12 ? 'PM' : 'AM';
      if (hour > 12) hour -= 12;
      if (hour == 0) hour = 12;
      final hourStr = hour.toString().padLeft(2, '0');
      
      return '$day $month $year, $hourStr:$minute $ampm';
    } catch (_) {
      return '';
    }
  }

  String _formatCurrency(dynamic amount) {
    if (amount == null) return '₹0';
    return '₹${amount.toString()}';
  }

  @override
  Widget build(BuildContext context) {
    final formIdStr = quotation['id']?.toString() ?? '';
    final fallbackId = formIdStr.length > 6 
        ? '#${formIdStr.substring(formIdStr.length - 6)}' 
        : (formIdStr.isNotEmpty ? '#$formIdStr' : '');
    final formId = quotation['displayId'] ?? fallbackId;
    final sizes = (quotation['sizes'] as List<dynamic>?) ?? [];
    final sizeSections = (quotation['sizeSections'] as List<dynamic>?) ?? [];
    final extraCharges = (quotation['extraCharges'] as List<dynamic>?) ?? [];

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFC),
      body: Stack(
        children: [
          // Background blobs
          Positioned(
            top: -50,
            left: -50,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.deepOrange.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned(
            bottom: -100,
            right: -80,
            child: Container(
              width: 350,
              height: 350,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.amber.withValues(alpha: 0.15),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Custom App Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.deepOrange.shade600, size: 22),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Quotation $formId',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.blueGrey.shade900,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      // Edit Button
                      IconButton(
                        icon: Icon(Icons.edit_rounded,
                            color: Colors.deepOrange.shade600, size: 24),
                        onPressed: () async {
                          final updatedQuotation = await Navigator.of(context).push(MaterialPageRoute(
                            builder: (context) => QuotationPage(existingQuotation: quotation),
                          ));
                          if (updatedQuotation != null && updatedQuotation is Map<String, dynamic>) {
                            setState(() {
                              quotation = updatedQuotation;
                            });
                          }
                        },
                      ),
                      const SizedBox(width: 4),
                      // Share Button
                      IconButton(
                        icon: Icon(Icons.share_rounded,
                            color: Colors.deepOrange.shade600, size: 24),
                        onPressed: () async {
                          final whatsapp = quotation['whatsapp']?.toString() ?? '';
                          if (whatsapp.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('No WhatsApp number provided.')),
                            );
                            return;
                          }

                          // Show loading
                          showDialog(
                            context: context,
                            barrierDismissible: false,
                            builder: (context) => Center(
                              child: Card(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                child: const Padding(
                                  padding: EdgeInsets.all(24.0),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircularProgressIndicator(color: Colors.deepOrange),
                                      SizedBox(height: 16),
                                      Text('Generating PDF...', style: TextStyle(fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );

                          try {
                            final pdfData = await PdfGenerator.generate(quotation);
                            final tempDir = await getTemporaryDirectory();
                            final pdfPath = '${tempDir.path}/Quotation_${DateTime.now().millisecondsSinceEpoch}.pdf';
                            final file = File(pdfPath);
                            await file.writeAsBytes(pdfData);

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

                            // Send via native WhatsApp channel
                            const platform = MethodChannel('com.example.radhe_shyam/whatsapp');
                            await platform.invokeMethod('shareToWhatsApp', {
                              'filePath': pdfPath,
                              'text': 'Hello ${quotation['name']}, here is your requested calculation form.',
                              'phone': normalizedPhone,
                            });

                            if (context.mounted) {
                              Navigator.pop(context); // Close loading dialog
                            }
                          } catch (e) {
                            if (context.mounted) {
                              Navigator.pop(context); // Close loading dialog
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Error generating PDF: $e')),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ),

                // Main Content
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Customer Details Card
                        _buildSectionCard(
                          icon: Icons.person_outline_rounded,
                          title: 'Customer Details',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildDetailRow('Name', quotation['name'] ?? 'N/A'),
                              const SizedBox(height: 12),
                              _buildDetailRow('WhatsApp', quotation['whatsapp'] ?? 'N/A'),
                              const SizedBox(height: 12),
                              _buildDetailRow('Address', quotation['address'] ?? 'N/A'),
                              const SizedBox(height: 12),
                              _buildDetailRow('Date', _formatDate(quotation['date'])),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Dimensions Card / Sections
                        if (sizeSections.isNotEmpty) ...[
                          _buildSectionCard(
                            icon: Icons.square_foot_rounded,
                            title: 'Size Calculations',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Table(
                                  border: TableBorder(
                                    horizontalInside: BorderSide(color: Colors.blueGrey.shade100, width: 0.5),
                                    bottom: BorderSide(color: Colors.blueGrey.shade200, width: 1),
                                  ),
                                  columnWidths: const {
                                    0: FlexColumnWidth(3),
                                    1: FlexColumnWidth(2),
                                    2: FlexColumnWidth(2.5),
                                    3: FlexColumnWidth(2),
                                  },
                                  children: [
                                    TableRow(
                                      decoration: BoxDecoration(
                                        color: Colors.blueGrey.shade900,
                                        borderRadius: const BorderRadius.only(
                                          topLeft: Radius.circular(4),
                                          topRight: Radius.circular(4),
                                        ),
                                      ),
                                      children: const [
                                        Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                          child: Text('ITEM / DESC', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                                        ),
                                        Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                          child: Text('AREA', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.center),
                                        ),
                                        Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                          child: Text('RATE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.center),
                                        ),
                                        Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                          child: Text('SUBTOTAL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11), textAlign: TextAlign.right),
                                        ),
                                      ],
                                    ),
                                    ...List.generate(sizeSections.length, (index) {
                                      final sec = sizeSections[index] as Map;
                                      final isEven = index % 2 == 0;
                                      final title = sec['title']?.toString() ?? 'Section ${index + 1}';
                                      final secArea = double.tryParse(sec['totalArea']?.toString() ?? '0') ?? 0.0;
                                      final secRate = double.tryParse(sec['pricePerSqFt']?.toString() ?? '0') ?? 0.0;
                                      final secTotal = double.tryParse(sec['totalPrice']?.toString() ?? '0') ?? 0.0;

                                      return TableRow(
                                        decoration: BoxDecoration(
                                          color: isEven ? Colors.white : Colors.blueGrey.shade50.withValues(alpha: 0.3),
                                        ),
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            child: Text(
                                              title,
                                              style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey.shade800, fontSize: 12),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            child: Text(
                                              '${secArea.toStringAsFixed(2)} SqFt',
                                              style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey.shade800, fontSize: 12),
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            child: Text(
                                              _formatCurrency(secRate),
                                              style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey.shade800, fontSize: 12),
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            child: Text(
                                              _formatCurrency(secTotal),
                                              style: TextStyle(fontWeight: FontWeight.w800, color: Colors.deepOrange.shade700, fontSize: 12),
                                              textAlign: TextAlign.right,
                                            ),
                                          ),
                                        ],
                                      );
                                    }),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.blueGrey.shade50.withValues(alpha: 0.3),
                                    border: Border.all(color: Colors.blueGrey.shade100, width: 0.5),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'Total Combined Area:',
                                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blueGrey.shade800),
                                          ),
                                          Text(
                                            '${quotation['totalArea'] ?? 0} SqFt',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.deepOrange),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'Total Dimensions Cost:',
                                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blueGrey.shade800),
                                          ),
                                          Text(
                                            _formatCurrency(quotation['totalPrice']),
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.deepOrange),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ] else if (sizes.isNotEmpty) ...[
                          _buildSectionCard(
                            icon: Icons.square_foot_rounded,
                            title: 'Dimensions (Sizes)',
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'L x W',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'Area',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 24),
                                ...sizes.map((s) => Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              '${s['length']} x ${s['width']}',
                                              style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey.shade800),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              '${s['area']} SqFt',
                                              style: TextStyle(fontWeight: FontWeight.w700, color: Colors.deepOrange.shade600),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )),
                                const Divider(height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Total Area',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade900, fontSize: 16),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        '${quotation['totalArea'] ?? 0} SqFt',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange.shade700, fontSize: 16),
                                        overflow: TextOverflow.ellipsis,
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
                                        'Price per SqFt',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade900, fontSize: 16),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        '${_formatCurrency(quotation['pricePerSqFt'])} / SqFt',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade800, fontSize: 16),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Dimensions Subtotal',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade900, fontSize: 16),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        _formatCurrency(quotation['totalPrice']),
                                        style: TextStyle(fontWeight: FontWeight.w900, color: Colors.deepOrange.shade700, fontSize: 18),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],

                        // Extra Charges Card
                        if (extraCharges.isNotEmpty)
                          _buildSectionCard(
                            icon: Icons.add_circle_outline_rounded,
                            title: 'Extra Charges',
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        'Item',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        'Qty x Price',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        'Total',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey.shade600),
                                        textAlign: TextAlign.right,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 24),
                                ...extraCharges.map((ec) => Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            flex: 3,
                                            child: Text(
                                              ec['title'] ?? 'Item',
                                              style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey.shade800),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            flex: 3,
                                            child: Text(
                                              '${ec['qty']} x ${_formatCurrency(ec['price'])}',
                                              style: TextStyle(fontWeight: FontWeight.w500, color: Colors.blueGrey.shade500),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            flex: 2,
                                            child: Text(
                                              _formatCurrency(ec['total']),
                                              style: TextStyle(fontWeight: FontWeight.w700, color: Colors.blueGrey.shade900),
                                              textAlign: TextAlign.right,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )),
                              ],
                            ),
                          ),
                        if (extraCharges.isNotEmpty) const SizedBox(height: 20),

                        // Grand Total Card
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.deepOrange.shade400, Colors.deepOrange.shade600],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.deepOrange.withValues(alpha: 0.3),
                                blurRadius: 15,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'GRAND TOTAL',
                                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 1),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      _formatCurrency(quotation['grandTotal']),
                                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({required IconData icon, required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.blueGrey.shade100.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: Colors.blueGrey.shade50),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.amber.shade700, size: 20),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Colors.blueGrey.shade900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.blueGrey.shade400,
            ),
          ),
        ),
        const Text(':  ', style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.w600)),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.blueGrey.shade900,
            ),
          ),
        ),
      ],
    );
  }
}
