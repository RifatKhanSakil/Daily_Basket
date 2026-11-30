// lib/invoice_pdf.dart
//
// Branded PDF invoice (logo top-left, large "Daily Basket" title), available
// to customers, inventory managers and admins once an order is confirmed.
// On Android the PDF is saved straight into the phone's Downloads folder.

import 'dart:typed_data';

import 'package:flutter/material.dart'
    show
        BuildContext,
        ScaffoldMessenger,
        SnackBar,
        SnackBarAction,
        SnackBarBehavior,
        Text;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'common.dart';
import 'invoice_saver.dart';

const _green = PdfColor.fromInt(0xFF2E7D32);
const _lightGreen = PdfColor.fromInt(0xFFE8F5E9);
const _grey = PdfColor.fromInt(0xFF616161);
const _red = PdfColor.fromInt(0xFFC62828);
const _orange = PdfColor.fromInt(0xFFE65100);

Uint8List? _logoCache;

Future<Uint8List?> _loadLogo() async {
  if (_logoCache != null) return _logoCache;
  try {
    final data = await rootBundle.load(kLogoAsset);
    return _logoCache = data.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

pw.ThemeData? _themeCache;

/// Embedded Lato (assets/fonts, SIL Open Font License). The PDF's built-in
/// Helvetica has no Unicode support: it can't draw "•", "–" or "’" and the
/// pdf package warns about it on every invoice.
Future<pw.ThemeData> _loadTheme() async {
  if (_themeCache != null) return _themeCache!;
  Future<pw.Font> font(String name) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/Lato-$name.ttf'));
  return _themeCache = pw.ThemeData.withFont(
    base: await font('Regular'),
    bold: await font('Bold'),
    italic: await font('Italic'),
    boldItalic: await font('BoldItalic'),
  );
}

/// Builds the invoice PDF bytes for [order] and its [items].
Future<Uint8List> buildInvoicePdf(RowMap order, List<RowMap> items) async {
  final logoBytes = await _loadLogo();
  final logo = logoBytes == null ? null : pw.MemoryImage(logoBytes);
  final b = PriceBreakdown.fromOrder(order);
  final status = (order['status'] ?? '').toString();
  final created = asDate(order['created_at']);
  final invNo = invoiceNumber(order);

  final doc = pw.Document(
    title: 'Daily Basket Invoice $invNo',
    author: 'Daily Basket',
    theme: await _loadTheme(),
  );

  pw.Widget kv(String k, String v) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 90,
          child: pw.Text(k, style: const pw.TextStyle(color: _grey)),
        ),
        pw.Expanded(child: pw.Text(v)),
      ],
    ),
  );

  pw.Widget sumRow(String k, String v, {bool bold = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            k,
            style: pw.TextStyle(
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              fontSize: bold ? 13 : 11,
            ),
          ),
        ),
        pw.Text(
          v,
          style: pw.TextStyle(
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            fontSize: bold ? 13 : 11,
          ),
        ),
      ],
    ),
  );

  final rows = <List<String>>[];
  for (var i = 0; i < items.length; i++) {
    final it = items[i];
    final disc = asDouble(it['discount_percent']);
    rows.add([
      '${i + 1}',
      '${it['product_name'] ?? 'Product'}'
          '${it['added_after_confirmation'] == true ? ' *' : ''}',
      bdt(asDouble(it['unit_price']), withUnit: false),
      disc > 0 ? '${pct(disc)}%' : '-',
      bdt(asDouble(it['discounted_unit_price']), withUnit: false),
      '${asInt(it['quantity'])}',
      bdt(asDouble(it['line_total']), withUnit: false),
    ]);
  }
  final hasAddedItems = items.any((i) => i['added_after_confirmation'] == true);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 8),
        child: pw.Text(
          'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: const pw.TextStyle(color: _grey, fontSize: 9),
        ),
      ),
      build: (ctx) => [
        // ── Header: logo top-left, big brand title ──────────────────────────
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (logo != null)
              pw.ClipRRect(
                horizontalRadius: 8,
                verticalRadius: 8,
                child: pw.Image(logo, width: 72, height: 72),
              ),
            if (logo != null) pw.SizedBox(width: 16),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Daily Basket',
                    style: pw.TextStyle(
                      fontSize: 34,
                      fontWeight: pw.FontWeight.bold,
                      color: _green,
                    ),
                  ),
                  pw.Text(
                    kTagline,
                    style: pw.TextStyle(
                      color: _grey,
                      fontStyle: pw.FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'INVOICE',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(invNo),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Divider(color: _green, thickness: 2),
        pw.SizedBox(height: 12),

        // ── Cancelled / refunded stamp ──────────────────────────────────────
        if (status == 'cancelled') ...[
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(vertical: 12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _red, width: 2),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            ),
            child: pw.Column(
              children: [
                pw.Text(
                  'CANCELLED',
                  style: pw.TextStyle(
                    color: _red,
                    fontSize: 30,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 4,
                  ),
                ),
                if (refundLabel(order, money: bdt) case final refund?) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    refund.toUpperCase(),
                    style: pw.TextStyle(
                      color: refundStatusOf(order) == 'refunded'
                          ? _green
                          : _orange,
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 12),
        ],

        // ── Invoice & customer details ──────────────────────────────────────
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Invoice details',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 6),
                  kv('Invoice no.', invNo),
                  kv(
                    'Order date',
                    created == null ? '-' : fmtDateTime(created),
                  ),
                  kv('Status', statusLabel(status)),
                  kv(
                    'Payment',
                    paymentSummary(order, money: bdt, separator: ' - '),
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 24),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Bill to',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 6),
                  kv('Name', (order['customer_name'] ?? '-').toString()),
                  kv('Phone', (order['phone'] ?? '-').toString()),
                  kv('Address', (order['delivery_address'] ?? '-').toString()),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 18),

        // ── Items ───────────────────────────────────────────────────────────
        pw.TableHelper.fromTextArray(
          headers: [
            '#',
            'Product',
            'Unit price',
            'Discount',
            'Disc. price',
            'Qty',
            'Line total',
          ],
          data: rows,
          headerStyle: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
            fontSize: 10,
          ),
          headerDecoration: const pw.BoxDecoration(color: _green),
          cellStyle: const pw.TextStyle(fontSize: 10),
          oddRowDecoration: const pw.BoxDecoration(color: _lightGreen),
          cellPadding: const pw.EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 5,
          ),
          columnWidths: {
            0: const pw.FixedColumnWidth(22),
            1: const pw.FlexColumnWidth(3),
            2: const pw.FlexColumnWidth(1.3),
            3: const pw.FlexColumnWidth(1),
            4: const pw.FlexColumnWidth(1.3),
            5: const pw.FixedColumnWidth(32),
            6: const pw.FlexColumnWidth(1.4),
          },
          cellAlignments: {
            0: pw.Alignment.center,
            1: pw.Alignment.centerLeft,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.center,
            4: pw.Alignment.centerRight,
            5: pw.Alignment.center,
            6: pw.Alignment.centerRight,
          },
        ),
        if (hasAddedItems)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(
              '* Added by the customer after the order was confirmed.',
              style: const pw.TextStyle(color: _grey, fontSize: 9),
            ),
          ),
        pw.SizedBox(height: 16),

        // ── Financial summary ───────────────────────────────────────────────
        pw.Row(
          children: [
            pw.Spacer(),
            pw.Container(
              width: 260,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _green),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                children: [
                  sumRow('Items total', bdt(b.itemsTotal)),
                  sumRow(
                    'Product discounts',
                    b.productDiscount > 0
                        ? '- ${bdt(b.productDiscount)}'
                        : bdt(0),
                  ),
                  sumRow('Subtotal', bdt(b.subtotal)),
                  sumRow(
                    'Occasional discount (${pct(b.flatPercent)}%)',
                    b.flatAmount > 0 ? '- ${bdt(b.flatAmount)}' : bdt(0),
                  ),
                  sumRow(
                    'Delivery charge',
                    b.deliveryFee == 0 ? 'FREE (0.00 BDT)' : bdt(b.deliveryFee),
                  ),
                  pw.Divider(),
                  sumRow('Total payable', bdt(b.total), bold: true),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 24),
        pw.Text(
          'Delivery is free for orders over 1,999 BDT; otherwise 80 BDT.',
          style: const pw.TextStyle(color: _grey, fontSize: 9),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Thank you for shopping with Daily Basket!',
          style: pw.TextStyle(color: _green, fontWeight: pw.FontWeight.bold),
        ),
      ],
    ),
  );

  return doc.save();
}

