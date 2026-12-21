import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr/qr.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QrPosterDialog extends StatefulWidget {
  final String shopName;
  const QrPosterDialog({super.key, required this.shopName});

  static Future<void> show(BuildContext context, {required String shopName}) {
    return showDialog<void>(
      context: context,
      builder: (_) => QrPosterDialog(shopName: shopName),
    );
  }

  @override
  State<QrPosterDialog> createState() => _QrPosterDialogState();
}

class _QrPosterDialogState extends State<QrPosterDialog> {
  static const String _prefKey = 'qr_menu_public_url';
  final TextEditingController _urlCtrl = TextEditingController();
  bool _loading = true;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _loadSavedUrl();
  }

  Future<void> _loadSavedUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey) ?? '';
    if (mounted) {
      _urlCtrl.text = saved;
      setState(() => _loading = false);
    }
  }

  Future<void> _saveUrl() async {
    final clean = _urlCtrl.text.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, clean);
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QR Menu URL saved!'),
          backgroundColor: Color(0xFF05CD99),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _buildScanLockedUrl(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return clean;
    if (clean.contains('qr=')) return clean;
    final sep = clean.contains('?') ? '&' : '?';
    return '$clean${sep}qr=sapna';
  }

  Future<void> _printPoster({required bool twoPerPage}) async {
    final rawUrl = _urlCtrl.text.trim();
    final url = _buildScanLockedUrl(rawUrl);
    if (url.isEmpty || !url.startsWith('http')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pehle apna live HTTPS QR Menu URL daalein (e.g. https://...vercel.app)'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    await _saveUrl();
    setState(() => _printing = true);
    try {
      final doc = pw.Document();
      final shopTitle = widget.shopName.trim().isEmpty ? 'OUR RESTAURANT' : widget.shopName.trim().toUpperCase();

      pw.Widget buildCard({required double qrSize, required double titleSize}) {
        return pw.Container(
          padding: const pw.EdgeInsets.all(24),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#FCFBF7'),
            border: pw.Border.all(color: PdfColor.fromHex('#3D5A3E'), width: 2.5),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(14)),
          ),
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text(
                shopTitle,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: titleSize,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#2C432D'),
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#C59B27'),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                ),
                child: pw.Text(
                  'SCAN TO ORDER FROM YOUR TABLE',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
              pw.SizedBox(height: 18),
              pw.Container(
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(color: PdfColor.fromHex('#E7E5DC'), width: 1.5),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
                ),
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium),
                  data: url,
                  width: qrSize,
                  height: qrSize,
                ),
              ),
              pw.SizedBox(height: 16),
              pw.Text(
                '1. Scan QR   |   2. Pick Your Table   |   3. Order Fresh',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#3D5A3E'),
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'No App Download Needed  •  Pay at Counter',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 9.5,
                  color: PdfColor.fromHex('#64748B'),
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                url,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 8,
                  color: PdfColor.fromHex('#94A3B8'),
                ),
              ),
            ],
          ),
        );
      }

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (_) {
            if (!twoPerPage) {
              return pw.Center(child: buildCard(qrSize: 250, titleSize: 24));
            }
            return pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(child: buildCard(qrSize: 145, titleSize: 18)),
                pw.SizedBox(height: 16),
                pw.Expanded(child: buildCard(qrSize: 145, titleSize: 18)),
              ],
            );
          },
        ),
      );

      await Printing.layoutPdf(
        name: twoPerPage ? 'Universal_Table_Tent_QR.pdf' : 'Universal_A4_Poster_QR.pdf',
        onLayout: (_) async => doc.save(),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = _urlCtrl.text.trim();
    final bool hasValidUrl = url.startsWith('http://') || url.startsWith('https://');

    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.qr_code_2_rounded, color: Color(0xFF3D5A3E)),
          SizedBox(width: 8),
          Text('Universal Table QR Poster', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: _loading
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _urlCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Deployed QR Menu URL (Vercel / Netlify)',
                        hintText: 'https://sapna-qr-menu.vercel.app',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.save_rounded, color: Color(0xFF3D5A3E)),
                          tooltip: 'Save URL',
                          onPressed: _saveUrl,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (hasValidUrl)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFCFBF7),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF3D5A3E), width: 1.5),
                        ),
                        child: Column(
                          children: [
                            Text(
                              widget.shopName.isEmpty ? 'QR ORDER MENU' : widget.shopName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                                color: Color(0xFF2C432D),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              color: Colors.white,
                              child: CustomPaint(
                                size: const Size(170, 170),
                                painter: _QrCodePainter(_buildScanLockedUrl(url)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Ek hi Universal QR — sabhi tables par chalega',
                              style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Text(
                          'qr_menu folder ko Vercel ya Netlify par deploy karke uska https:// link upar paste karein. QR code preview aur printable PDF turant ready ho jayega.',
                          style: TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        OutlinedButton.icon(
          onPressed: (_printing || !hasValidUrl) ? null : () => _printPoster(twoPerPage: true),
          icon: const Icon(Icons.view_agenda_outlined, size: 17),
          label: const Text('Table Tents (2/Page)'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF3D5A3E),
            foregroundColor: Colors.white,
          ),
          onPressed: (_printing || !hasValidUrl) ? null : () => _printPoster(twoPerPage: false),
          icon: const Icon(Icons.print_rounded, size: 17),
          label: Text(_printing ? 'Preparing...' : 'Print A4 Poster'),
        ),
      ],
    );
  }
}

class _QrCodePainter extends CustomPainter {
  final String data;
  _QrCodePainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);
    final int count = qrImage.moduleCount;
    final double cell = size.width / count;
    final paint = Paint()..color = const Color(0xFF1E293B);

    for (int row = 0; row < count; row++) {
      for (int col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(col * cell, row * cell, cell + 0.3, cell + 0.3),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) => oldDelegate.data != data;
}
