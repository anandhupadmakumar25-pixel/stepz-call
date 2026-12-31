import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../network/api_client.dart';
import '../../models/quotation_model.dart';
import '../../models/invoice_model.dart';
import '../../models/receipt_voucher_model.dart';
import '../../models/document_template_model.dart';
import '../../models/plan_model.dart';

class PdfInvoiceService {
  static pw.Page _buildCanvaPdfPage({
    required List<CanvasElement> elements,
    required Map<String, String> tags,
    required List<dynamic> items,
    required pw.MemoryImage? branchLogo,
    List<String>? customColumns,
    bool showQty = true,
    bool showPrice = true,
    bool showTax = true,
  }) {
    String resolveTags(String raw) {
      var out = raw;
      final discVal = double.tryParse(tags['discount'] ?? '0') ?? 0.0;
      if (discVal > 0 &&
          out.contains('TOTAL AMOUNT') &&
          !out.toLowerCase().contains('discount') &&
          !out.contains('{{discount}}')) {
        out = out.replaceFirst(
          'TOTAL AMOUNT',
          'Discount : -{{currency}} {{discount}}\nTOTAL AMOUNT',
        );
      }
      tags.forEach((k, v) {
        out = out.replaceAll('{{$k}}', v);
      });
      if (raw.contains('|') && (raw.contains('{{branch_') || raw.contains('{{company_'))) {
        final cleanedParts = out
            .split('|')
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty && p.toLowerCase() != 'tel:' && p.toLowerCase() != 'email:')
            .toList();
        out = cleanedParts.join('  |  ');
      }
      return out;
    }

    String cellFor(dynamic item, String col, int rowIdx) {
      final Map<String, dynamic> m;
      if (item is Map) {
        m = Map<String, dynamic>.from(item);
      } else if (item is QuotationItemModel) {
        m = {
          'qty': item.quantity,
          'quantity': item.quantity,
          'description': item.isSectionTitle
              ? item.title
              : (item.itemDescription.isNotEmpty ? '${item.description}\n${item.itemDescription}' : item.description),
          'name': item.isSectionTitle ? item.title : item.description,
          'item_code': item.itemCode,
          'code': item.itemCode,
          'unit_price': item.unitPrice,
          'rate': item.unitPrice,
          'cst': item.cst,
          'cost_price': item.costPrice,
          'gross_margin': item.grossMargin,
          'tax_percent': item.taxPercent,
          'total': item.total,
          'amount': item.total,
          ...item.customFields,
        };
      } else {
        m = <String, dynamic>{};
      }
      final c = col.toLowerCase().trim();
      if (c == 'sl. no' || c == 'sl no' || c == 'sr no' || c == 's.no' || c == '#') {
        return '${rowIdx + 1}';
      }
      if (c.contains('qty')) {
        final q = num.tryParse((m['qty'] ?? m['quantity'] ?? 1).toString()) ?? 1;
        return q == q.roundToDouble() ? q.toInt().toString() : q.toString();
      }
      if (c.contains('item name') || c.contains('description')) {
        return (m['description'] ?? m['name'] ?? '').toString();
      }
      if (c.contains('code') && !c.contains('hs')) {
        return (m['item_code'] ?? m['code'] ?? '').toString();
      }
      if (c.contains('category')) return (m['category'] ?? m['Category'] ?? '').toString();
      if (c.contains('hs')) return (m['hs_code'] ?? m['HS code'] ?? m['HS Code'] ?? '').toString();
      if (c == 'pkg') return (m['pkg'] ?? m['Pkg'] ?? '').toString();
      if (c.contains('origin')) return (m['origin'] ?? m['Origin'] ?? '').toString();
      if (c.contains('unit price') || c.contains('rate')) {
        final v = num.tryParse((m['unit_price'] ?? m['rate'] ?? 0).toString()) ?? 0;
        return v.toStringAsFixed(2);
      }
      if (c.contains('ex. tax') || c.contains('subtotal')) {
        final q = num.tryParse((m['qty'] ?? m['quantity'] ?? 1).toString()) ?? 1;
        final r = num.tryParse((m['unit_price'] ?? m['rate'] ?? 0).toString()) ?? 0;
        return (q * r).toStringAsFixed(2);
      }
      if (c.contains('vat%') || c.contains('tax%') || c.contains('vat %') || c.contains('tax %')) {
        final t = num.tryParse((m['tax_percent'] ?? 0).toString()) ?? 0;
        return '${t.toStringAsFixed(0)}%';
      }
      if (c == 'vat' || c == 'tax') {
        final q = num.tryParse((m['qty'] ?? m['quantity'] ?? 1).toString()) ?? 1;
        final r = num.tryParse((m['unit_price'] ?? m['rate'] ?? 0).toString()) ?? 0;
        final t = num.tryParse((m['tax_percent'] ?? 0).toString()) ?? 0;
        return ((q * r) * (t / 100)).toStringAsFixed(2);
      }
      if (c == 'cst' || c == 'cost' || c == 'cost price') {
        final v = num.tryParse((m['cst'] ?? m['cost_price'] ?? 0).toString()) ?? 0;
        return v.toStringAsFixed(2);
      }
      if (c.contains('margin')) {
        final v = num.tryParse((m['gross_margin'] ?? 0).toString()) ?? 0;
        return v.toStringAsFixed(2);
      }
      if (c.contains('total') || c.contains('amount')) {
        final q = num.tryParse((m['qty'] ?? m['quantity'] ?? 1).toString()) ?? 1;
        final r = num.tryParse((m['unit_price'] ?? m['rate'] ?? 0).toString()) ?? 0;
        final t = num.tryParse((m['tax_percent'] ?? 0).toString()) ?? 0;
        final d = num.tryParse((m['discount_percent'] ?? 0).toString()) ?? 0;
        final rawStored = m['total'] ?? m['amount'];
        final stored = rawStored != null ? num.tryParse(rawStored.toString()) : null;
        final discounted = (q * r) * (1 - d / 100);
        final val = stored ?? (discounted * (1 + t / 100));
        return val.toStringAsFixed(2);
      }
      return (m[col] ?? m.entries.where((e) => e.key.toLowerCase().trim() == c).firstOrNull?.value ?? '').toString();
    }

    final tableEl = elements.where((e) => e.type == 'table').firstOrNull;

    pw.Widget buildSingleEl(CanvasElement el, {double? topOverride}) {
      final fg = _pdfColorFromHex(el.colorHex, PdfColors.blueGrey900);
      final hasBg = el.bgColorHex.isNotEmpty;
      final bg = hasBg ? _pdfColorFromHex(el.bgColorHex, PdfColors.white) : null;
      final hasBorder = el.borderWidth > 0 && el.borderColorHex.isNotEmpty;
      final borderColor = _pdfColorFromHex(el.borderColorHex, PdfColors.grey700);

      pw.Widget child;
      if (el.type == 'line') {
        child = pw.Container(
          width: el.w,
          height: el.borderWidth > 0 ? el.borderWidth : 1.0,
          color: fg,
        );
      } else if (el.type == 'box') {
        child = pw.Container(
          width: el.w,
          height: el.h,
          decoration: pw.BoxDecoration(
            color: bg,
            border: hasBorder ? pw.Border.all(color: borderColor, width: el.borderWidth) : null,
          ),
        );
      } else if (el.type == 'image') {
        final img = el.imageSource == '{{branch_logo}}'
            ? branchLogo
            : (_decodeLogo(el.imageSource) ?? branchLogo);
        child = img != null
            ? pw.Center(
                child: pw.Image(
                  img,
                  fit: pw.BoxFit.contain,
                  alignment: pw.Alignment.center,
                ),
              )
            : pw.SizedBox();
      } else {
        final align = el.align == 'center'
            ? pw.TextAlign.center
            : (el.align == 'right' ? pw.TextAlign.right : pw.TextAlign.left);
        final resolvedText = resolveTags(el.text);
        final isTermsEl = el.id.toLowerCase().contains('terms') ||
            el.text.toLowerCase().contains('{{terms}}') ||
            resolvedText.toLowerCase().contains('terms & conditions');
        child = pw.Container(
          width: el.w,
          height: el.h,
          decoration: pw.BoxDecoration(
            color: bg,
            border: hasBorder ? pw.Border.all(color: borderColor, width: el.borderWidth) : null,
          ),
          child: pw.Text(
            resolvedText,
            textAlign: align,
            style: pw.TextStyle(
              fontSize: el.fontSize,
              lineSpacing: isTermsEl ? 3.8 : 1.4,
              fontWeight: el.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              fontStyle: el.italic ? pw.FontStyle.italic : pw.FontStyle.normal,
              color: fg,
            ),
          ),
        );
      }

      final bool isCenteredLogo = el.type == 'image' &&
          (el.imageSource == '{{branch_logo}}' || el.id == 'std_logo' || el.align == 'center');
      final double effectiveLeft = isCenteredLogo
          ? ((PdfPageFormat.a4.width - el.w) / 2).clamp(0.0, PdfPageFormat.a4.width)
          : el.x;

      return pw.Positioned(
        left: effectiveLeft,
        top: topOverride ?? el.y,
        child: pw.SizedBox(width: el.w, height: el.h, child: child),
      );
    }

