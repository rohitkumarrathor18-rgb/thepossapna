import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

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
  static const List<int> _presets = [1, 2, 4, 6, 8, 9, 10, 12];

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
  bool _busy = false;
  int _cardsPerPage = 6;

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

  Future<void> _saveUrl({bool silent = false}) async {
    final clean = _urlCtrl.text.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, clean);
    if (mounted) {
      setState(() {});
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('QR Menu URL saved!'),
            backgroundColor: _uiTeal,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  String _buildScanLockedUrl(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return clean;
    if (clean.contains('qr=')) return clean;
    final sep = clean.contains('?') ? '&' : '?';
    return '$clean${sep}qr=sapna';
  }

  String _safeFilePrefix() {
    final raw = widget.shopName.trim().isEmpty ? 'Cafe' : widget.shopName.trim();
    final cleaned = raw
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'Cafe' : cleaned;
  }

  String? _resolveDownloadsDir() {
    if (Platform.isWindows) {
      final home = Platform.environment['USERPROFILE'];
      if (home != null && home.isNotEmpty) return '$home\\Downloads';
    } else if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? '';
      if (home.contains('/Library/Containers/')) {
        final realHome = home.split('/Library/Containers/').first;
        if (realHome.isNotEmpty) return '$realHome/Downloads';
      }
      if (home.isNotEmpty) return '$home/Downloads';
    } else if (Platform.isLinux) {
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) return '$home/Downloads';
    } else if (Platform.isAndroid) {
      return '/storage/emulated/0/Download';
    }
    return null;
  }

  Future<File> _writeToDownloads(String fileName, Uint8List bytes) async {
    final downloadsPath = _resolveDownloadsDir();
    if (downloadsPath == null) {
      throw Exception('Downloads folder detect nahi hua');
    }
    final sep = Platform.isWindows ? '\\' : '/';
    final dir = Directory(downloadsPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('$downloadsPath$sep$fileName');
    await file.writeAsBytes(bytes, flush: true);
    if (Platform.isMacOS) {
      try {
        await Process.run('open', ['-R', file.path]);
      } catch (_) {}
    }
    return file;
  }

  String? _validatedUrl() {
    final url = _buildScanLockedUrl(_urlCtrl.text);
    if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pehle live HTTPS QR Menu URL daalein (e.g. https://...vercel.app)'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return null;
    }
    return url;
  }

  /// Picks (cols, rows) on portrait A4 that yields the largest crisp QR code
  ({int cols, int rows, bool horizontal}) _computeBestGrid(int count) {
    if (count <= 1) return (cols: 1, rows: 1, horizontal: false);
    if (count == 2) return (cols: 1, rows: 2, horizontal: true);
    if (count == 3) return (cols: 1, rows: 3, horizontal: true);

    const double availW = 555.0; // A4 width ~595 - 40 margin
    const double availH = 802.0; // A4 height ~842 - 40 margin
    const double gap = 8.0;

    int bestCols = 2;
    int bestRows = (count / 2).ceil();
    bool bestHoriz = false;
    double bestScore = -1;

    for (final int cols in [2, 3, 4]) {
      final int rows = (count / cols).ceil();
      final double cellW = (availW - gap * (cols - 1)) / cols;
      final double cellH = (availH - gap * (rows - 1)) / rows;
      if (cellW < 110 || cellH < 105) continue;

      final double vQr = (cellW - 28).clamp(32.0, 260.0);
      final double vQrByH = (cellH - (cellH > 260 ? 115 : cellH > 180 ? 78 : 56)).clamp(32.0, 260.0);
      final double vertScore = vQr < vQrByH ? vQr : vQrByH;

      final double hQrByH = (cellH - 22).clamp(32.0, 240.0);
      final double hQrByW = (cellW * 0.44).clamp(32.0, 240.0);
      final double horizScore = hQrByH < hQrByW ? hQrByH : hQrByW;

      final bool useH = (cellW / cellH) >= 1.25 && horizScore >= vertScore;
      final double score = useH ? horizScore : vertScore;

      if (score > bestScore) {
        bestScore = score;
        bestCols = cols;
        bestRows = rows;
        bestHoriz = useH;
      }
    }

    return (cols: bestCols, rows: bestRows, horizontal: bestHoriz);
  }

  Future<Uint8List> _buildPosterPdf({
    required String url,
    required int perPage,
  }) async {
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
    final pdfCutLine = PdfColor.fromHex('#CBD5E1');

    final double margin = perPage == 1 ? 24.0 : 18.0;
    final double gap = perPage == 1 ? 0.0 : (perPage >= 12 ? 6.0 : 8.0);
    final double availW = PdfPageFormat.a4.width - margin * 2;
    final double availH = PdfPageFormat.a4.height - margin * 2;

    final grid = _computeBestGrid(perPage);
    final double cellW = (availW - gap * (grid.cols - 1)) / grid.cols;
    final double cellH = (availH - gap * (grid.rows - 1)) / grid.rows;

    pw.Widget buildCard() {
      final bool isFull = perPage == 1;
      final bool isTiny = cellW < 155 || cellH < 145;

      if (grid.horizontal) {
        final double outerPad = isTiny ? 3 : 5;
        final double innerPad = isTiny ? 6 : (cellH > 220 ? 14 : 9);
        final double qrBoxSide = (cellH - outerPad * 2 - innerPad * 2 - 4)
            .clamp(56.0, cellW * 0.44);
        final double qrPad = qrBoxSide > 130 ? 10 : 6;
        final double qrSize = (qrBoxSide - qrPad * 2).clamp(44.0, 220.0);
        final double titleFont = cellH > 250 ? 22 : (cellH > 180 ? 15 : 12.5);
        final double subFont = cellH > 250 ? 10.5 : (cellH > 180 ? 8.5 : 7.0);

        return pw.Container(
          width: cellW,
          height: cellH,
          padding: pw.EdgeInsets.all(outerPad),
          decoration: pw.BoxDecoration(
            color: pdfIvory,
            border: pw.Border.all(color: pdfCutLine, width: 0.5),
          ),
          child: pw.Container(
            padding: const pw.EdgeInsets.all(3),
            decoration: pw.BoxDecoration(
              color: pdfIvory,
              border: pw.Border.all(color: pdfTealDark, width: 2.0),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Container(
              padding: pw.EdgeInsets.all(innerPad),
              decoration: pw.BoxDecoration(
                color: pdfIvory,
                border: pw.Border.all(color: pdfGold, width: 1.0),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7)),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Container(
                    width: qrBoxSide,
                    height: qrBoxSide,
                    padding: pw.EdgeInsets.all(qrPad),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      border: pw.Border.all(color: pdfGold, width: 1.2),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(9)),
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
                  pw.SizedBox(width: cellH > 200 ? 14 : 9),
                  pw.Expanded(
                    child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.center,
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: pw.BoxDecoration(
                            color: pdfTealDark,
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                          ),
                          child: pw.Text(
                            'PURE VEG  |  SELF ORDER',
                            style: pw.TextStyle(
                              fontSize: cellH > 220 ? 8 : 6.2,
                              fontWeight: pw.FontWeight.bold,
                              color: pdfGoldBright,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: cellH > 220 ? 8 : 4),
                        pw.Text(
                          shopTitle,
                          maxLines: 2,
                          style: pw.TextStyle(
                            fontSize: titleFont,
                            fontWeight: pw.FontWeight.bold,
                            color: pdfTealDark,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Container(width: 44, height: 1.8, color: pdfGold),
                        pw.SizedBox(height: cellH > 220 ? 7 : 4),
                        pw.Text(
                          'SCAN TO ORDER',
                          style: pw.TextStyle(
                            fontSize: subFont + 0.5,
                            fontWeight: pw.FontWeight.bold,
                            color: pdfTeal,
                          ),
                        ),
                        pw.SizedBox(height: cellH > 220 ? 6 : 3),
                        pw.Text(
                          '1. Scan  |  2. Pick Table  |  3. Order Fresh',
                          style: pw.TextStyle(
                            fontSize: subFont,
                            fontWeight: pw.FontWeight.bold,
                            color: pdfWalnut,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'No App Needed  |  Pay at Counter',
                          style: pw.TextStyle(
                            fontSize: subFont - 0.5,
                            color: pdfMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      // Vertical card layout (1, 4, 6, 9, 12, 16, etc.)
      final double outerPad = isFull ? 10 : (isTiny ? 3 : 5);
      final double borderW = isFull ? 3.2 : (isTiny ? 1.5 : 2.2);
      final double innerPad = isFull ? 18 : (isTiny ? 5 : 8);
      final double bannerPadV = isFull ? 14 : (isTiny ? 4 : 7);
      final double titleSize = isFull ? 24 : (isTiny ? 8.5 : (cellW > 230 ? 13 : 10.5));
      final double subSize = isFull ? 10.5 : (isTiny ? 5.5 : 7.0);
      final double qrPad = isFull ? 14 : (isTiny ? 4 : 7);
      final double reservedV = isFull
          ? 240
          : (isTiny ? 62 : (cellH > 320 ? 130 : (cellH > 220 ? 96 : 78)));
      final double maxQrByW = cellW - outerPad * 2 - innerPad * 2 - qrPad * 2 - 22;
      final double maxQrByH = cellH - outerPad * 2 - innerPad * 2 - qrPad * 2 - reservedV;
      final double qrSize = (maxQrByW < maxQrByH ? maxQrByW : maxQrByH)
          .clamp(48.0, isFull ? 250.0 : 210.0);

      return pw.Container(
        width: cellW,
        height: cellH,
        padding: isFull ? pw.EdgeInsets.zero : const pw.EdgeInsets.all(2),
        decoration: isFull
            ? null
            : pw.BoxDecoration(
                border: pw.Border.all(color: pdfCutLine, width: 0.5),
              ),
        child: pw.Container(
          padding: pw.EdgeInsets.all(isFull ? 10 : 4),
          decoration: pw.BoxDecoration(
            color: pdfIvory,
            border: pw.Border.all(color: pdfTealDark, width: borderW),
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(isFull ? 16 : 9)),
          ),
          child: pw.Container(
            padding: pw.EdgeInsets.all(isFull ? 14 : innerPad),
            decoration: pw.BoxDecoration(
              color: pdfIvory,
              border: pw.Border.all(color: pdfGold, width: isFull ? 1.5 : 0.9),
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(isFull ? 11 : 6)),
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  children: [
                    pw.Container(
                      width: double.infinity,
                      padding: pw.EdgeInsets.symmetric(
                        horizontal: isTiny ? 4 : 8,
                        vertical: bannerPadV,
                      ),
                      decoration: pw.BoxDecoration(
                        color: pdfTealDark,
                        borderRadius: pw.BorderRadius.only(
                          topLeft: pw.Radius.circular(isFull ? 9 : 4),
                          topRight: pw.Radius.circular(isFull ? 9 : 4),
                        ),
                      ),
                      child: pw.Column(
                        children: [
                          if (!isTiny) ...[
                            pw.Container(
                              padding: pw.EdgeInsets.symmetric(
                                horizontal: isFull ? 12 : 6,
                                vertical: isFull ? 3 : 1.5,
                              ),
                              decoration: pw.BoxDecoration(
                                color: pdfTeal,
                                border: pw.Border.all(color: pdfGoldBright, width: 0.6),
                                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                              ),
                              child: pw.Text(
                                'PURE VEG  |  SELF ORDER',
                                style: pw.TextStyle(
                                  fontSize: isFull ? 9 : 5.8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: pdfGoldSoft,
                                ),
                              ),
                            ),
                            pw.SizedBox(height: isFull ? 8 : 3),
                          ],
                          pw.Text(
                            shopTitle,
                            textAlign: pw.TextAlign.center,
                            maxLines: 1,
                            style: pw.TextStyle(
                              fontSize: titleSize,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                          pw.SizedBox(height: isFull ? 4 : 1.5),
                          pw.Text(
                            isTiny ? 'SCAN TO ORDER' : 'SCAN TO ORDER FROM YOUR TABLE',
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(
                              fontSize: subSize,
                              fontWeight: pw.FontWeight.bold,
                              color: pdfGoldBright,
                            ),
                          ),
                        ],
                      ),
                    ),
                    pw.Container(
                      width: double.infinity,
                      height: isFull ? 3.5 : 1.8,
                      color: pdfGold,
                    ),
                  ],
                ),

                pw.Container(
                  padding: pw.EdgeInsets.all(qrPad),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    border: pw.Border.all(color: pdfGold, width: isFull ? 1.8 : 1.0),
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(isFull ? 14 : 7)),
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

                pw.Column(
                  children: [
                    pw.Container(
                      padding: pw.EdgeInsets.symmetric(
                        horizontal: isFull ? 16 : (isTiny ? 4 : 8),
                        vertical: isFull ? 7 : 2.5,
                      ),
                      decoration: pw.BoxDecoration(
                        color: pdfTealSoft,
                        border: pw.Border.all(color: pdfTeal, width: 0.6),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                      ),
                      child: pw.Text(
                        isTiny
                            ? 'Scan | Pick Table | Order'
                            : '1. Scan QR  |  2. Pick Table  |  3. Order Fresh',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: isFull ? 11.5 : (isTiny ? 5.2 : 6.6),
                          fontWeight: pw.FontWeight.bold,
                          color: pdfTealDark,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: isFull ? 7 : 2),
                    pw.Text(
                      isTiny ? 'Pay at Counter' : 'No App Needed  |  Pay at Counter',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: isFull ? 10 : (isTiny ? 5.0 : 6.3),
                        fontWeight: pw.FontWeight.bold,
                        color: pdfWalnut,
                      ),
                    ),
                    if (isFull) ...[
                      pw.SizedBox(height: 5),
                      pw.Text(
                        url,
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          color: pdfMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.all(margin),
        build: (_) {
          if (perPage == 1) {
            return pw.Center(child: buildCard());
          }
          final List<pw.Widget> rowWidgets = [];
          int placed = 0;
          for (int r = 0; r < grid.rows; r++) {
            final List<pw.Widget> cells = [];
            for (int c = 0; c < grid.cols; c++) {
              if (placed < perPage) {
                cells.add(buildCard());
                placed++;
              } else {
                cells.add(pw.SizedBox(width: cellW, height: cellH));
              }
              if (c < grid.cols - 1) cells.add(pw.SizedBox(width: gap));
            }
            rowWidgets.add(pw.Row(children: cells));
            if (r < grid.rows - 1) rowWidgets.add(pw.SizedBox(height: gap));
          }
          return pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: rowWidgets,
          );
        },
      ),
    );

    return doc.save();
  }

  Future<Uint8List> _buildQrPngBytes(String url) async {
    const double w = 1080;
    const double h = 1320;
    final shopTitle = widget.shopName.trim().isEmpty
        ? 'OUR RESTAURANT'
        : widget.shopName.trim().toUpperCase();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

    canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = _uiIvory);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(28, 28, w - 56, h - 56),
        const Radius.circular(42),
      ),
      Paint()
        ..color = _uiTealDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(52, 52, w - 104, h - 104),
        const Radius.circular(28),
      ),
      Paint()
        ..color = _uiGold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(54, 54, w - 108, 238),
        topLeft: const Radius.circular(26),
        topRight: const Radius.circular(26),
      ),
      Paint()..color = _uiTealDark,
    );
    canvas.drawRect(
      const Rect.fromLTWH(54, 292, w - 108, 10),
      Paint()..color = _uiGold,
    );

    const badgeRect = Rect.fromLTWH((w - 360) / 2, 82, 360, 42);
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(21)),
      Paint()..color = _uiTeal,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(21)),
      Paint()
        ..color = _uiGoldBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    void paintCenteredText(
      String text, {
      required double y,
      required TextStyle style,
      required double maxWidth,
      int maxLines = 1,
    }) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: style),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: maxLines,
        ellipsis: '...',
      )..layout(maxWidth: maxWidth);
      tp.paint(canvas, Offset((w - tp.width) / 2, y));
    }

    paintCenteredText(
      'PURE VEG  •  SELF ORDER',
      y: 92,
      maxWidth: 340,
      style: const TextStyle(
        color: _uiGoldSoft,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.4,
      ),
    );

    paintCenteredText(
      shopTitle,
      y: 142,
      maxWidth: w - 160,
      style: TextStyle(
        color: Colors.white,
        fontSize: shopTitle.length > 22 ? 38 : 48,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.2,
      ),
    );

    paintCenteredText(
      'SCAN TO ORDER FROM YOUR TABLE',
      y: 222,
      maxWidth: w - 160,
      style: const TextStyle(
        color: _uiGoldBright,
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.8,
      ),
    );

    final qrBoxRect = Rect.fromCenter(center: const Offset(w / 2, 670), width: 640, height: 640);
    canvas.drawRRect(
      RRect.fromRectAndRadius(qrBoxRect, const Radius.circular(32)),
      Paint()..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(qrBoxRect, const Radius.circular(32)),
      Paint()
        ..color = _uiGold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    final qrCode = QrCode.fromData(
      data: url,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);
    final int count = qrImage.moduleCount;
    const double qrDrawSize = 530;
    final double cell = qrDrawSize / count;
    const double qrLeft = (w - qrDrawSize) / 2;
    const double qrTop = 670 - qrDrawSize / 2;
    final modulePaint = Paint()..color = _uiTealDark;

    for (int row = 0; row < count; row++) {
      for (int col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(
              qrLeft + col * cell,
              qrTop + row * cell,
              cell + 0.6,
              cell + 0.6,
            ),
            modulePaint,
          );
        }
      }
    }

    const stepsRect = Rect.fromLTWH((w - 820) / 2, 1044, 820, 68);
    canvas.drawRRect(
      RRect.fromRectAndRadius(stepsRect, const Radius.circular(34)),
      Paint()..color = _uiTealSoft,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(stepsRect, const Radius.circular(34)),
      Paint()
        ..color = _uiTeal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    paintCenteredText(
      '1. Scan QR   •   2. Pick Your Table   •   3. Order Fresh',
      y: 1062,
      maxWidth: 790,
      style: const TextStyle(
        color: _uiTealDark,
        fontSize: 26,
        fontWeight: FontWeight.w800,
      ),
    );

    paintCenteredText(
      'No App Needed  •  Pay at Counter',
      y: 1140,
      maxWidth: w - 160,
      style: const TextStyle(
        color: _uiWalnut,
        fontSize: 25,
        fontWeight: FontWeight.w700,
      ),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('PNG encode failed');
      }
      return byteData.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _downloadQrPng() async {
    final url = _validatedUrl();
    if (url == null) return;

    await _saveUrl(silent: true);
    setState(() => _busy = true);
    try {
      final pngBytes = await _buildQrPngBytes(url);
      final fileName = '${_safeFilePrefix()}_Table_QR.png';
      final file = await _writeToDownloads(fileName, pngBytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved PNG: ${file.path}'),
            backgroundColor: _uiTeal,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PNG save failed: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePosterPdf() async {
    final url = _validatedUrl();
    if (url == null) return;

    await _saveUrl(silent: true);
    setState(() => _busy = true);
    try {
      final bytes = await _buildPosterPdf(url: url, perPage: _cardsPerPage);
      final fileName = '${_safeFilePrefix()}_QR_${_cardsPerPage}_per_A4.pdf';
      if (Platform.isAndroid) {
        await Printing.sharePdf(bytes: bytes, filename: fileName);
      } else {
        final file = await _writeToDownloads(fileName, bytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Saved PDF: ${file.path}'),
              backgroundColor: _uiTeal,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Save PDF error: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _printPoster() async {
    final url = _validatedUrl();
    if (url == null) return;

    await _saveUrl(silent: true);
    setState(() => _busy = true);
    try {
      final bytes = await _buildPosterPdf(url: url, perPage: _cardsPerPage);
      await Printing.layoutPdf(
        name: '${_safeFilePrefix()}_QR_${_cardsPerPage}_per_A4.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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
    final grid = _computeBestGrid(_cardsPerPage);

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
              'Table QR Poster & Print',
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
        width: 480,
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
                    const SizedBox(height: 14),
                    if (hasValidUrl) ...[
                      // Preview card (NO "Universal QR" customer text)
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
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2.5),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: _uiGoldBright, width: 0.9),
                                      ),
                                      child: const Text(
                                        'PURE VEG  •  SELF ORDER',
                                        style: TextStyle(
                                          fontSize: 9.2,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.9,
                                          color: _uiGoldSoft,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      shopDisplay,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15.5,
                                        letterSpacing: 0.6,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'SCAN TO ORDER FROM YOUR TABLE',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.85,
                                        color: _uiGoldBright,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(height: 3, color: _uiGold),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: _uiGold, width: 1.6),
                                      ),
                                      child: CustomPaint(
                                        size: const Size(156, 156),
                                        painter: _QrCodePainter(_buildScanLockedUrl(url)),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
                                      decoration: BoxDecoration(
                                        color: _uiTealSoft,
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: _uiTeal.withValues(alpha: 0.35)),
                                      ),
                                      child: const Text(
                                        '1. Scan QR  •  2. Pick Table  •  3. Order Fresh',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: _uiTealDark,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    const Text(
                                      'No App Needed  •  Pay at Counter',
                                      style: TextStyle(
                                        fontSize: 11,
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
                      ),
                      const SizedBox(height: 12),
                      // Flexible QR count selector per A4 page (1..24)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: _uiGold.withValues(alpha: 0.5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'A4 Page par kitne QR print karein?',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: _uiTealDark,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                  icon: const Icon(Icons.remove_circle_outline, color: _uiTealDark, size: 20),
                                  onPressed: _cardsPerPage > 1
                                      ? () => setState(() => _cardsPerPage--)
                                      : null,
                                ),
                                Container(
                                  constraints: const BoxConstraints(minWidth: 36),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: _uiTealSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$_cardsPerPage',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                      color: _uiTealDark,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                  icon: const Icon(Icons.add_circle_outline, color: _uiTealDark, size: 20),
                                  onPressed: _cardsPerPage < 24
                                      ? () => setState(() => _cardsPerPage++)
                                      : null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _presets.map((n) {
                                final bool sel = _cardsPerPage == n;
                                return ChoiceChip(
                                  label: Text(
                                    '$n',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: sel ? Colors.white : _uiTealDark,
                                    ),
                                  ),
                                  selected: sel,
                                  selectedColor: _uiTealDark,
                                  backgroundColor: _uiIvory,
                                  visualDensity: VisualDensity.compact,
                                  side: BorderSide(color: sel ? _uiGoldBright : _uiGold.withValues(alpha: 0.45)),
                                  onSelected: (_) => setState(() => _cardsPerPage = n),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _cardsPerPage == 1
                                  ? 'Layout: 1 Full A4 Poster'
                                  : 'Layout: ${grid.cols} × ${grid.rows} Grid on A4 (${grid.horizontal ? "Horizontal Cards" : "Vertical Cards"}) • Cut guides included',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _uiMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _uiGold,
                                foregroundColor: _uiTealDark,
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _busy ? null : _downloadQrPng,
                              icon: const Icon(Icons.download_rounded, size: 18),
                              label: Text(
                                _busy ? 'Saving...' : 'Download PNG (1 Card)',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _uiTealDark,
                                side: const BorderSide(color: _uiTeal, width: 1.4),
                                backgroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _busy ? null : _savePosterPdf,
                              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                              label: Text(
                                'Save PDF ($_cardsPerPage/A4)',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _uiGoldSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _uiGold.withValues(alpha: 0.45)),
                        ),
                        child: const Text(
                          'qr_menu folder ko Vercel ya Netlify par deploy karke uska https:// link upar paste karein. Preview, Download PNG/PDF aur A4 bulk print turant ready ho jayega.',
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
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _uiTealDark,
            foregroundColor: _uiGoldSoft,
            side: const BorderSide(color: _uiGoldBright, width: 1),
          ),
          onPressed: (_busy || !hasValidUrl) ? null : _printPoster,
          icon: const Icon(Icons.print_rounded, size: 17),
          label: Text(
            _busy ? 'Preparing...' : 'Print $_cardsPerPage QR on A4',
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