/// Fetches the latest order + items and opens the platform share/save sheet
/// (a direct download on web).
Future<void> downloadInvoice(BuildContext context, Object orderId) async {
  try {
    final order = await db
        .from('orders')
        .select('*, order_items(*)')
        .eq('id', orderId)
        .single();
    if (!invoiceAvailableFor(order)) {
      if (context.mounted) {
        toast(
          context,
          'The invoice is available once the order is confirmed.',
          error: true,
        );
      }
      return;
    }
    final items = List<RowMap>.from(order['order_items'] as List? ?? [])
      ..sort(
        (a, b) => (a['created_at'] ?? '').toString().compareTo(
          (b['created_at'] ?? '').toString(),
        ),
      );
    final bytes = await buildInvoicePdf(order, items);
    final fileName = 'DailyBasket_${invoiceNumber(order)}.pdf';

    // Android: save straight into the phone's Downloads folder.
    final savedUri = await savePdfToDownloads(bytes, fileName);
    if (savedUri != null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
            content: Text('Invoice saved to Downloads ($fileName)'),
            action: SnackBarAction(
              label: 'Open',
              onPressed: () => openSavedPdf(savedUri),
            ),
          ),
        );
      return;
    }

    // Web: browser download. Desktop / iOS / old Android: save/share sheet.
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  } catch (e) {
    if (context.mounted) {
      toast(context, 'Could not create invoice: ${errorText(e)}', error: true);
    }
  }
}
