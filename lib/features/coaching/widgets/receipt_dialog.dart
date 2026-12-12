import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/fee_ledger.dart';
import '../models/batch.dart';
import '../models/payment.dart';
import '../models/student.dart';
import 'management_form.dart';

Future<void> showReceiptDialog(
  BuildContext context, {
  required Payment payment,
  required Student student,
  required Batch batch,
  required StudentLedger ledgerAfter,
}) {
  final receiptKey = GlobalKey();
  return showDialog<void>(
      context: context,
      builder: (_) => _ReceiptDialog(
            receiptKey: receiptKey,
            payment: payment,
            student: student,
            batch: batch,
            ledger: ledgerAfter,
          ));
}

class _ReceiptDialog extends StatelessWidget {
  final GlobalKey receiptKey;
  final Payment payment;
  final Student student;
  final Batch batch;
  final StudentLedger ledger;

  const _ReceiptDialog(
      {required this.receiptKey,
      required this.payment,
      required this.student,
      required this.batch,
      required this.ledger});

  static Future<bool> _requestSavePermission() async {
    // On iOS the gallery saver requests add-only access when writing the image.
    if (!Platform.isAndroid) return true;
    if (await Permission.storage.isGranted ||
        await Permission.photos.isGranted) {
      return true;
    }
    final statuses = await [Permission.storage, Permission.photos].request();
    return statuses.values
        .any((status) => status.isGranted || status.isLimited);
  }

  static void _message(BuildContext context, String text) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _saveImage(BuildContext context) async {
    try {
      final granted = await _requestSavePermission();
      if (!context.mounted) return;
      if (!granted) {
        _message(context, 'Storage/Photos permission denied');
        return;
      }
      final boundary = receiptKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        _message(context, 'Failed to capture image');
        return;
      }
      final image = await boundary.toImage(pixelRatio: 3);
      final ByteData? data;
      try {
        data = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!context.mounted) return;
      if (data == null) {
        _message(context, 'Failed to capture image');
        return;
      }
      final result = await ImageGallerySaverPlus.saveImage(
          data.buffer.asUint8List(),
          name: 'coaching_invoice_${payment.invoiceId}');
      final saved =
          result == true || (result is Map && result['isSuccess'] == true);
      if (context.mounted) {
        _message(context,
            saved ? 'Saved successfully to gallery!' : 'Failed to save image');
      }
    } catch (error) {
      if (context.mounted) _message(context, 'Failed to save image: $error');
    }
  }

  Future<void> _copy(BuildContext context, String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) _message(context, 'Details copied to clipboard!');
    } catch (error) {
      if (context.mounted) _message(context, 'Failed to copy: $error');
    }
  }

  Future<void> _share(BuildContext context, String text) async {
    try {
      final box = context.findRenderObject() as RenderBox;
      await Share.share(text,
          subject: 'Coaching Invoice',
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size);
    } catch (error) {
      if (context.mounted) _message(context, 'Failed to share: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final invoice = 'Invoice ID: ${payment.invoiceId}';
    final details = [
      'Name: ${student.name}',
      if (student.rollId.isNotEmpty) 'Roll: ${student.rollId}',
      'Batch: ${batch.name}',
      'Paid on: ${MaterialLocalizations.of(context).formatMediumDate(payment.paidOn)}',
    ];
    final charges = [
      ('Tuition', '৳${paymentAmountText(payment.tuitionAmount)}'),
      for (final extra in payment.extras)
        (
          extra.label.isEmpty ? 'Extra charge' : extra.label,
          '৳${paymentAmountText(extra.amount)}'
        ),
    ];
    final total = '৳${paymentAmountText(payment.total)}';
    final balance = [
      'Covers: ${payment.coverageSnapshot}',
      'Dues as of today: ৳${paymentAmountText(ledger.outstanding)}',
      if (ledger.advanceCredit > 0)
        'Advance credit: ৳${paymentAmountText(ledger.advanceCredit)}',
    ];
    final text = [
      invoice,
      ...details,
      '',
      for (final (label, amount) in charges) '$label: $amount',
      'Total: $total',
      ...balance,
      if (payment.note.isNotEmpty) 'Note: ${payment.note}',
    ].join('\n');
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: dark ? const Color(0xFF1E293B) : Colors.white,
      titlePadding: EdgeInsets.zero,
      contentPadding: const EdgeInsets.all(20),
      title: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.08),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _logo(28, 8),
          const SizedBox(width: 8),
          Flexible(
              child: Text('Coaching Receipt',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary))),
        ]),
      ),
      content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: RepaintBoundary(
                key: receiptKey,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        width: 1.5,
                        color: dark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                            child: Column(children: [
                          _logo(44, 12),
                          const SizedBox(height: 6),
                          const Text('TUITION RECEIPT',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.5)),
                          const SizedBox(height: 4),
                          Text(invoice,
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                  fontWeight: FontWeight.w500)),
                        ])),
                        const _DashedDivider(),
                        const Text('STUDENT DETAILS', style: _sectionStyle),
                        const SizedBox(height: 4),
                        Text(details.first,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        for (final line in details.skip(1)) Text(line),
                        const _DashedDivider(),
                        for (final (label, amount) in charges)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(children: [
                              Expanded(
                                  child: Text(label,
                                      style: const TextStyle(fontSize: 13))),
                              Flexible(
                                  fit: FlexFit.loose,
                                  child: Align(
                                      alignment: Alignment.centerRight,
                                      child: Text(amount,
                                          style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold)))),
                            ]),
                          ),
                        const _DashedDivider(),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Flexible(
                                  child: Text('TOTAL PAID',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13))),
                              Flexible(
                                  child: Text(total,
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          color: theme.colorScheme.secondary))),
                            ]),
                        const SizedBox(height: 12),
                        for (final line in balance) Text(line),
                        if (payment.note.isNotEmpty) ...[
                          const _DashedDivider(),
                          const Text('NOTE', style: _sectionStyle),
                          const SizedBox(height: 4),
                          Text(payment.note,
                              style: const TextStyle(
                                  fontSize: 12, fontStyle: FontStyle.italic)),
                        ],
                      ]),
                )),
          )),
      actions: [
        Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy'),
                  onPressed: () => _copy(context, text)),
              Builder(
                  builder: (anchor) => TextButton.icon(
                      icon: const Icon(Icons.share_rounded, size: 16),
                      label: const Text('Share'),
                      onPressed: () => _share(anchor, text))),
              ElevatedButton.icon(
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Save Image'),
                  onPressed: () => _saveImage(context)),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close')),
            ])
      ],
    );
  }

  static const _sectionStyle = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.bold,
      color: Colors.grey,
      letterSpacing: 0.5);

  Widget _logo(double size, double radius) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset('assets/app_logo.png', width: size, height: size));
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).brightness == Brightness.dark
        ? Colors.white24
        : Colors.black12;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: LayoutBuilder(
          builder: (_, constraints) => Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < (constraints.maxWidth / 10).floor(); i++)
                    SizedBox(
                        width: 5, height: 1, child: ColoredBox(color: color)),
                ],
              )),
    );
  }
}
