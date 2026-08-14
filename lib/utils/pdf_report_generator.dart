import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

class PdfReportGenerator {
  static Future<void> generateAndShareReport({
    required List<double> monthlyRevenue,
    required List<MapEntry<String, double>> topCustomers,
    required List<double> dailyQuotations,
    required int selectedMonth,
    required int selectedYear,
  }) async {
    final pdf = pw.Document();

    pw.MemoryImage? logoImage;
    final prefs = await SharedPreferences.getInstance();
    try {
      final String logoBase64 = prefs.getString('user_company_logo') ?? '';
      if (logoBase64.isNotEmpty) {
        logoImage = pw.MemoryImage(base64Decode(logoBase64));
      } else {
        final ByteData data = await rootBundle.load('assets/images/logo.png');
        logoImage = pw.MemoryImage(data.buffer.asUint8List());
      }
    } catch (_) {}

    final userName = prefs.getString('user_username') ?? 'User';
    final userEmail = prefs.getString('user_email') ?? '';

    final monthName = DateFormat('MMMM yyyy').format(DateTime(selectedYear, selectedMonth));
    final generationDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final reportId = DateTime.now().millisecondsSinceEpoch.toString();

    final primaryOrange = PdfColor.fromHex('#EF5323');
    final darkBlue = PdfColor.fromHex('#10223D');
    final lightGreyBorder = PdfColor.fromHex('#E0E0E0');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (context) {
          return pw.Column(
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Row(
                    children: [
                      if (logoImage != null)
                        pw.Container(
                          height: 40,
                          width: 40,
                          child: pw.Image(logoImage),
                        ),
                      if (logoImage != null) pw.SizedBox(width: 10),
                      pw.Text(
                        'CODENTRATE TECHNOLOGIES',
                        style: pw.TextStyle(
                          color: primaryOrange,
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'ANALYTICS REPORT',
                        style: pw.TextStyle(
                          color: darkBlue,
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'DATE: $generationDate',
                        style: pw.TextStyle(
                          color: darkBlue,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        'REPORT ID: $reportId',
                        style: pw.TextStyle(
                          color: darkBlue,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(color: lightGreyBorder, thickness: 1),
              pw.SizedBox(height: 20),
            ],
          );
        },
        footer: (context) {
          return pw.Column(
            children: [
              pw.Divider(color: lightGreyBorder, thickness: 1),
              pw.SizedBox(height: 10),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Prepared By:', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey)),
                      pw.SizedBox(height: 20),
                      pw.Container(width: 150, height: 1, color: darkBlue),
                      pw.SizedBox(height: 4),
                      pw.Text('CODENTRATE TECHNOLOGIES', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Authorized Signatory:', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey)),
                      pw.SizedBox(height: 20),
                      pw.Container(width: 150, height: 1, color: darkBlue),
                      pw.SizedBox(height: 4),
                      pw.Text('Authorized Signatory', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 20),
              pw.Center(
                child: pw.Text(
                  'Thank you for your business! For inquiries, contact us on WhatsApp.',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey),
                ),
              ),
            ],
          );
        },
        build: (context) {
          return [
            // PREPARED FOR Section
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: lightGreyBorder),
                color: PdfColors.white,
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(width: 4, height: 50, color: primaryOrange),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('REPORT PREPARED FOR:', style: pw.TextStyle(fontSize: 9, color: darkBlue, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 4),
                        pw.Text(userName, style: pw.TextStyle(fontSize: 14, color: darkBlue, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 2),
                        pw.Text(userEmail, style: const pw.TextStyle(fontSize: 10)),
                        pw.SizedBox(height: 2),
                        pw.Text('Report Period: $monthName', style: const pw.TextStyle(fontSize: 10)),
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#FFF3E0'),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      'GENERATED',
                      style: pw.TextStyle(color: primaryOrange, fontSize: 10, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 30),

            // CHARTS SECTION
            _buildSectionTitle('MONTHLY REVENUE ANALYTICS', primaryOrange, darkBlue),
            _buildMonthlyRevenueChart(monthlyRevenue, selectedYear, selectedMonth, primaryOrange, lightGreyBorder),
            pw.SizedBox(height: 30),

            _buildSectionTitle('TOP 5 CUSTOMERS', primaryOrange, darkBlue),
            _buildTopCustomersChart(topCustomers, primaryOrange, darkBlue, lightGreyBorder),
            pw.SizedBox(height: 30),

            pw.Partition(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _buildSectionTitle('DAILY QUOTATIONS COUNT', primaryOrange, darkBlue),
                  _buildDailyQuotationsChart(dailyQuotations, selectedYear, selectedMonth, darkBlue, lightGreyBorder),
                ],
              ),
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();
    Directory? dir;
    if (Platform.isAndroid) {
      dir = Directory('/storage/emulated/0/Download');
    } else {
      dir = await getDownloadsDirectory();
    }
    dir ??= await getApplicationDocumentsDirectory();
    
    final file = File('${dir.path}/Analytics_Report_$reportId.pdf');
    await file.writeAsBytes(bytes);
  }

  static pw.Widget _buildSectionTitle(String title, PdfColor primaryOrange, PdfColor darkBlue) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Row(
        children: [
          pw.Container(width: 4, height: 16, color: primaryOrange),
          pw.SizedBox(width: 8),
          pw.Text(
            title,
            style: pw.TextStyle(color: darkBlue, fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildMonthlyRevenueChart(List<double> monthlyRevenue, int year, int month, PdfColor color, PdfColor gridColor) {
    if (monthlyRevenue.isEmpty || monthlyRevenue.every((val) => val == 0)) {
      return pw.Container(
        height: 150,
        alignment: pw.Alignment.center,
        child: pw.Text('No data available', style: const pw.TextStyle(color: PdfColors.grey)),
      );
    }

    final maxVal = monthlyRevenue.reduce(math.max);
    
    return pw.Container(
      height: 200,
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex('#F8FAFC'),
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: gridColor.withAlpha(0.5)),
      ),
      child: pw.Chart(
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis.fromStrings(
            List.generate(monthlyRevenue.length, (i) => '${i+1}'),
            marginStart: 20,
            marginEnd: 20,
            ticks: true,
          ),
          yAxis: pw.FixedAxis(
            [0, maxVal * 0.25, maxVal * 0.5, maxVal * 0.75, maxVal],
            format: (v) => NumberFormat.compact().format(v),
            divisions: true,
            divisionsDashed: true,
            divisionsColor: gridColor.withAlpha(0.5),
          ),
        ),
        datasets: [
          pw.LineDataSet(
            data: List.generate(
              monthlyRevenue.length,
              (i) => pw.PointChartValue(i.toDouble(), monthlyRevenue[i]),
            ),
            color: color,
            drawPoints: true,
            lineWidth: 2.5,
            pointSize: 3,
            isCurved: true,
            smoothness: 0.35,
            drawSurface: true,
            surfaceOpacity: 0.15,
            surfaceColor: color,
            buildValue: (context, val) {
              if (val.y == 0) return pw.Container();
              return pw.Text(
                NumberFormat.compact().format(val.y),
                style: pw.TextStyle(fontSize: 8, color: PdfColors.blueGrey800, fontWeight: pw.FontWeight.bold),
              );
            },
            valuePosition: pw.ValuePosition.top,
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildTopCustomersChart(List<MapEntry<String, double>> topCustomers, PdfColor color, PdfColor textColor, PdfColor gridColor) {
    if (topCustomers.isEmpty) {
      return pw.Container(
        height: 100,
        alignment: pw.Alignment.center,
        child: pw.Text('No data available', style: const pw.TextStyle(color: PdfColors.grey)),
      );
    }

    // Since horizontal bar charts can be tricky in PDF, we will render a beautiful data table instead for Top Customers!
    // It's much more readable in a PDF report.
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: gridColor),
      ),
      child: pw.Table(
        border: pw.TableBorder.all(color: gridColor, width: 0.5),
        children: [
          pw.TableRow(
            decoration: pw.BoxDecoration(color: color.withAlpha(0.1)),
            children: [
              pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('CUSTOMER NAME', style: pw.TextStyle(color: textColor, fontWeight: pw.FontWeight.bold, fontSize: 10))),
              pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('TOTAL REVENUE', style: pw.TextStyle(color: textColor, fontWeight: pw.FontWeight.bold, fontSize: 10), textAlign: pw.TextAlign.right)),
            ],
          ),
          ...topCustomers.map((entry) {
            return pw.TableRow(
              children: [
                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(entry.key, style: pw.TextStyle(color: textColor, fontSize: 10))),
                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(NumberFormat.currency(symbol: 'Rs. ', decimalDigits: 0).format(entry.value), style: pw.TextStyle(color: textColor, fontSize: 10), textAlign: pw.TextAlign.right)),
              ],
            );
          }),
        ],
      ),
    );
  }

  static pw.Widget _buildDailyQuotationsChart(List<double> dailyQuotations, int year, int month, PdfColor color, PdfColor gridColor) {
    if (dailyQuotations.isEmpty || dailyQuotations.every((val) => val == 0)) {
      return pw.Container(
        height: 150,
        alignment: pw.Alignment.center,
        child: pw.Text('No data available', style: const pw.TextStyle(color: PdfColors.grey)),
      );
    }

    final maxVal = dailyQuotations.reduce(math.max);

    return pw.Container(
      height: 200,
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex('#F8FAFC'),
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: gridColor.withAlpha(0.5)),
      ),
      child: pw.Chart(
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis.fromStrings(
            List.generate(dailyQuotations.length, (i) => '${i+1}'),
            marginStart: 10,
            marginEnd: 10,
            ticks: true,
          ),
          yAxis: pw.FixedAxis(
            [0, maxVal * 0.25, maxVal * 0.5, maxVal * 0.75, maxVal],
            format: (v) => v.toInt().toString(),
            divisions: true,
            divisionsDashed: true,
            divisionsColor: gridColor.withAlpha(0.5),
          ),
        ),
        datasets: [
          pw.BarDataSet(
            data: List.generate(
              dailyQuotations.length,
              (i) => pw.PointChartValue(i.toDouble(), dailyQuotations[i]),
            ),
            color: color.withAlpha(0.85),
            width: 10,
            borderColor: color,
            borderWidth: 1.0,
            buildValue: (context, val) {
              if (val.y == 0) return pw.Container();
              return pw.Text(
                val.y.toInt().toString(),
                style: pw.TextStyle(fontSize: 8, color: PdfColors.blueGrey800, fontWeight: pw.FontWeight.bold),
              );
            },
            valuePosition: pw.ValuePosition.top,
          ),
        ],
      ),
    );
  }
}