    if (tableEl == null) {
      return pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (ctx) => pw.Stack(children: elements.map((el) => buildSingleEl(el)).toList()),
      );
    }

    final aboveElements = elements.where((e) => e.id != tableEl.id && e.y < (tableEl.y + tableEl.h - 12)).toList();
    bool isFooterElement(CanvasElement e) =>
        e.type == 'text' && (e.id.toLowerCase().contains('footer') || e.y >= 770);
    final footerEl = elements.where((e) => e.id != tableEl.id && isFooterElement(e)).firstOrNull;
    final belowElements = elements
        .where((e) => e.id != tableEl.id && e.y >= (tableEl.y + tableEl.h - 12) && e.id != footerEl?.id)
        .toList();

    final hasItemCodeInItems = items.any((it) {
      if (it is QuotationItemModel) return !it.isSectionTitle && it.itemCode.trim().isNotEmpty;
      if (it is Map) return (it['item_code'] ?? it['code'] ?? '').toString().trim().isNotEmpty;
      return false;
    });
    final List<String> cols;
    if (customColumns != null) {
      final stdLower = {'sl no', 'sl. no', 'sr no', 's.no', '#', 'item code', 'item name', 'qty', 'unit price', 'tax %', 'vat %', 'tax%', 'vat%', 'total'};
      final extraCols = customColumns.where((c) => !stdLower.contains(c.toLowerCase().trim())).toList();
      cols = [
        'SL No',
        if (hasItemCodeInItems) 'Item Code',
        'Item Name',
        ...extraCols,
        if (showQty) 'Qty',
        if (showPrice) 'Unit price',
        if (showTax) 'Tax %',
        'Total',
      ];
    } else {
      final rawCols = tableEl.tableColumns.isEmpty ? ['SL No', 'Item Name', 'Qty', 'Unit price', 'Total'] : tableEl.tableColumns;
      final hasSl = rawCols.any((c) {
        final lc = c.toLowerCase().trim();
        return lc == 'sl. no' || lc == 'sl no' || lc == 'sr no' || lc == 's.no' || lc == '#';
      });
      cols = hasSl ? rawCols : ['SL No', ...rawCols];
    }
    final tableFg = _pdfColorFromHex(tableEl.colorHex, PdfColors.blueGrey900);
    final headerBg = tableEl.bgColorHex.isNotEmpty
        ? _pdfColorFromHex(tableEl.bgColorHex, PdfColors.blueGrey50)
        : PdfColors.blueGrey50;
    final double tableFontSize = tableEl.fontSize.clamp(7.0, 9.0);
    final Map<int, pw.TableColumnWidth> canvaColWidths = {};
    for (int i = 0; i < cols.length; i++) {
      final lc = cols[i].toLowerCase().trim();
      if (lc == 'sl. no' || lc == 'sl no' || lc == 'sr no' || lc == 's.no' || lc == '#') {
        canvaColWidths[i] = const pw.FixedColumnWidth(30);
      } else if (lc.contains('item name') || lc.contains('description')) {
        canvaColWidths[i] = const pw.FlexColumnWidth(3.0);
      } else if (lc.contains('code') && !lc.contains('hs')) {
        canvaColWidths[i] = const pw.FixedColumnWidth(58);
      } else if (lc.contains('qty')) {
        canvaColWidths[i] = const pw.FixedColumnWidth(34);
      } else if (lc.contains('tax') || lc.contains('vat')) {
        canvaColWidths[i] = const pw.FixedColumnWidth(40);
      } else if (lc.contains('unit price') || lc.contains('rate')) {
        canvaColWidths[i] = const pw.FixedColumnWidth(58);
      } else if (lc.contains('total') || lc.contains('amount')) {
        canvaColWidths[i] = const pw.FixedColumnWidth(64);
      } else {
        canvaColWidths[i] = const pw.FlexColumnWidth(1.3);
      }
    }

    final tableWidget = pw.Padding(
      padding: pw.EdgeInsets.only(
        left: tableEl.x.clamp(0.0, 500.0),
        right: (PdfPageFormat.a4.width - tableEl.x - tableEl.w).clamp(0.0, 500.0),
      ),
      child: pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.6),
        columnWidths: canvaColWidths,
        children: [
          pw.TableRow(
            repeat: true,
            decoration: pw.BoxDecoration(color: headerBg),
            children: cols
                .map((c) => pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                      child: pw.Text(
                        c,
                        style: pw.TextStyle(fontSize: tableFontSize, fontWeight: pw.FontWeight.bold, color: tableFg),
                        textAlign: pw.TextAlign.left,
                      ),
                    ))
                .toList(),
          ),
          ...items.asMap().entries.map((entry) => pw.TableRow(
                children: cols.map((c) {
                  final lc = c.toLowerCase().trim();
                  final isItemNameCol = lc.contains('item name') || lc.contains('description');
                  if (isItemNameCol) {
                    String title = '';
                    String desc = '';
                    final it = entry.value;
                    if (it is QuotationItemModel) {
                      title = it.isSectionTitle ? it.title : it.description;
                      desc = it.isSectionTitle ? '' : it.itemDescription.trim();
                    } else if (it is Map) {
                      title = (it['description'] ?? it['name'] ?? '').toString().trim();
                      desc = (it['item_description'] ?? '').toString().trim();
                    }
                    return pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            title,
                            textAlign: pw.TextAlign.left,
                            style: pw.TextStyle(
                              fontSize: tableFontSize,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.grey900,
                            ),
                          ),
                          if (desc.isNotEmpty)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(top: 1.5),
                              child: pw.Text(
                                desc,
                                textAlign: pw.TextAlign.left,
                                style: pw.TextStyle(
                                  fontSize: (tableFontSize - 1.5).clamp(5.5, 7.5),
                                  fontWeight: pw.FontWeight.normal,
                                  color: PdfColors.grey600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }
                  return pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
                    child: pw.Text(
                      cellFor(entry.value, c, entry.key),
                      textAlign: pw.TextAlign.left,
                      style: pw.TextStyle(fontSize: tableFontSize, color: PdfColors.grey900),
                    ),
                  );
                }).toList(),
              )),
        ],
      ),
    );

    bool isTermsElement(CanvasElement e) {
      if (e.type != 'text') return false;
      final idL = e.id.toLowerCase();
      final txtL = e.text.toLowerCase();
      return idL.contains('terms') || txtL.contains('{{terms}}');
    }

    final termsBelowEl = belowElements
            .where((e) => e.type == 'text' && e.text.toLowerCase().contains('{{terms}}'))
            .firstOrNull ??
        belowElements.where(isTermsElement).firstOrNull;
    final List<CanvasElement> preTermsBelow;
    final List<CanvasElement> postTermsBelow;
    if (termsBelowEl != null) {
      bool isDuplicateTerms(CanvasElement e) =>
          e.id == termsBelowEl.id ||
          (e.type == 'text' && e.text.toLowerCase().contains('{{terms}}'));
      preTermsBelow = belowElements.where((e) => !isDuplicateTerms(e) && e.y < termsBelowEl.y).toList();
      postTermsBelow = belowElements.where((e) => !isDuplicateTerms(e) && e.y >= termsBelowEl.y).toList();
    } else {
      preTermsBelow = belowElements;
      postTermsBelow = const [];
    }

    double stackHeightFor(List<CanvasElement> group) {
      if (group.isEmpty) return 0.0;
      final minY = group.map((e) => e.y).reduce((a, b) => a < b ? a : b);
      return group.map((e) => (e.y - minY) + e.h).reduce((a, b) => a > b ? a : b) + 12.0;
    }

    final double preTermsMinY = preTermsBelow.isNotEmpty
        ? preTermsBelow.map((e) => e.y).reduce((a, b) => a < b ? a : b)
        : (tableEl.y + tableEl.h);
    final double preTermsHeight = stackHeightFor(preTermsBelow);

    final double postTermsMinY = postTermsBelow.isNotEmpty
        ? postTermsBelow.map((e) => e.y).reduce((a, b) => a < b ? a : b)
        : 0.0;
    final double postTermsHeight = stackHeightFor(postTermsBelow);

    const double pageVerticalMargin = 34.0;
    final String docNum = (tags['doc_number'] ?? '').trim();

    return pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.symmetric(vertical: pageVerticalMargin),
      header: (ctx) {
        if (ctx.pageNumber <= 1) return pw.SizedBox.shrink();
        return pw.Container(
          margin: const pw.EdgeInsets.only(left: 32, right: 32, bottom: 12),
          padding: const pw.EdgeInsets.only(bottom: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.6)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                docNum.isNotEmpty ? '$docNum  •  Continued' : 'Continued',
                style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
              ),
            ],
          ),
        );
      },
      footer: (ctx) {
        final String fText;
        if (footerEl != null) {
          fText = resolveTags(footerEl.text).trim();
        } else {
          final fallbackParts = <String>[
            if ((tags['branch_name'] ?? '').trim().isNotEmpty) tags['branch_name']!.trim(),
            if ((tags['branch_address'] ?? '').trim().isNotEmpty) tags['branch_address']!.trim(),
            if ((tags['branch_email'] ?? '').trim().isNotEmpty) tags['branch_email']!.trim(),
            if ((tags['branch_phone'] ?? '').trim().isNotEmpty) 'tel: ${tags['branch_phone']!.trim()}',
          ];
          fText = fallbackParts.join('  |  ');
        }
        if (fText.isEmpty) return pw.SizedBox.shrink();
        return pw.Container(
          width: PdfPageFormat.a4.width - 64,
          margin: const pw.EdgeInsets.fromLTRB(32, 8, 32, 0),
          padding: const pw.EdgeInsets.only(top: 6, bottom: 4),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300, width: 0.6)),
          ),
          child: pw.Text(
            fText,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: footerEl?.fontSize ?? 8.5,
              fontWeight: (footerEl?.bold ?? true) ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: PdfColors.blueGrey800,
            ),
          ),
        );
      },
      build: (ctx) => [
        if (aboveElements.isNotEmpty)
          pw.SizedBox(
            width: PdfPageFormat.a4.width,
            height: (tableEl.y - pageVerticalMargin).clamp(20.0, 760.0),
            child: pw.Stack(
              children: aboveElements
                  .map((el) => buildSingleEl(el, topOverride: (el.y - pageVerticalMargin).clamp(0.0, 760.0)))
                  .toList(),
            ),
          ),
        tableWidget,
        if (preTermsBelow.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.SizedBox(
            width: PdfPageFormat.a4.width,
            height: preTermsHeight.clamp(20.0, 760.0),
            child: pw.Stack(
              children: preTermsBelow
                  .map((el) => buildSingleEl(el, topOverride: (el.y - preTermsMinY).clamp(0.0, 740.0)))
                  .toList(),
            ),
          ),
        ],
        if (termsBelowEl != null && resolveTags(termsBelowEl.text).trim().isNotEmpty) ...[
          pw.SizedBox(height: 8),
          ...resolveTags(termsBelowEl.text)
              .split('\n')
              .where((line) => line.trim().isNotEmpty)
              .map((line) {
            final fg = _pdfColorFromHex(termsBelowEl.colorHex, PdfColors.blueGrey900);
            final rightPad = (PdfPageFormat.a4.width - termsBelowEl.x - termsBelowEl.w).clamp(16.0, 500.0);
            return pw.Padding(
              padding: pw.EdgeInsets.only(
                left: termsBelowEl.x.clamp(16.0, 500.0),
                right: rightPad,
                bottom: 4.0,
              ),
              child: pw.Text(
                line,
                style: pw.TextStyle(
                  fontSize: termsBelowEl.fontSize,
                  lineSpacing: 3.8,
                  fontWeight: termsBelowEl.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  fontStyle: termsBelowEl.italic ? pw.FontStyle.italic : pw.FontStyle.normal,
                  color: fg,
                ),
              ),
            );
          }),
        ],
        if (postTermsBelow.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.SizedBox(
            width: PdfPageFormat.a4.width,
            height: postTermsHeight.clamp(20.0, 760.0),
            child: pw.Stack(
              children: postTermsBelow
                  .map((el) => buildSingleEl(el, topOverride: (el.y - postTermsMinY).clamp(0.0, 740.0)))
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }

  static String amountToWordsEn(double amount, String currency) {
    if (amount.isNaN || amount.isInfinite || amount <= 0) return '';
    final int whole = amount.floor();
    final int cents = ((amount - whole) * 100).round();
    final int finalWhole = cents >= 100 ? whole + 1 : whole;
    final int finalCents = cents >= 100 ? 0 : cents;

    const ones = [
      '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine',
      'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen',
      'Seventeen', 'Eighteen', 'Nineteen'
    ];
    const tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];

    String threeDigits(int n) {
      final parts = <String>[];
      if (n >= 100) {
        parts.add('${ones[n ~/ 100]} Hundred');
        n %= 100;
      }
      if (n >= 20) {
        final t = tens[n ~/ 10];
        final o = ones[n % 10];
        parts.add(o.isNotEmpty ? '$t-$o' : t);
      } else if (n > 0) {
        parts.add(ones[n]);
      }
      return parts.join(' ');
    }

    String intToWords(int n) {
      if (n == 0) return 'Zero';
      const scales = ['', 'Thousand', 'Million', 'Billion'];
      final groups = <String>[];
      int scaleIdx = 0;
      while (n > 0 && scaleIdx < scales.length) {
        final chunk = n % 1000;
        if (chunk > 0) {
          final w = threeDigits(chunk);
          groups.add(scales[scaleIdx].isNotEmpty ? '$w ${scales[scaleIdx]}' : w);
        }
        n ~/= 1000;
        scaleIdx++;
      }
      return groups.reversed.join(' ');
    }

    final code = currency.trim().toUpperCase();
    const names = {
      'QAR': ['Qatari Riyal', 'Qatari Riyals', 'Dirham', 'Dirhams'],
      'AED': ['UAE Dirham', 'UAE Dirhams', 'Fil', 'Fils'],
      'SAR': ['Saudi Riyal', 'Saudi Riyals', 'Halala', 'Halalas'],
      'KWD': ['Kuwaiti Dinar', 'Kuwaiti Dinars', 'Fil', 'Fils'],
      'OMR': ['Omani Rial', 'Omani Rials', 'Baisa', 'Baisas'],
      'BHD': ['Bahraini Dinar', 'Bahraini Dinars', 'Fil', 'Fils'],
      'INR': ['Indian Rupee', 'Indian Rupees', 'Paisa', 'Paise'],
      'USD': ['US Dollar', 'US Dollars', 'Cent', 'Cents'],
      'EUR': ['Euro', 'Euros', 'Cent', 'Cents'],
      'GBP': ['British Pound', 'British Pounds', 'Penny', 'Pence'],
    };
    final c = names[code] ?? [code.isEmpty ? 'Unit' : code, '${code.isEmpty ? 'Unit' : code}s', 'Cent', 'Cents'];
    final mainUnit = finalWhole == 1 ? c[0] : c[1];
    final subUnit = finalCents == 1 ? c[2] : c[3];

    if (finalCents > 0) {
      return '${intToWords(finalWhole)} $mainUnit and ${intToWords(finalCents)} $subUnit Only';
    }
    return '${intToWords(finalWhole)} $mainUnit Only';
  }

  static PdfColor _pdfColorFromHex(String? hex, PdfColor fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    try {
      final clean = hex.replaceAll('#', '');
      if (clean.length == 6) {
        return PdfColor.fromInt(int.parse('FF$clean', radix: 16));
      }
    } catch (_) {}
    return fallback;
  }
  static pw.MemoryImage? _decodeLogo(String? logo) {
    if (logo == null || logo.trim().isEmpty) return null;
    try {
      String clean = logo.trim();
      if (clean.contains(',')) {
        clean = clean.split(',').last.trim();
      }
      final bytes = base64Decode(clean);
      if (bytes.isNotEmpty) {
        return pw.MemoryImage(bytes);
      }
    } catch (_) {}
    return null;
  }

  static Future<pw.MemoryImage?> _resolveLogo(String? logo) async {
    if (logo == null || logo.trim().isEmpty) return null;
    final trimmed = logo.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://') || trimmed.startsWith('/')) {
      final resolvedUrl = ApiClient.resolveMediaUrl(trimmed);
      if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
        try {
          final resp = await http.get(Uri.parse(resolvedUrl)).timeout(const Duration(seconds: 5));
          if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
            return pw.MemoryImage(resp.bodyBytes);
          }
        } catch (_) {}
      }
      return null;
    }
    return _decodeLogo(trimmed);
  }

  static Future<pw.ThemeData?> _loadUnicodeTheme() async {
    try {
      final base = await PdfGoogleFonts.notoSansRegular();
      final bold = await PdfGoogleFonts.notoSansBold();
      pw.Font? arabic;
      try {
        arabic = await PdfGoogleFonts.notoSansArabicRegular();
      } catch (_) {}
      return pw.ThemeData.withFont(
        base: base,
        bold: bold,
        fontFallback: [if (arabic != null) arabic],
      );
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> generateQuotationPdf(
    QuotationModel quotation, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
    bool includeCst = false,
  }) async {
    final theme = await _loadUnicodeTheme();
    final pdf = pw.Document(theme: theme);
    final curr = quotation.currency.isNotEmpty ? quotation.currency : 'INR';
    final hasCustomTpl = quotation.templateSnapshot.isNotEmpty;
    final tpl = TemplateLayoutConfig.fromJson(quotation.templateSnapshot, docType: 'QUOTATION');
    final logoImage = await _resolveLogo(tpl.logoOverride.trim().isNotEmpty ? tpl.logoOverride : companyLogo);
    final tplColor = _pdfColorFromHex(tpl.primaryColorHex, PdfColors.indigo800);
    final tplAccent = _pdfColorFromHex(tpl.accentColorHex, PdfColors.green800);
    final borderRadius = tpl.borderStyle == 'rounded' ? 10.0 : 4.0;
    final hasPageBorder = hasCustomTpl && tpl.borderStyle != 'none';

    if (tpl.useCanvasMode && tpl.canvasElements.isNotEmpty) {
      final tags = <String, String>{
        'doc_number': quotation.quotationNumber,
        'date': quotation.date,
        'client_po': quotation.clientCode,
        'incoterms': quotation.incoterms,
        'currency': curr,
        'delivery_address': quotation.location,
        'company_trn': companyGstin ?? '',
        'customer_name': quotation.customerName,
        'customer_address': quotation.customerAddress,
        'contact_person': quotation.contactPerson,
        'customer_phone': quotation.customerPhone,
        'customer_trn': quotation.crNumber,
        'subtotal': quotation.subtotal.toStringAsFixed(2),
        'tax_amount': quotation.taxAmount.toStringAsFixed(2),
        'discount': quotation.discountAmount.toStringAsFixed(2),
        'extra_charge': '0.00',
        'grand_total': quotation.grandTotal.toStringAsFixed(2),
        'amount_in_words': amountToWordsEn(quotation.grandTotal, curr),
        'vat_in_words': quotation.taxAmount > 0 ? amountToWordsEn(quotation.taxAmount, curr) : '',
        'bank_details': tpl.bankDetailsText,
        'terms': quotation.termsAndConditions.isNotEmpty
            ? quotation.termsAndConditions
            : tpl.termsAndConditions,
        'branch_name': companyName,
        'branch_address': companyAddress ?? '',
        'branch_email': companyEmail ?? '',
        'branch_phone': companyPhone ?? '',
        'sales_rep_name': quotation.salesRepName.isNotEmpty ? quotation.salesRepName : quotation.createdByName,
        'sales_rep_phone': quotation.createdByPhone.isNotEmpty ? quotation.createdByPhone : (companyPhone ?? ''),
      };
      pdf.addPage(_buildCanvaPdfPage(
        elements: tpl.canvasElements,
        tags: tags,
        items: quotation.items,
        branchLogo: logoImage,
        customColumns: quotation.customColumns,
        showQty: quotation.showQty,
        showPrice: quotation.showPrice,
        showTax: quotation.showTax,
      ));
      return pdf.save();
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (pw.Context context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Thank you for your business! This quotation is valid for 15 days from issue date.',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
              ),
            ],
          ),
        ),
        build: (pw.Context context) {
          return [
              // Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (logoImage != null) ...[
                          pw.Container(
                            width: 52,
                            height: 52,
                            margin: const pw.EdgeInsets.only(right: 12),
                            decoration: pw.BoxDecoration(
                              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                              border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                            ),
                            child: pw.ClipRRect(
                              horizontalRadius: 8,
                              verticalRadius: 8,
                              child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                            ),
                          ),
                        ],
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                companyName,
                                style: pw.TextStyle(
                                  fontSize: 18,
                                  fontWeight: pw.FontWeight.bold,
                                  color: tplColor,
                                ),
                              ),
                              if (companyGstin != null && companyGstin.isNotEmpty) ...[
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  '${curr == 'INR' ? 'GSTIN' : 'TRN / Tax ID'}: $companyGstin',
                                  style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo800),
                                ),
                              ],
                              if (companyAddress != null && companyAddress.isNotEmpty) ...[
                                pw.SizedBox(height: 2),
                                pw.Text(companyAddress, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                              ],
                              pw.SizedBox(height: 2),
                              pw.Row(
                                children: [
                                  if (companyPhone != null && companyPhone.isNotEmpty)
                                    pw.Text('Phone: $companyPhone   ', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                  if (companyEmail != null && companyEmail.isNotEmpty)
                                    pw.Text('Email: $companyEmail', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                ],
                              ),
                              if (companyWebsite != null && companyWebsite.isNotEmpty) ...[
                                pw.SizedBox(height: 1),
                                pw.Text(companyWebsite, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.indigo700)),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 16),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: pw.BoxDecoration(
                          color: includeCst ? PdfColors.amber50 : tplColor,
                          borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
                          border: pw.Border.all(color: includeCst ? PdfColors.amber300 : tplColor),
                        ),
                        child: pw.Text(
                          includeCst
                              ? 'INTERNAL CST & MARGIN QUOTATION'
                              : (tpl.titleOverride.isNotEmpty ? tpl.titleOverride.toUpperCase() : 'SALES QUOTATION'),
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: includeCst ? PdfColors.amber900 : PdfColors.white,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text('Quote #: ${quotation.quotationNumber}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                      pw.Text('Date: ${quotation.date}', style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                      if (quotation.validUntil != null && quotation.validUntil!.isNotEmpty)
                        pw.Text('Valid Until: ${quotation.validUntil}', style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                    ],
                  ),
                ],
              ),
              pw.Divider(color: tplColor, thickness: 1.5, height: 22),

              // Customer Info
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('QUOTATION FOR:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey600)),
                      pw.SizedBox(height: 4),
                      pw.Text(quotation.customerName, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                      if (quotation.customerPhone.isNotEmpty)
                        pw.Text('Phone: ${quotation.customerPhone}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                      if (quotation.customerEmail.isNotEmpty)
                        pw.Text('Email: ${quotation.customerEmail}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                      if (quotation.customerAddress.isNotEmpty)
                        pw.Text(quotation.customerAddress, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      if (quotation.crNumber.isNotEmpty)
                        pw.Text('TRN / GSTIN: ${quotation.crNumber}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                      if (tpl.filledFields.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        ...tpl.filledFields.entries.map((e) => pw.Text(
                              '${e.key}: ${e.value}',
                              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: tplColor),
                            )),
                      ],
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('PREPARED BY:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey600)),
                      pw.SizedBox(height: 4),
                      pw.Text(quotation.createdByName.isNotEmpty ? quotation.createdByName : 'Sales Team', style: const pw.TextStyle(fontSize: 11)),
                      pw.Text('Status: ${quotation.status}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo700)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 20),

              // Line Items Table with Custom Columns & Section Titles
              () {
                final customCols = quotation.customColumns;
                final showQty = quotation.showQty;
                final showPrice = quotation.showPrice;
                final showTax = quotation.showTax;

                final hasItemCode = quotation.items.any((i) => i.itemCode.trim().isNotEmpty);
                final Map<int, pw.TableColumnWidth> colWidths = {
                  0: const pw.FixedColumnWidth(32),
                };
                int cIdx = 1;
                if (hasItemCode) colWidths[cIdx++] = const pw.FixedColumnWidth(50); // Item Code
                colWidths[cIdx++] = const pw.FlexColumnWidth(3.0);
                for (int i = 0; i < customCols.length; i++) {
                  colWidths[cIdx++] = const pw.FlexColumnWidth(1.2);
                }
                if (showQty) colWidths[cIdx++] = const pw.FixedColumnWidth(34);
                if (includeCst) {
                  colWidths[cIdx++] = const pw.FixedColumnWidth(44); // CST
                  colWidths[cIdx++] = const pw.FixedColumnWidth(48); // SUM Cost
                }
                if (showPrice) colWidths[cIdx++] = const pw.FixedColumnWidth(60);
                if (showTax && !includeCst) colWidths[cIdx++] = const pw.FixedColumnWidth(40);
                colWidths[cIdx++] = const pw.FixedColumnWidth(68); // Total
                if (includeCst) {
                  colWidths[cIdx++] = const pw.FixedColumnWidth(50); // Margin
                }

                return pw.Table(
                  border: pw.TableBorder(
                    horizontalInside: const pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                    bottom: const pw.BorderSide(color: PdfColors.grey300, width: 1),
                  ),
                  columnWidths: colWidths,
                  children: [
                    // Table Header
                    pw.TableRow(
                      repeat: true,
                      decoration: pw.BoxDecoration(color: includeCst ? PdfColors.amber50 : tplColor),
                      children: [
                        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('SL No', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: includeCst ? PdfColors.black : PdfColors.white))),
                        if (hasItemCode)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Item Code', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: includeCst ? PdfColors.black : PdfColors.white))),
                        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Item Description', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: includeCst ? PdfColors.black : PdfColors.white))),
                        for (final col in customCols)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(col, textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: includeCst ? PdfColors.black : PdfColors.white))),
                        if (showQty)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Qty', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: includeCst ? PdfColors.black : PdfColors.white))),
                        if (includeCst) ...[
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('CST', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.amber900))),
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('SUM', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.amber900))),
                        ],
                        if (showPrice)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Rate', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: includeCst ? PdfColors.black : PdfColors.white))),
                        if (showTax && !includeCst)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Tax %', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.white))),
                        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Total', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: includeCst ? PdfColors.black : PdfColors.white))),
                        if (includeCst)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Margin', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.green900))),
                      ],
                    ),
                    // Items & Section Title Rows
                    ...quotation.items.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final item = entry.value;

                      if (item.isSectionTitle) {
                        final titleText = item.title.isNotEmpty ? item.title : item.description;
                        final emptyCount = colWidths.length - 2;
                        return pw.TableRow(
                          decoration: const pw.BoxDecoration(color: PdfColors.amber50),
                          children: [
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(5),
                              child: pw.Center(
                                child: pw.Container(
                                  width: 4,
                                  height: 4,
                                  decoration: const pw.BoxDecoration(color: PdfColors.amber900, shape: pw.BoxShape.circle),
                                ),
                              ),
                            ),
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(5),
                              child: pw.Text(
                                titleText.toUpperCase(),
                                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.amber900),
                              ),
                            ),
                            for (int k = 0; k < emptyCount; k++)
                              pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text('')),
                          ],
                        );
                      }

                      final costSum = item.costPrice * item.quantity;
                      final grossProfit = item.total - costSum;

                      return pw.TableRow(
                        children: [
                          pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text('$idx', style: const pw.TextStyle(fontSize: 8))),
                          if (hasItemCode)
                            pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text(item.itemCode.isNotEmpty ? item.itemCode : '-', style: const pw.TextStyle(fontSize: 8))),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(5),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  item.description,
                                  style: pw.TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                if (item.itemDescription.isNotEmpty)
                                  pw.Padding(
                                    padding: const pw.EdgeInsets.only(top: 1.5),
                                    child: pw.Text(
                                      item.itemDescription,
                                      style: const pw.TextStyle(fontSize: 7.0, color: PdfColors.grey600),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          for (final col in customCols)
                            pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text(item.customFields[col] ?? '-', style: const pw.TextStyle(fontSize: 8))),
                          if (showQty)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(item.quantity.toStringAsFixed(item.quantity.truncateToDouble() == item.quantity ? 0 : 2), textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8))),
                          if (includeCst) ...[
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(item.costPrice.toStringAsFixed(2), textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey800))),
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(costSum.toStringAsFixed(2), textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey800))),
                          ],
                          if (showPrice)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('$curr ${item.unitPrice.toStringAsFixed(2)}', textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8))),
                          if (showTax && !includeCst)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('${item.taxPercent}%', textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8))),
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('$curr ${item.total.toStringAsFixed(2)}', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold))),
                          if (includeCst)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(grossProfit.toStringAsFixed(2), textAlign: pw.TextAlign.left, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: grossProfit >= 0 ? PdfColors.green800 : PdfColors.red800))),
                        ],
                      );
                    }),
                  ],
                );
              }(),
              pw.SizedBox(height: 16),

              // Totals Block
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Terms / Notes
                  pw.Expanded(
                    flex: 6,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (quotation.notes.isNotEmpty) ...[
                          pw.Text('Notes:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                          pw.Text(quotation.notes, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                          pw.SizedBox(height: 8),
                        ],
                        if (quotation.termsAndConditions.isNotEmpty) ...[
                          pw.Text('Terms & Conditions:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                          pw.Text(quotation.termsAndConditions, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                        ],
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 24),
                  // Calculation
                  pw.Expanded(
                    flex: 4,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey100,
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Column(
                        children: [
                          _buildPdfAmountRow('Subtotal', '$curr ${quotation.subtotal.toStringAsFixed(2)}'),
                          if (includeCst) ...[
                            _buildPdfAmountRow('Total Cost (CST Sum)', '$curr ${quotation.totalCost.toStringAsFixed(2)}', textColor: PdfColors.amber900),
                            _buildPdfAmountRow(
                              'Gross Profit',
                              '$curr ${quotation.grossMargin.toStringAsFixed(2)} (${quotation.subtotal > 0 ? ((quotation.grossMargin / quotation.subtotal) * 100).toStringAsFixed(1) : 0}%)',
                              textColor: PdfColors.green800,
                              isBold: true,
                            ),
                          ],
                          if (quotation.discountAmount > 0)
                            _buildPdfAmountRow('Discount', '-$curr ${quotation.discountAmount.toStringAsFixed(2)}', textColor: PdfColors.red700),
                          if (quotation.taxAmount > 0)
                            _buildPdfAmountRow('Tax / GST', '$curr ${quotation.taxAmount.toStringAsFixed(2)}'),
                          pw.Divider(color: PdfColors.grey400, thickness: 0.5, height: 12),
                          _buildPdfAmountRow(
                            'Grand Total',
                            '$curr ${quotation.grandTotal.toStringAsFixed(2)}',
                            isBold: true,
                            fontSize: 12,
                            textColor: tplColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (tpl.bankDetailsText.isNotEmpty) ...[
                pw.SizedBox(height: 12),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey50,
                    border: pw.Border.all(color: tplColor, width: 0.7),
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('BANK / PAYMENT DETAILS', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: tplColor)),
                      pw.SizedBox(height: 3),
                      pw.Text(tpl.bankDetailsText, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800)),
                    ],
                  ),
                ),
              ],
              if (hasPageBorder)
                pw.Container(
                  margin: const pw.EdgeInsets.only(top: 8),
                  height: 2,
                  color: tplAccent,
                ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  /// Removes Terms & Conditions lines/elements from canvas templates for invoices
  /// while preserving unrelated placeholders (e.g. {{bank_details}}).
  static List<CanvasElement> _stripTermsElementsForInvoice(List<CanvasElement> elements) {
    final result = <CanvasElement>[];
    for (final el in elements) {
      if (el.type != 'text') {
        result.add(el);
        continue;
      }
      final idLower = el.id.toLowerCase();
      final textLower = el.text.toLowerCase();
      if (idLower.contains('terms') && !textLower.contains('{{bank_details}}')) {
        continue;
      }
      final keptLines = el.text.split('\n').where((line) {
        final t = line.trim().toLowerCase();
        if (t.contains('{{terms}}')) return false;
        if (t == 'terms & conditions' ||
            t == 'terms & conditions:' ||
            t == 'terms and conditions' ||
            t == 'terms and conditions:' ||
            t == 'terms:' ||
            t == 'terms') {
          return false;
        }
        return true;
      }).toList();
      final cleaned = keptLines.join('\n').trim();
      if (cleaned.isEmpty) continue;
      result.add(el.copyWith(text: cleaned));
    }
    return result;
  }

  static Future<Uint8List> generateInvoicePdf(
    InvoiceModel invoice, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
  }) async {
    final theme = await _loadUnicodeTheme();
    final pdf = pw.Document(theme: theme);
    final curr = invoice.currency.isNotEmpty ? invoice.currency : 'INR';
    final tpl = TemplateLayoutConfig.fromJson(invoice.templateSnapshot, docType: 'INVOICE');
    final logoImage = await _resolveLogo(tpl.logoOverride.trim().isNotEmpty ? tpl.logoOverride : companyLogo);
    final tplColor = _pdfColorFromHex(tpl.primaryColorHex, PdfColors.indigo800);
    final borderRadius = tpl.borderStyle == 'rounded' ? 10.0 : 4.0;

    if (tpl.useCanvasMode && tpl.canvasElements.isNotEmpty) {
      final tags = <String, String>{
        'doc_number': invoice.invoiceNumber,
        'date': invoice.date,
        'client_po': invoice.clientCode,
        'incoterms': invoice.incoterms,
        'currency': curr,
        'delivery_address': invoice.location,
        'company_trn': companyGstin ?? '',
        'customer_name': invoice.customerName,
        'customer_address': invoice.customerAddress,
        'contact_person': invoice.contactPerson,
        'customer_phone': invoice.customerPhone,
        'customer_trn': invoice.crNumber,
        'subtotal': invoice.subtotal.toStringAsFixed(2),
        'tax_amount': invoice.taxAmount.toStringAsFixed(2),
        'discount': invoice.discountAmount.toStringAsFixed(2),
        'extra_charge': '0.00',
        'grand_total': invoice.grandTotal.toStringAsFixed(2),
        'amount_in_words': invoice.amountInWordsEn.isNotEmpty
            ? invoice.amountInWordsEn
            : amountToWordsEn(invoice.grandTotal, curr),
        'vat_in_words': invoice.taxAmount > 0 ? amountToWordsEn(invoice.taxAmount, curr) : '',
        'bank_details': tpl.bankDetailsText,
        'terms': invoice.termsAndConditions.isNotEmpty
            ? invoice.termsAndConditions
            : tpl.termsAndConditions,
        'branch_name': companyName,
        'branch_address': companyAddress ?? '',
        'branch_email': companyEmail ?? '',
        'branch_phone': companyPhone ?? '',
        'sales_rep_name': invoice.salesRepName.isNotEmpty ? invoice.salesRepName : invoice.createdByName,
        'sales_rep_phone': invoice.createdByPhone.isNotEmpty ? invoice.createdByPhone : (companyPhone ?? ''),
      };
      final effectiveInvoiceTerms = invoice.termsAndConditions.isNotEmpty
          ? invoice.termsAndConditions
          : tpl.termsAndConditions;
      final List<CanvasElement> canvasEls;
      if (effectiveInvoiceTerms.isNotEmpty) {
        final hasTermsPlaceholder = tpl.canvasElements.any(
          (el) => el.type == 'text' && el.text.toLowerCase().contains('{{terms}}'),
        );
        if (hasTermsPlaceholder) {
          // Keep only the first {{terms}} element to prevent duplicate rendering
          bool keptOneTerms = false;
          canvasEls = tpl.canvasElements.where((el) {
            if (el.type == 'text' && el.text.toLowerCase().contains('{{terms}}')) {
              if (keptOneTerms) return false;
              keptOneTerms = true;
            }
            return true;
          }).toList();
        } else {
          // Strip any hardcoded terms block before appending auto_terms so terms never render twice
          final cleanedBase = _stripTermsElementsForInvoice(tpl.canvasElements);
          final alreadyHasHeading = effectiveInvoiceTerms.trim().toLowerCase().startsWith('terms');
          canvasEls = [
            ...cleanedBase,
            CanvasElement(
              id: 'auto_terms',
              type: 'text',
              x: 32,
              y: 665,
              w: 531,
              h: 95,
              text: alreadyHasHeading ? '{{terms}}' : 'TERMS & CONDITIONS\n{{terms}}',
              fontSize: 8.5,
              colorHex: '#334155',
            ),
          ];
        }
      } else {
        canvasEls = _stripTermsElementsForInvoice(tpl.canvasElements);
      }
      pdf.addPage(_buildCanvaPdfPage(
        elements: canvasEls,
        tags: tags,
        items: invoice.items,
        branchLogo: logoImage,
        customColumns: invoice.customColumns,
        showQty: invoice.showQty,
        showPrice: invoice.showPrice,
        showTax: invoice.showTax,
      ));
      return pdf.save();
    }

    final isPaid = invoice.paymentStatus == 'PAID';
    final isPartial = invoice.paymentStatus == 'PARTIAL';
    final statusColor = isPaid
        ? PdfColors.green800
        : isPartial
            ? PdfColors.orange800
            : PdfColors.red800;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (pw.Context context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Thank you for your payment! This is an official system generated tax invoice.',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
              ),
            ],
          ),
        ),
        build: (pw.Context context) {
          return [
              // Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (logoImage != null) ...[
                          pw.Container(
                            width: 52,
                            height: 52,
                            margin: const pw.EdgeInsets.only(right: 12),
                            decoration: pw.BoxDecoration(
                              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                              border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                            ),
                            child: pw.ClipRRect(
                              horizontalRadius: 8,
                              verticalRadius: 8,
                              child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                            ),
                          ),
                        ],
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                companyName,
                                style: pw.TextStyle(
                                  fontSize: 18,
                                  fontWeight: pw.FontWeight.bold,
                                  color: tplColor,
                                ),
                              ),
                              if (companyGstin != null && companyGstin.isNotEmpty) ...[
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  '${curr == 'INR' ? 'GSTIN' : 'TRN / Tax ID'}: $companyGstin',
                                  style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo800),
                                ),
                              ],
                              if (companyAddress != null && companyAddress.isNotEmpty) ...[
                                pw.SizedBox(height: 2),
                                pw.Text(companyAddress, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                              ],
                              pw.SizedBox(height: 2),
                              pw.Row(
                                children: [
                                  if (companyPhone != null && companyPhone.isNotEmpty)
                                    pw.Text('Phone: $companyPhone   ', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                  if (companyEmail != null && companyEmail.isNotEmpty)
                                    pw.Text('Email: $companyEmail', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                ],
                              ),
                              if (companyWebsite != null && companyWebsite.isNotEmpty) ...[
                                pw.SizedBox(height: 1),
                                pw.Text(companyWebsite, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.indigo700)),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 16),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: pw.BoxDecoration(
                          color: invoice.templateSnapshot.isNotEmpty ? tplColor : (isPaid ? PdfColors.green50 : PdfColors.amber50),
                          borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
                          border: pw.Border.all(color: invoice.templateSnapshot.isNotEmpty ? tplColor : statusColor),
                        ),
                        child: pw.Text(
                          tpl.titleOverride.isNotEmpty ? tpl.titleOverride.toUpperCase() : 'TAX INVOICE (FIXED PRICE BILL)',
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                            color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : statusColor,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text('Invoice #: ${invoice.invoiceNumber}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                      pw.Text('Date: ${invoice.date}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      if (invoice.dueDate != null && invoice.dueDate!.isNotEmpty)
                        pw.Text('Due Date: ${invoice.dueDate}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      if (invoice.quotationNumber.isNotEmpty)
                        pw.Text('Ref Quote: ${invoice.quotationNumber}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                    ],
                  ),
                ],
              ),
              pw.Divider(color: tplColor, thickness: 1.5, height: 22),

              // Customer Info & Status
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('BILLED TO:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey600)),
                      pw.SizedBox(height: 4),
                      pw.Text(invoice.customerName, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                      if (invoice.customerPhone.isNotEmpty)
                        pw.Text('Phone: ${invoice.customerPhone}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                      if (invoice.customerEmail.isNotEmpty)
                        pw.Text('Email: ${invoice.customerEmail}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                      if (invoice.customerAddress.isNotEmpty)
                        pw.Text(invoice.customerAddress, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      if (invoice.crNumber.isNotEmpty)
                        pw.Text('TRN / GSTIN: ${invoice.crNumber}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                      if (tpl.filledFields.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        ...tpl.filledFields.entries.map((e) => pw.Text(
                              '${e.key}: ${e.value}',
                              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: tplColor),
                            )),
                      ],
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('PAYMENT STATUS:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey600)),
                      pw.SizedBox(height: 4),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: pw.BoxDecoration(
                          color: isPaid ? PdfColors.green100 : PdfColors.amber100,
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                        ),
                        child: pw.Text(
                          invoice.paymentStatus,
                          style: pw.TextStyle(
                            fontSize: 11,
                            fontWeight: pw.FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ),
                      if (invoice.paymentMode.isNotEmpty)
                        pw.Text('Mode: ${invoice.paymentMode}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
                      if (invoice.paymentReference.isNotEmpty)
                        pw.Text('Ref: ${invoice.paymentReference}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 20),

              // Line Items Table with Custom Columns & Section Titles
              () {
                final customCols = invoice.customColumns;
                final showQty = invoice.showQty;
                final showPrice = invoice.showPrice;
                final showTax = invoice.showTax;

                final hasItemCode = invoice.items.any((i) => i.itemCode.trim().isNotEmpty);
                final Map<int, pw.TableColumnWidth> colWidths = {
                  0: const pw.FixedColumnWidth(32),
                };
                int cIdx = 1;
                if (hasItemCode) colWidths[cIdx++] = const pw.FixedColumnWidth(50); // Item Code
                colWidths[cIdx++] = const pw.FlexColumnWidth(3.0);
                for (int i = 0; i < customCols.length; i++) {
                  colWidths[cIdx++] = const pw.FlexColumnWidth(1.2);
                }
                if (showQty) colWidths[cIdx++] = const pw.FixedColumnWidth(34);
                if (showPrice) colWidths[cIdx++] = const pw.FixedColumnWidth(60);
                if (showTax) colWidths[cIdx++] = const pw.FixedColumnWidth(40);
                colWidths[cIdx++] = const pw.FixedColumnWidth(68);

                return pw.Table(
                  border: pw.TableBorder(
                    horizontalInside: const pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                    bottom: const pw.BorderSide(color: PdfColors.grey300, width: 1),
                  ),
                  columnWidths: colWidths,
                  children: [
                    pw.TableRow(
                      repeat: true,
                      decoration: pw.BoxDecoration(color: invoice.templateSnapshot.isNotEmpty ? tplColor : PdfColors.indigo50),
                      children: [
                        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('SL No', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                        if (hasItemCode)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Item Code', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Item Description', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                        for (final col in customCols)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(col, textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                        if (showQty)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Qty', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                        if (showPrice)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Rate', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                        if (showTax)
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Tax %', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                        pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('Total', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: invoice.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.black))),
                      ],
                    ),
                    ...invoice.items.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final item = entry.value;

                      if (item.isSectionTitle) {
                        final titleText = item.title.isNotEmpty ? item.title : item.description;
                        final emptyCount = colWidths.length - 2;
                        return pw.TableRow(
                          decoration: const pw.BoxDecoration(color: PdfColors.amber50),
                          children: [
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(5),
                              child: pw.Center(
                                child: pw.Container(
                                  width: 4,
                                  height: 4,
                                  decoration: const pw.BoxDecoration(color: PdfColors.amber900, shape: pw.BoxShape.circle),
                                ),
                              ),
                            ),
                            pw.Padding(
                              padding: const pw.EdgeInsets.all(5),
                              child: pw.Text(
                                titleText.toUpperCase(),
                                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.amber900),
                              ),
                            ),
                            for (int k = 0; k < emptyCount; k++)
                              pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text('')),
                          ],
                        );
                      }

                      return pw.TableRow(
                        children: [
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('$idx', textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8.5))),
                          if (hasItemCode)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(item.itemCode.isNotEmpty ? item.itemCode : '-', textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8.5))),
                          pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  item.description,
                                  style: pw.TextStyle(
                                    fontSize: 9,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                if (item.itemDescription.isNotEmpty)
                                  pw.Padding(
                                    padding: const pw.EdgeInsets.only(top: 1.5),
                                    child: pw.Text(
                                      item.itemDescription,
                                      style: const pw.TextStyle(fontSize: 7.0, color: PdfColors.grey600),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          for (final col in customCols)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(item.customFields[col] ?? '-', textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8.5))),
                          if (showQty)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text(item.quantity.toStringAsFixed(item.quantity.truncateToDouble() == item.quantity ? 0 : 2), textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8.5))),
                          if (showPrice)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('$curr ${item.unitPrice.toStringAsFixed(2)}', textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8.5))),
                          if (showTax)
                            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('${item.taxPercent}%', textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 8.5))),
                          pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6), child: pw.Text('$curr ${item.total.toStringAsFixed(2)}', textAlign: pw.TextAlign.left, style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold))),
                        ],
                      );
                    }),
                  ],
                );
              }(),
              pw.SizedBox(height: 16),

              // Totals & Payment Balance
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    flex: 6,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (invoice.paymentNotes.isNotEmpty) ...[
                          pw.Text('Payment History / Notes:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                          pw.Text(invoice.paymentNotes, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                          pw.SizedBox(height: 8),
                        ],
                        if ((invoice.termsAndConditions.isNotEmpty ? invoice.termsAndConditions : tpl.termsAndConditions).isNotEmpty) ...[
                          pw.Text('Terms & Conditions:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                          pw.Text(
                            invoice.termsAndConditions.isNotEmpty ? invoice.termsAndConditions : tpl.termsAndConditions,
                            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                          ),
                        ],
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 24),
                  pw.Expanded(
                    flex: 4,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey100,
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Column(
                        children: [
                          _buildPdfAmountRow('Fixed Subtotal', '$curr ${invoice.subtotal.toStringAsFixed(2)}'),
                          if (invoice.discountAmount > 0)
                            _buildPdfAmountRow('Discount', '-$curr ${invoice.discountAmount.toStringAsFixed(2)}', textColor: PdfColors.red700),
                          if (invoice.taxAmount > 0)
                            _buildPdfAmountRow('Tax / GST', '$curr ${invoice.taxAmount.toStringAsFixed(2)}'),
                          pw.Divider(color: PdfColors.grey400, thickness: 0.5, height: 10),
                          _buildPdfAmountRow(
                            'Grand Total',
                            '$curr ${invoice.grandTotal.toStringAsFixed(2)}',
                            isBold: true,
                            fontSize: 11,
                            textColor: invoice.templateSnapshot.isNotEmpty ? tplColor : PdfColors.indigo900,
                          ),
                          _buildPdfAmountRow(
                            'Amount Paid',
                            '$curr ${invoice.amountPaid.toStringAsFixed(2)}',
                            fontSize: 10,
                            textColor: PdfColors.green800,
                          ),
                          pw.Divider(color: PdfColors.grey400, thickness: 0.5, height: 10),
                          _buildPdfAmountRow(
                            'Balance Due',
                            '$curr ${invoice.balanceDue.toStringAsFixed(2)}',
                            isBold: true,
                            fontSize: 12,
                            textColor: invoice.balanceDue > 0 ? PdfColors.red800 : PdfColors.green800,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (tpl.bankDetailsText.isNotEmpty) ...[
                pw.SizedBox(height: 12),
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey50,
                    border: pw.Border.all(color: tplColor, width: 0.7),
                    borderRadius: pw.BorderRadius.all(pw.Radius.circular(borderRadius)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('BANK / PAYMENT DETAILS', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: tplColor)),
                      pw.SizedBox(height: 3),
                      pw.Text(tpl.bankDetailsText, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800)),
                    ],
                  ),
                ),
              ],
              if (invoice.templateSnapshot.isNotEmpty && tpl.borderStyle != 'none')
                pw.Container(
                  margin: const pw.EdgeInsets.only(top: 8),
                  height: 2,
                  color: tplColor,
                ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildPdfAmountRow(
    String label,
    String value, {
    bool isBold = false,
    double fontSize = 9,
    PdfColor? textColor,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: textColor ?? PdfColors.grey800,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: textColor ?? PdfColors.grey900,
            ),
          ),
        ],
      ),
    );
  }

  /// Print or preview quotation
  static Future<void> printQuotation(
    QuotationModel quotation, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
    bool includeCst = false,
  }) async {
    await Printing.layoutPdf(
      onLayout: (format) async => await generateQuotationPdf(
        quotation,
        companyName: companyName,
        companyPhone: companyPhone,
        companyEmail: companyEmail,
        companyAddress: companyAddress,
        companyGstin: companyGstin,
        companyWebsite: companyWebsite,
        companyLogo: companyLogo,
        includeCst: includeCst,
      ),
      name: '${quotation.quotationNumber}${includeCst ? '_INTERNAL_CST' : ''}.pdf',
    );
  }

  /// Share quotation PDF file
  static Future<void> shareQuotationPdf(
    QuotationModel quotation, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
    bool includeCst = false,
  }) async {
    final bytes = await generateQuotationPdf(
      quotation,
      companyName: companyName,
      companyPhone: companyPhone,
      companyEmail: companyEmail,
      companyAddress: companyAddress,
      companyGstin: companyGstin,
      companyWebsite: companyWebsite,
      companyLogo: companyLogo,
      includeCst: includeCst,
    );
    await Printing.sharePdf(bytes: bytes, filename: '${quotation.quotationNumber}${includeCst ? '_INTERNAL_CST' : ''}.pdf');
  }

  /// Print or preview invoice
  static Future<void> printInvoice(
    InvoiceModel invoice, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
  }) async {
    await Printing.layoutPdf(
      onLayout: (format) async => await generateInvoicePdf(
        invoice,
        companyName: companyName,
        companyPhone: companyPhone,
        companyEmail: companyEmail,
        companyAddress: companyAddress,
        companyGstin: companyGstin,
        companyWebsite: companyWebsite,
        companyLogo: companyLogo,
      ),
      name: '${invoice.invoiceNumber}.pdf',
    );
  }

  /// Share invoice PDF file
  static Future<void> shareInvoicePdf(
    InvoiceModel invoice, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
  }) async {
    final bytes = await generateInvoicePdf(
      invoice,
      companyName: companyName,
      companyPhone: companyPhone,
      companyEmail: companyEmail,
      companyAddress: companyAddress,
      companyGstin: companyGstin,
      companyWebsite: companyWebsite,
      companyLogo: companyLogo,
    );
    await Printing.sharePdf(bytes: bytes, filename: '${invoice.invoiceNumber}.pdf');
  }

  static DateTime? _lastWhatsAppLaunchAt;

  static Future<bool> _launchWhatsAppDirect(String phoneToUse, String message) async {
    final now = DateTime.now();
    if (_lastWhatsAppLaunchAt != null &&
        now.difference(_lastWhatsAppLaunchAt!).inMilliseconds < 3000) {
      return false;
    }
    _lastWhatsAppLaunchAt = now;

    // Use api.whatsapp.com/send directly (avoids wa.me redirect hop that causes
    // WhatsApp Web/Desktop to append the pre-filled text twice).
    final query = phoneToUse.isNotEmpty
        ? 'phone=$phoneToUse&text=${Uri.encodeComponent(message)}'
        : 'text=${Uri.encodeComponent(message)}';
    final uri = Uri.parse('https://api.whatsapp.com/send?$query');

    return launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: kIsWeb ? '_blank' : null,
    );
  }

  /// Launch WhatsApp with pre-filled message for Quotation
  static Future<bool> shareQuotationToWhatsApp(
    QuotationModel quotation, {
    String companyName = 'Total Desk',
    String defaultCountryCode = '+91',
  }) async {
    final cleanPhone = quotation.customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final dialPrefix = defaultCountryCode.replaceAll(RegExp(r'[^0-9]'), '');
    final phoneToUse = cleanPhone.length <= 10 && dialPrefix.isNotEmpty && !cleanPhone.startsWith(dialPrefix)
        ? '$dialPrefix$cleanPhone'
        : cleanPhone;

    final currSym = PlanModel.getSymbolForCurrency(quotation.currency);
    final validItems = quotation.items
        .where((i) => i.description.trim().isNotEmpty || i.total > 0)
        .toList();
    final itemsSummary = validItems.map((i) {
      final qtyStr = i.quantity == i.quantity.roundToDouble()
          ? i.quantity.toInt().toString()
          : i.quantity.toString();
      return '• ${i.description.trim()} (x$qtyStr): $currSym ${i.total.toStringAsFixed(2)}';
    }).join('\n');

    final lines = <String>[
      'Hello ${quotation.customerName},',
      '',
      'Greetings from *$companyName*!',
      '',
      'We are pleased to share your Sales Quotation *${quotation.quotationNumber}* dated ${quotation.date}:',
      if (itemsSummary.isNotEmpty) ...[
        '',
        '*Items / Services:*',
        itemsSummary,
      ],
      '',
      '*Subtotal:* $currSym ${quotation.subtotal.toStringAsFixed(2)}',
      if (quotation.discountAmount > 0)
        '*Discount:* -$currSym ${quotation.discountAmount.toStringAsFixed(2)}',
      if (quotation.taxAmount > 0)
        '*Tax / GST:* $currSym ${quotation.taxAmount.toStringAsFixed(2)}',
      '*Total Amount:* $currSym ${quotation.grandTotal.toStringAsFixed(2)}',
      if (quotation.validUntil != null && quotation.validUntil!.trim().isNotEmpty) ...[
        '',
        'Valid until: ${quotation.validUntil}',
      ],
      '',
      'Please let us know if you have any questions or would like to proceed.',
      '',
      'Thank you!',
    ];
    final message = lines.join('\n');

    return _launchWhatsAppDirect(phoneToUse, message);
  }

  /// Launch WhatsApp with pre-filled message for Invoice / Bill
  static Future<bool> shareInvoiceToWhatsApp(
    InvoiceModel invoice, {
    String companyName = 'Total Desk',
    String defaultCountryCode = '+91',
  }) async {
    final cleanPhone = invoice.customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final dialPrefix = defaultCountryCode.replaceAll(RegExp(r'[^0-9]'), '');
    final phoneToUse = cleanPhone.length <= 10 && dialPrefix.isNotEmpty && !cleanPhone.startsWith(dialPrefix)
        ? '$dialPrefix$cleanPhone'
        : cleanPhone;

    final currSym = PlanModel.getSymbolForCurrency(invoice.currency);
    final isPaid = invoice.paymentStatus == 'PAID';

    final message = '''Hello ${invoice.customerName},

Thank you for choosing *$companyName*!

Here are the details of your Fixed Price Bill / Tax Invoice *${invoice.invoiceNumber}*:

*Fixed Total Amount:* $currSym ${invoice.grandTotal.toStringAsFixed(2)} (Fixed Price)
*Amount Paid:* $currSym ${invoice.amountPaid.toStringAsFixed(2)}
*Balance Due:* $currSym ${invoice.balanceDue.toStringAsFixed(2)}
*Status:* ${invoice.paymentStatus} ${isPaid ? '✅' : '⏳'}
${invoice.paymentMode.isNotEmpty ? '*Payment Mode:* ${invoice.paymentMode}\n' : ''}${invoice.paymentReference.isNotEmpty ? '*Ref / Txn ID:* ${invoice.paymentReference}\n' : ''}
${invoice.balanceDue > 0 ? 'Please complete the remaining balance at your earliest convenience.\n' : 'We have received your payment in full. Thank you!\n'}
For any support, feel free to reply directly to this message.''';

    return _launchWhatsAppDirect(phoneToUse, message);
  }

  /// Generate luxury bilingual Receipt Voucher PDF (سند قبض)
  static Future<Uint8List> generateReceiptVoucherPdf(
    ReceiptVoucherModel voucher, {
    String companyName = 'Nine Stars Perfumes Trading L L C SP',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
  }) async {
    final theme = await _loadUnicodeTheme();
    final pdf = pw.Document(theme: theme);
    final curr = voucher.currency.isNotEmpty ? voucher.currency : 'INR';
    final tpl = TemplateLayoutConfig.fromJson(voucher.templateSnapshot, docType: 'RECEIPT');
    final logoImage = await _resolveLogo(tpl.logoOverride.trim().isNotEmpty ? tpl.logoOverride : companyLogo);
    final tplColor = _pdfColorFromHex(tpl.primaryColorHex, PdfColors.blue900);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // Main Outer Box with security border
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: tplColor, width: tpl.borderStyle == 'double' ? 2.5 : 1.5),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Stack(
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                      children: [
                        // Header Row: Logo, Company info, Title & Number
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            if (logoImage != null)
                              pw.Container(
                                width: 60,
                                height: 60,
                                margin: const pw.EdgeInsets.only(right: 12),
                                child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                              ),
                            pw.Expanded(
                              child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text(
                                    companyName.toUpperCase(),
                                    style: pw.TextStyle(
                                      fontSize: 15,
                                      fontWeight: pw.FontWeight.bold,
                                      color: tplColor,
                                    ),
                                  ),
                                  if (companyAddress != null && companyAddress.isNotEmpty)
                                    pw.Text(companyAddress, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                  pw.Row(
                                    children: [
                                      if (companyPhone != null && companyPhone.isNotEmpty)
                                        pw.Text('Mob: $companyPhone   ', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                      if (companyEmail != null && companyEmail.isNotEmpty)
                                        pw.Text('Email: $companyEmail', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                    ],
                                  ),
                                  if (companyGstin != null && companyGstin.isNotEmpty)
                                    pw.Text('CR / Reg: $companyGstin', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                ],
                              ),
                            ),
                            pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.end,
                              children: [
                                pw.Container(
                                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: pw.BoxDecoration(
                                    color: voucher.templateSnapshot.isNotEmpty ? tplColor : PdfColors.blue50,
                                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                                    border: pw.Border.all(color: tplColor, width: 1),
                                  ),
                                  child: pw.Text(
                                    tpl.titleOverride.isNotEmpty ? tpl.titleOverride.toUpperCase() : 'RECEIPT VOUCHER',
                                    style: pw.TextStyle(
                                      fontSize: 10,
                                      fontWeight: pw.FontWeight.bold,
                                      color: voucher.templateSnapshot.isNotEmpty ? PdfColors.white : PdfColors.blue900,
                                    ),
                                  ),
                                ),
                                pw.SizedBox(height: 4),
                                pw.Text('NO. ${voucher.voucherNumber}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.red800)),
                                pw.Text('Date: ${voucher.date}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey800)),
                              ],
                            ),
                          ],
                        ),
                        pw.Divider(color: tplColor, thickness: 1, height: 16),

                        // Amount Box
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: pw.BoxDecoration(
                                border: pw.Border.all(color: PdfColors.blue900, width: 1.5),
                                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                                color: PdfColors.blue50,
                              ),
                              child: pw.Row(
                                children: [
                                  pw.Text('$curr  ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: PdfColors.blue900)),
                                  pw.Text(
                                    '# ${voucher.amount.toStringAsFixed(2)} #',
                                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13, color: PdfColors.blue900),
                                  ),
                                ],
                              ),
                            ),
                            if (voucher.invoiceNumber.isNotEmpty)
                              pw.Text('Invoice Ref: ${voucher.invoiceNumber}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                          ],
                        ),
                        pw.SizedBox(height: 12),

                        // Received From Line
                        pw.Row(
                          children: [
                            pw.Text('Received From Mr./M/s.: ', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                            pw.Expanded(
                              child: pw.Container(
                                padding: const pw.EdgeInsets.only(bottom: 2),
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.8)),
                                ),
                                child: pw.Text(
                                  voucher.customerName,
                                  style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
                                ),
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 10),

                        // The Sum of Line (English Only)
                        pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text('The sum of: ', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                            pw.Expanded(
                              child: pw.Container(
                                width: double.infinity,
                                padding: const pw.EdgeInsets.only(bottom: 2),
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.8)),
                                ),
                                child: pw.Text(
                                  voucher.amountInWordsEn.isNotEmpty ? voucher.amountInWordsEn : '${voucher.amount.toStringAsFixed(2)} $curr Only',
                                  style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey900),
                                ),
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 10),

                        // Payment Method Details Line
                        pw.Row(
                          children: [
                            pw.Text('By: ', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                            pw.Expanded(
                              flex: 3,
                              child: pw.Container(
                                padding: const pw.EdgeInsets.only(bottom: 2),
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.8)),
                                ),
                                child: pw.Text(
                                  voucher.paymentMethod + (voucher.chequeNumber.isNotEmpty ? ' #${voucher.chequeNumber}' : ''),
                                  style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey900),
                                ),
                              ),
                            ),
                            pw.SizedBox(width: 8),
                            pw.Text('Bank: ', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                            pw.Expanded(
                              flex: 3,
                              child: pw.Container(
                                padding: const pw.EdgeInsets.only(bottom: 2),
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.8)),
                                ),
                                child: pw.Text(
                                  voucher.bankName.isNotEmpty ? voucher.bankName : 'Cash / Direct',
                                  style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey900),
                                ),
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 10),

                        // Being Line
                        pw.Row(
                          children: [
                            pw.Text('Being: ', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                            pw.Expanded(
                              child: pw.Container(
                                padding: const pw.EdgeInsets.only(bottom: 2),
                                decoration: const pw.BoxDecoration(
                                  border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600, width: 0.8)),
                                ),
                                child: pw.Text(
                                  voucher.being.isNotEmpty ? voucher.being : 'Payment received with thanks',
                                  style: pw.TextStyle(fontSize: 9.5, fontStyle: pw.FontStyle.italic, color: PdfColors.grey900),
                                ),
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 12),

                        // Financial Balance Breakdown Box (Total, Received Now, Previously Paid, Balance Due)
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: pw.BoxDecoration(
                            color: PdfColors.grey100,
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                            border: pw.Border.all(color: PdfColors.grey300, width: 0.8),
                          ),
                          child: pw.Row(
                            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text('Total Amount', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
                                  pw.SizedBox(height: 2),
                                  pw.Text(
                                    '$curr ${(voucher.totalInvoiceAmount > 0 ? voucher.totalInvoiceAmount : voucher.amount).toStringAsFixed(2)}',
                                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey900),
                                  ),
                                ],
                              ),
                              pw.Container(width: 1, height: 24, color: PdfColors.grey300),
                              pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.center,
                                children: [
                                  pw.Text('Amount Received', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
                                  pw.SizedBox(height: 2),
                                  pw.Text(
                                    '$curr ${voucher.amount.toStringAsFixed(2)}',
                                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.green900),
                                  ),
                                ],
                              ),
                              pw.Container(width: 1, height: 24, color: PdfColors.grey300),
                              pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.center,
                                children: [
                                  pw.Text('Previously Paid', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
                                  pw.SizedBox(height: 2),
                                  pw.Text(
                                    '$curr ${voucher.previouslyPaid.toStringAsFixed(2)}',
                                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800),
                                  ),
                                ],
                              ),
                              pw.Container(width: 1, height: 24, color: PdfColors.grey300),
                              pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.end,
                                children: [
                                  pw.Text('Balance Due', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
                                  pw.SizedBox(height: 2),
                                  pw.Text(
                                    '$curr ${voucher.balanceDue.toStringAsFixed(2)}',
                                    style: pw.TextStyle(
                                      fontSize: 10,
                                      fontWeight: pw.FontWeight.bold,
                                      color: voucher.balanceDue > 0 ? PdfColors.red900 : PdfColors.green900,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        pw.SizedBox(height: 24),

                        // Signatures Area
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: pw.CrossAxisAlignment.end,
                          children: [
                            // Left: Receiver Sign
                            pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Container(width: 140, height: 1, color: PdfColors.grey600),
                                pw.SizedBox(height: 4),
                                pw.Text('Receiver\'s Signature', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                              ],
                            ),

                            // Right: Authorized Sign
                            pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.end,
                              children: [
                                pw.Container(width: 140, height: 1, color: PdfColors.grey600),
                                pw.SizedBox(height: 4),
                                pw.Text('Authorized Signature', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),

                    // Overlay Rubber Stamp (unclipped, template-driven position & label)
                    if (voucher.hasWatermarkStamp && tpl.stamp.enabled)
                      pw.Positioned(
                        left: voucher.templateSnapshot.isNotEmpty ? (tpl.stamp.xRatio.clamp(0.05, 0.72) * 480) : null,
                        top: voucher.templateSnapshot.isNotEmpty ? (tpl.stamp.yRatio.clamp(0.05, 0.85) * 420) : null,
                        right: voucher.templateSnapshot.isNotEmpty ? null : 70,
                        bottom: voucher.templateSnapshot.isNotEmpty ? null : 12,
                        child: pw.Transform.rotate(
                          angle: tpl.stamp.rotationDeg * 3.14159265 / 180.0,
                          child: pw.Container(
                            padding: const pw.EdgeInsets.all(2),
                            decoration: pw.BoxDecoration(
                              border: pw.Border.all(color: tplColor, width: 2),
                              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
                            ),
                            child: pw.Container(
                              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                              decoration: pw.BoxDecoration(
                                border: pw.Border.all(color: tplColor, width: 0.8),
                                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
                              ),
                              child: pw.Column(
                                mainAxisSize: pw.MainAxisSize.min,
                                children: [
                                  pw.Text(
                                    tpl.stamp.label.isNotEmpty ? tpl.stamp.label.toUpperCase() : 'RECEIVED',
                                    style: pw.TextStyle(
                                      fontSize: 16,
                                      fontWeight: pw.FontWeight.bold,
                                      color: tplColor,
                                      letterSpacing: 2,
                                    ),
                                  ),
                                  pw.SizedBox(height: 1),
                                  pw.Text(
                                    'VERIFIED PAYMENT • ${voucher.date}',
                                    style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold, color: tplColor),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Optional Proof of Delivery (POD) Section
              if (voucher.includePodSlip) ...[
                pw.SizedBox(height: 16),
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey700, width: 1),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(color: PdfColors.grey800, width: 1),
                        ),
                        child: pw.Text('PROOF OF DELIVERY', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                      ),
                      pw.SizedBox(height: 8),
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text('Date Of Delivery: ${voucher.podDeliveryDate ?? "..........................."}', style: const pw.TextStyle(fontSize: 8.5)),
                                pw.SizedBox(height: 4),
                                pw.Text('Commodity: ${voucher.podCommodity.isNotEmpty ? voucher.podCommodity : "..........................."}', style: const pw.TextStyle(fontSize: 8.5)),
                                pw.SizedBox(height: 4),
                                pw.Text('Driver Name: ${voucher.podDriverName.isNotEmpty ? voucher.podDriverName : "..........................."}', style: const pw.TextStyle(fontSize: 8.5)),
                              ],
                            ),
                          ),
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text('Receiver Name: ${voucher.podReceiverName.isNotEmpty ? voucher.podReceiverName : "..........................."}', style: const pw.TextStyle(fontSize: 8.5)),
                                pw.SizedBox(height: 4),
                                pw.Text('Receiver\'s Mob: ${voucher.podReceiverPhone.isNotEmpty ? voucher.podReceiverPhone : "..........................."}', style: const pw.TextStyle(fontSize: 8.5)),
                                pw.SizedBox(height: 4),
                                pw.Text('Receiver\'s Sign: ...........................', style: const pw.TextStyle(fontSize: 8.5)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  /// Print or preview Receipt Voucher
  static Future<void> printReceiptVoucher(
    ReceiptVoucherModel voucher, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
  }) async {
    await Printing.layoutPdf(
      onLayout: (format) async => await generateReceiptVoucherPdf(
        voucher,
        companyName: companyName,
        companyPhone: companyPhone,
        companyEmail: companyEmail,
        companyAddress: companyAddress,
        companyGstin: companyGstin,
        companyWebsite: companyWebsite,
        companyLogo: companyLogo,
      ),
      name: '${voucher.voucherNumber}.pdf',
    );
  }

  /// Share Receipt Voucher PDF file
  static Future<void> shareReceiptVoucherPdf(
    ReceiptVoucherModel voucher, {
    String companyName = 'Total Desk',
    String? companyPhone,
    String? companyEmail,
    String? companyAddress,
    String? companyGstin,
    String? companyWebsite,
    String? companyLogo,
  }) async {
    final bytes = await generateReceiptVoucherPdf(
      voucher,
      companyName: companyName,
      companyPhone: companyPhone,
      companyEmail: companyEmail,
      companyAddress: companyAddress,
      companyGstin: companyGstin,
      companyWebsite: companyWebsite,
      companyLogo: companyLogo,
    );
    await Printing.sharePdf(bytes: bytes, filename: '${voucher.voucherNumber}.pdf');
  }

  /// Launch WhatsApp with pre-filled message for Receipt Voucher
  static Future<bool> shareReceiptVoucherToWhatsApp(
    ReceiptVoucherModel voucher, {
    String companyName = 'Total Desk',
  }) async {
    final curr = voucher.currency.isNotEmpty ? voucher.currency : 'INR';
    final message = '''Official Payment Receipt Voucher - *$companyName*

Receipt Voucher: *${voucher.voucherNumber}*
Date: ${voucher.date}
Received From: *${voucher.customerName}*
Amount: *$curr ${voucher.amount.toStringAsFixed(2)}*
${voucher.amountInWordsEn.isNotEmpty ? 'Amount in Words: ${voucher.amountInWordsEn}\n' : ''}${voucher.amountInWordsAr.isNotEmpty ? 'المبلغ بالحروف: ${voucher.amountInWordsAr}\n' : ''}
Payment Mode: ${voucher.paymentMethod}
${voucher.chequeNumber.isNotEmpty ? 'Cheque No: ${voucher.chequeNumber}\n' : ''}For: ${voucher.being.isNotEmpty ? voucher.being : 'Payment received with thanks'}

Status: *VERIFIED & RECEIVED ✅*

Thank you for your business!
*$companyName*''';

    return _launchWhatsAppDirect('', message);
  }
}
