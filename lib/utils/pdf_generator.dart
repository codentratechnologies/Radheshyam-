import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfGenerator {
  static Future<Uint8List> generate(Map<String, dynamic> quotation) async {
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
    
    final name = quotation['name']?.toString() ?? '';
    final address = quotation['address']?.toString() ?? '';
    final whatsapp = quotation['whatsapp']?.toString() ?? '';
    final pricePerSqFt = double.tryParse(quotation['pricePerSqFt']?.toString() ?? '0') ?? 0.0;
    final totalArea = double.tryParse(quotation['totalArea']?.toString() ?? '0') ?? 0.0;
    final totalPrice = double.tryParse(quotation['totalPrice']?.toString() ?? '0') ?? 0.0;
    final grandTotal = double.tryParse(quotation['grandTotal']?.toString() ?? '0') ?? 0.0;
    
    final List<dynamic> sizes = quotation['sizes'] ?? [];
    final List<dynamic> sizeSections = quotation['sizeSections'] ?? [];
    final List<dynamic> extraCharges = quotation['extraCharges'] ?? [];
    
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
                            quotation['displayId'] ?? (quotation['id'] != null 
                              ? '#${quotation['id'].toString().length > 6 ? quotation['id'].toString().substring(quotation['id'].toString().length - 6) : quotation['id'].toString()}'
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
            if (sizeSections.isNotEmpty) ...[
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
                  ...List.generate(sizeSections.length, (index) {
                    final sec = sizeSections[index] as Map;
                    final isEven = index % 2 == 0;
                    final title = sec['title']?.toString() ?? 'Section ${index + 1}';
                    final secArea = double.tryParse(sec['totalArea']?.toString() ?? '0') ?? 0.0;
                    final secRate = double.tryParse(sec['pricePerSqFt']?.toString() ?? '0') ?? 0.0;
                    final secTotal = double.tryParse(sec['totalPrice']?.toString() ?? '0') ?? 0.0;
                    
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
                      'Total Area: ${totalArea.toStringAsFixed(2)} Sq.Ft   |   Subtotal: Rs. ${totalPrice.round()}',
                      style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: accentColor),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),
            ] else if (sizes.isNotEmpty) ...[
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
                  0: const pw.FlexColumnWidth(1),
                  1: const pw.FlexColumnWidth(1),
                  2: const pw.FlexColumnWidth(1),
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
                        child: pw.Text('AREA (SQ. FT)', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('RATE PER SQ. FT', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('AMOUNT', style: headerStyle, textAlign: pw.TextAlign.center),
                      ),
                    ],
                  ),
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                    ),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('${totalArea.toStringAsFixed(2)} Sq.Ft', style: tableRowStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text(pricePerSqFt.toStringAsFixed(2), style: tableRowStyle, textAlign: pw.TextAlign.center),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: pw.Text('${totalPrice.round()}', style: tableRowStyle, textAlign: pw.TextAlign.center),
                      ),
                    ],
                  ),
                ],
              ),
              
              pw.SizedBox(height: 8),
              pw.SizedBox(height: 20),
            ],

            // Extra Charges Table
            if (extraCharges.isNotEmpty) ...[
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
                  ...List.generate(extraCharges.length, (index) {
                    final ec = extraCharges[index] as Map;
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
                          child: pw.Text(double.tryParse(ec['qty']?.toString() ?? '0')?.toStringAsFixed(2) ?? '0.00', style: tableRowStyle, textAlign: pw.TextAlign.center),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text(double.tryParse(ec['price']?.toString() ?? '0')?.toStringAsFixed(2) ?? '0.00', style: tableRowStyle, textAlign: pw.TextAlign.center),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: pw.Text('${double.tryParse(ec['total']?.toString() ?? '0')?.round() ?? 0}', style: tableRowStyle, textAlign: pw.TextAlign.center),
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
                        'Rs. ${grandTotal.round()}',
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
}
