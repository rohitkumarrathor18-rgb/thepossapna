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

  // Cafe Interior Palette: Sage Teal, Ivory, Moulding Gold & Warm Walnut
  static const Color _uiTealDark = Color(0xFF23433D);
  static const Color _uiTeal = Color(0xFF366158);
  static const Color _uiTealSoft = Color(0xFFE9F3F1);
  static const Color _uiIvory = Color(0xFFF6F3EC);
  static const Color _uiGold = Color(0xFFC8992D);
  static const Color _uiGoldBright = Color(0xFFE5C162);
  static const Color _uiGoldSoft = Color(0xFFFDF6E4);
  static const Color _uiWalnut = Color(0xFF6B4733);
  static const Color _uiMuted = Color(0xFF62736E);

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
          backgroundColor: _uiTeal,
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
      final shopTitle = widget.shopName.trim().isEmpty
          ? 'OUR RESTAURANT'
          : widget.shopName.trim().toUpperCase();

      final pdfTealDark = PdfColor.fromHex('#23433D');
      final pdfTeal = PdfColor.fromHex('#366158');
      final pdfTealSoft = PdfColor.fromHex('#E9F3F1');
      final pdfIvory = PdfColor.fromHex('#F6F3EC');
      final pdfGold = PdfColor.fromHex('#C8992D');
      final pdfGoldBright = PdfColor.fromHex('#E5C162');
      final pdfGoldSoft = PdfColor.fromHex('#FDF6E4');
      final pdfWalnut = PdfColor.fromHex('#6B4733');
      final pdfMuted = PdfColor.fromHex('#62736E');

      pw.Widget buildCard({
        required double qrSize,
        required double titleSize,
        required bool compact,
      }) {
        return pw.Container(
          width: double.infinity,
          padding: pw.EdgeInsets.all(compact ? 7 : 11),
          decoration: pw.BoxDecoration(
            color: pdfIvory,
            border: pw.Border.all(color: pdfTealDark, width: compact ? 2.6 : 3.2),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(16)),
          ),
          child: pw.Container(
            padding: pw.EdgeInsets.all(compact ? 11 : 18),
            decoration: pw.BoxDecoration(
              color: pdfIvory,
              border: pw.Border.all(color: pdfGold, width: compact ? 1.2 : 1.5),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(11)),
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                // Top Sage-Teal Architectural Banner with Metallic Gold Trim
                pw.Column(
                  children: [
                    pw.Container(
                      width: double.infinity,
                      padding: pw.EdgeInsets.symmetric(
                        horizontal: compact ? 12 : 18,
                        vertical: compact ? 9 : 14,
                      ),
                      decoration: pw.BoxDecoration(
                        color: pdfTealDark,
                        borderRadius: const pw.BorderRadius.only(
                          topLeft: pw.Radius.circular(9),
                          topRight: pw.Radius.circular(9),
                        ),
                      ),
                      child: pw.Column(
                        children: [
                          pw.Container(
                            padding: pw.EdgeInsets.symmetric(
                              horizontal: compact ? 8 : 12,
                              vertical: compact ? 2 : 3,
                            ),
                            decoration: pw.BoxDecoration(
                              color: pdfTeal,
                              border: pw.Border.all(color: pdfGoldBright, width: 0.8),
                              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                            ),
                            child: pw.Text(
                              'PURE VEG  |  SELF ORDER',
                              style: pw.TextStyle(
                                fontSize: compact ? 7.5 : 9,
                                fontWeight: pw.FontWeight.bold,
                                letterSpacing: 1.0,
                                color: pdfGoldSoft,
                              ),
                            ),
                          ),
                          pw.SizedBox(height: compact ? 5 : 8),
                          pw.Text(
                            shopTitle,
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(
                              fontSize: titleSize,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.8,
                              color: PdfColors.white,
                            ),
                          ),
                          pw.SizedBox(height: compact ? 3 : 5),
                          pw.Text(
                            'SCAN TO ORDER FROM YOUR TABLE',
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(
                              fontSize: compact ? 8.5 : 10.5,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 1.1,
                              color: pdfGoldBright,
                            ),
                          ),
                        ],
                      ),
                    ),
                    pw.Container(
                      width: double.infinity,
                      height: compact ? 2.5 : 3.5,
                      color: pdfGold,
                    ),
                  ],
                ),

                pw.SizedBox(height: compact ? 9 : 18),

                // Center Framed QR Code Box
                pw.Container(
                  padding: pw.EdgeInsets.all(compact ? 10 : 16),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    border: pw.Border.all(color: pdfGold, width: 1.8),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(14)),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(
                      errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                    ),
                    data: url,
                    color: pdfTealDark,
                    width: qrSize,
                    height: qrSize,
                  ),
                ),

                pw.SizedBox(height: compact ? 9 : 18),

                // Bottom Steps & Walnut Footer
                pw.Column(
                  children: [
                    pw.Container(
                      padding: pw.EdgeInsets.symmetric(
                        horizontal: compact ? 12 : 18,
                        vertical: compact ? 5 : 8,
                      ),
                      decoration: pw.BoxDecoration(
                        color: pdfTealSoft,
                        border: pw.Border.all(color: pdfTeal, width: 0.8),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                      ),
                      child: pw.Text(
                        '1. Scan QR   |   2. Pick Your Table   |   3. Order Fresh',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: compact ? 9.5 : 11.5,
                          fontWeight: pw.FontWeight.bold,
                          color: pdfTealDark,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: compact ? 5 : 8),
                    pw.Text(
                      'No App Download Needed  •  Pay at Counter',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: compact ? 8.5 : 10,
                        fontWeight: pw.FontWeight.bold,
                        color: pdfWalnut,
                      ),
                    ),
                    pw.SizedBox(height: compact ? 3 : 6),
                    pw.Text(
                      url,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: compact ? 7.2 : 8.5,
                        color: pdfMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (_) {
            if (!twoPerPage) {
              return pw.Center(
                child: buildCard(qrSize: 235, titleSize: 24, compact: false),
              );
            }
            return pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: buildCard(qrSize: 132, titleSize: 16.5, compact: true),
                ),
                pw.SizedBox(height: 14),
                pw.Expanded(
                  child: buildCard(qrSize: 132, titleSize: 16.5, compact: true),
                ),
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
    final String shopDisplay = widget.shopName.trim().isEmpty
        ? 'QR ORDER MENU'
        : widget.shopName.trim().toUpperCase();

    return AlertDialog(
      backgroundColor: _uiIvory,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: _uiGold, width: 1.5),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: _uiTealDark,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _uiGoldBright, width: 1.2),
            ),
            child: const Icon(Icons.qr_code_2_rounded, color: _uiGoldSoft, size: 20),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Universal Table QR Poster',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: _uiTealDark,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: _loading
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator(color: _uiTealDark)),
              )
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
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _uiTeal, width: 1.8),
                        ),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.save_rounded, color: _uiTealDark),
                          tooltip: 'Save URL',
                          onPressed: _saveUrl,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (hasValidUrl)
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: _uiIvory,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _uiTealDark, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: _uiTealDark.withValues(alpha: 0.12),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _uiIvory,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: _uiGold, width: 1.3),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [_uiTealDark, _uiTeal],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: _uiGoldBright, width: 0.9),
                                      ),
                                      child: const Text(
                                        'PURE VEG  •  SELF ORDER',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.9,
                                          color: _uiGoldSoft,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      shopDisplay,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                        letterSpacing: 0.6,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'SCAN TO ORDER FROM YOUR TABLE',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.9,
                                        color: _uiGoldBright,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(height: 3, color: _uiGold),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: _uiGold, width: 1.6),
                                      ),
                                      child: CustomPaint(
                                        size: const Size(168, 168),
                                        painter: _QrCodePainter(_buildScanLockedUrl(url)),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: _uiTealSoft,
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: _uiTeal.withValues(alpha: 0.35)),
                                      ),
                                      child: const Text(
                                        '1. Scan QR  •  2. Pick Table  •  3. Order Fresh',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: _uiTealDark,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Ek hi Universal QR • Pay at Counter',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: _uiWalnut,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _uiGoldSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _uiGold.withValues(alpha: 0.45)),
                        ),
                        child: const Text(
                          'qr_menu folder ko Vercel ya Netlify par deploy karke uska https:// link upar paste karein. Cafe theme QR preview aur printable PDF turant ready ho jayega.',
                          style: TextStyle(fontSize: 12.5, color: _uiWalnut, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: _uiMuted),
          onPressed: () => Navigator.pop(context),
          child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _uiTealDark,
            side: const BorderSide(color: _uiGold, width: 1.4),
            backgroundColor: Colors.white,
          ),
          onPressed: (_printing || !hasValidUrl) ? null : () => _printPoster(twoPerPage: true),
          icon: const Icon(Icons.view_agenda_outlined, size: 17),
          label: const Text('Table Tents (2/Page)', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _uiTealDark,
            foregroundColor: _uiGoldSoft,
            side: const BorderSide(color: _uiGoldBright, width: 1),
          ),
          onPressed: (_printing || !hasValidUrl) ? null : () => _printPoster(twoPerPage: false),
          icon: const Icon(Icons.print_rounded, size: 17),
          label: Text(
            _printing ? 'Preparing...' : 'Print A4 Poster',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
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
    final paint = Paint()..color = const Color(0xFF23433D);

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
