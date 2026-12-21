import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/widgets/date_range_filter_bar.dart';
import '../../core/widgets/action_loader.dart';
import '../../core/widgets/glass/glass_card.dart';
import '../../providers/auth_provider.dart';

class ReportsCenterScreen extends StatefulWidget {
  const ReportsCenterScreen({super.key});

  @override
  State<ReportsCenterScreen> createState() => _ReportsCenterScreenState();
}

class _ReportsCenterScreenState extends State<ReportsCenterScreen> {
  String? _dateFrom;
  String? _dateTo;
  bool _isLoading = false;
  String? _error;
  int _selectedTabIndex = 0;

  Map<String, dynamic> _salesData = {};
  Map<String, dynamic> _callsData = {};
  Map<String, dynamic> _leadsData = {};
  Map<String, dynamic> _attendanceData = {};

  List<String> _visibleReportTabs(BuildContext context) {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return [];
    final tabs = <String>[];
    if (user.hasPermission('reports.sales_billing')) tabs.add('sales');
    if (user.hasPermission('reports.calls_telecaller')) tabs.add('calls');
    if (user.hasPermission('reports.leads_conversion')) tabs.add('leads');
    if (user.hasPermission('reports.hr_attendance')) tabs.add('attendance');
    return tabs;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchActiveReport());
  }

  Future<void> _fetchActiveReport() async {
    final tabs = _visibleReportTabs(context);
    if (tabs.isEmpty) return;
    if (_selectedTabIndex >= tabs.length) _selectedTabIndex = 0;
    final key = tabs[_selectedTabIndex];

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final params = <String>[];
    if (_dateFrom != null) params.add('date_from=$_dateFrom');
    if (_dateTo != null) params.add('date_to=$_dateTo');
    final query = params.isNotEmpty ? '?${params.join('&')}' : '';

    try {
      final res = await ApiClient.get('/analytics/reports/$key/$query');
      if (res is Map<String, dynamic>) {
        setState(() {
          if (key == 'sales') _salesData = res;
          if (key == 'calls') _callsData = res;
          if (key == 'leads') _leadsData = res;
          if (key == 'attendance') _attendanceData = res;
        });
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportCsv(String activeKey) async {
    final rows = _getRowsFor(activeKey);
    if (rows.isEmpty) return;
    await ActionLoader.run(
      context,
      message: 'Exporting CSV Report...',
      task: () async {
        final headers = rows.first.keys.toList();
        final buf = StringBuffer();
        buf.writeln(headers.join(','));
        for (final r in rows) {
          buf.writeln(headers.map((h) => '"${(r[h] ?? '').toString().replaceAll('"', '""')}"').join(','));
        }
        await Clipboard.setData(ClipboardData(text: buf.toString()));
      },
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Report CSV copied to clipboard! Ready to paste into Excel / Sheets.'),
        backgroundColor: Color(0xFF059669),
      ),
    );
  }

  Future<void> _exportPdf(String activeKey) async {
    await ActionLoader.run(
      context,
      message: 'Generating PDF Report...',
      task: () async {
        final user = context.read<AuthProvider>().currentUser;
        final rows = _getRowsFor(activeKey);
        final doc = pw.Document();
        final title = {
          'sales': 'Sales & Billing Report',
          'calls': 'Telecaller & Call Performance Report',
          'leads': 'Lead Pipeline Report',
          'attendance': 'HR & Attendance Report',
        }[activeKey] ?? 'Report';

        final summary = (activeKey == 'sales'
                ? _salesData['summary']
                : activeKey == 'calls'
                    ? _callsData['summary']
                    : activeKey == 'leads'
                        ? _leadsData['summary']
                        : _attendanceData['summary']) as Map<String, dynamic>? ??
            {};

        final hiddenKeys = {
          'can_view_cst',
          'currency',
          'target_currency',
          'target_currency_symbol',
          'has_fx_conversion',
          'fx_breakdown',
        };
        const moneyKeys = {
          'quotation_total',
          'total_invoiced',
          'total_collected',
          'total_refunded',
          'pending_dues',
          'total_cost',
          'gross_margin',
        };
        const rowMoneyKeys = {
          'grand_total',
          'amount_paid',
          'refunded_amount',
          'balance_due',
          'converted_grand_total',
          'converted_amount_paid',
          'converted_balance_due',
          'total_cost',
          'gross_margin',
        };

        String pdfSafe(String s) => s
            .replaceAll('₹', 'INR ')
            .replaceAll('€', 'EUR ')
            .replaceAll('£', 'GBP ')
            .replaceAll('≈', '~')
            .replaceAll('•', '|')
            .replaceAll('—', '-')
            .replaceAll('–', '-');

        final targetCurr = (summary['target_currency'] ?? summary['currency'] ?? user?.companyCurrency ?? '').toString();
        final rawSym = (summary['target_currency_symbol'] ?? summary['currency'] ?? user?.companyCurrencySymbol ?? '').toString();
        final safeSym = pdfSafe(rawSym).trim();
        final symPrefix = safeSym.isEmpty ? '' : '$safeSym ';

        final kpiEntries = summary.entries.where((e) => !hiddenKeys.contains(e.key)).toList();

        final fxMap = summary['fx_breakdown'] is Map<String, dynamic>
            ? summary['fx_breakdown'] as Map<String, dynamic>
            : <String, dynamic>{};

        final fxTableRows = <List<String>>[];
        void addFxSection(String label, dynamic listVal) {
          if (listVal is List) {
            for (final item in listVal) {
              if (item is Map) {
                final cCode = (item['currency'] ?? '').toString();
                final cSym = pdfSafe((item['symbol'] ?? cCode).toString()).trim();
                final cPrefix = cSym.isEmpty ? '' : '$cSym ';
                final orig = (item['original'] as num?)?.toDouble() ?? 0.0;
                final conv = (item['converted'] as num?)?.toDouble() ?? 0.0;
                fxTableRows.add([
                  label,
                  cCode,
                  '$cPrefix${orig.toStringAsFixed(2)}',
                  '$symPrefix${conv.toStringAsFixed(2)}',
                ]);
              }
            }
          }
        }

        addFxSection('Quotations', fxMap['quotations']);
        addFxSection('Invoiced', fxMap['invoiced']);
        addFxSection('Collected', fxMap['collected']);
        addFxSection('Pending', fxMap['pending']);
        addFxSection('Total Cost', fxMap['cost']);
        addFxSection('Gross Margin', fxMap['margin']);

        final fxTextLines = <String>[
          if ((fxMap['quotations_text'] ?? '').toString().isNotEmpty) pdfSafe('Quotations: ${fxMap['quotations_text']}'),
          if ((fxMap['invoiced_text'] ?? '').toString().isNotEmpty) pdfSafe('Invoiced: ${fxMap['invoiced_text']}'),
          if ((fxMap['collected_text'] ?? '').toString().isNotEmpty) pdfSafe('Collected: ${fxMap['collected_text']}'),
          if ((fxMap['pending_text'] ?? '').toString().isNotEmpty) pdfSafe('Pending: ${fxMap['pending_text']}'),
        ];

        final now = DateTime.now();
        final generatedAt =
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
        final companyDisplayName = (user?.companyName ?? '').isNotEmpty ? user!.companyName! : 'Total Desk';
        final dateRangeText = '${_dateFrom ?? "All Time"} to ${_dateTo ?? "Present"}';

        doc.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4.landscape,
            margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 28),
            header: (ctx) => pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 12),
              padding: const pw.EdgeInsets.only(bottom: 8),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.indigo800, width: 1.5)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        companyDisplayName,
                        style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        title,
                        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey800),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Period: $dateRangeText', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                      if (targetCurr.isNotEmpty)
                        pw.Text('Report Currency: $targetCurr', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo800)),
                      pw.Text(
                        'Generated: $generatedAt by ${user?.fullName ?? "Admin"}',
                        style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            footer: (ctx) => pw.Container(
              margin: const pw.EdgeInsets.only(top: 10),
              padding: const pw.EdgeInsets.only(top: 6),
              decoration: const pw.BoxDecoration(
                border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300, width: 0.6)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    '$companyDisplayName | Confidential Business Report',
                    style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                  ),
                  pw.Text(
                    'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                    style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                  ),
                ],
              ),
            ),
            build: (ctx) {
              final List<String> headers;
              final List<String> headerLabels;
              if (activeKey == 'sales' && rows.isNotEmpty) {
                final hasCost = rows.first.containsKey('total_cost');
                headers = [
                  'number',
                  'date',
                  'customer',
                  'created_by',
                  'currency',
                  'grand_total',
                  'amount_paid',
                  'balance_due',
                  'converted_grand_total',
                  'status',
                  if (hasCost) 'total_cost',
                  if (hasCost) 'gross_margin',
                ];
                headerLabels = [
                  'Invoice #',
                  'Date',
                  'Customer',
                  'Staff',
                  'Curr',
                  'Total',
                  'Paid',
                  'Due',
                  'Conv ($targetCurr)',
                  'Status',
                  if (hasCost) 'Cost',
                  if (hasCost) 'Margin',
                ];
              } else {
                headers = rows.isNotEmpty ? rows.first.keys.toList() : <String>[];
                headerLabels = headers.map((h) => h.toUpperCase().replaceAll('_', ' ')).toList();
              }
              return [
                if (kpiEntries.isNotEmpty) ...[
                  pw.Text(
                    'EXECUTIVE SUMMARY',
                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kpiEntries.map((e) {
                      final isMoney = moneyKeys.contains(e.key);
                      final valText = isMoney && e.value is num
                          ? '$symPrefix${(e.value as num).toStringAsFixed(2)}'
                          : (e.key == 'collection_rate' ? '${e.value}%' : '${e.value}');
                      return pw.Container(
                        width: 122,
                        padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        decoration: pw.BoxDecoration(
                          color: PdfColors.grey50,
                          border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              e.key.toUpperCase().replaceAll('_', ' '),
                              style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColors.grey600),
                            ),
                            pw.SizedBox(height: 3),
                            pw.Text(
                              valText,
                              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                  pw.SizedBox(height: 12),
                ],
                if (fxTableRows.isNotEmpty) ...[
                  pw.Text(
                    'MULTI-CURRENCY & FX CONVERSION BREAKDOWN ($targetCurr)',
                    style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                  ),
                  pw.SizedBox(height: 5),
                  pw.TableHelper.fromTextArray(
                    headers: const ['Metric', 'Currency', 'Original Amount', 'Converted Amount'],
                    data: fxTableRows,
                    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8, color: PdfColors.white),
                    headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
                    cellStyle: const pw.TextStyle(fontSize: 8),
                    oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey50),
                    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                  ),
                  if (fxTextLines.isNotEmpty) ...[
                    pw.SizedBox(height: 4),
                    ...fxTextLines.map((l) => pw.Text(l, style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700))),
                  ],
                  pw.SizedBox(height: 12),
                ],
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'DETAILED RECORDS',
                      style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900),
                    ),
                    pw.Text(
                      'Total Rows: ${rows.length}',
                      style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                    ),
                  ],
                ),
                pw.SizedBox(height: 6),
                if (rows.isEmpty)
                  pw.Text('No records found for selected date range.', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))
                else
                  pw.TableHelper.fromTextArray(
                    headers: headerLabels,
                    data: rows
                        .map((r) => headers.map((h) {
                              final v = r[h];
                              if (v == null) return '';
                              if (rowMoneyKeys.contains(h) && v is num) {
                                return v.toStringAsFixed(2);
                              }
                              return pdfSafe('$v');
                            }).toList())
                        .toList(),
                    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7, color: PdfColors.white),
                    headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo900),
                    cellStyle: const pw.TextStyle(fontSize: 7),
                    oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey50),
                    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3.5, vertical: 3.5),
                    border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
                  ),
              ];
            },
          ),
        );
        await Printing.layoutPdf(onLayout: (_) async => doc.save(), name: '${activeKey}_report.pdf');
      },
    );
  }

  List<Map<String, dynamic>> _getRowsFor(String key) {
    if (key == 'sales') return ((_salesData['rows'] as List?) ?? []).whereType<Map<String, dynamic>>().toList();
    if (key == 'calls') return ((_callsData['rows'] as List?) ?? []).whereType<Map<String, dynamic>>().toList();
    if (key == 'leads') return ((_leadsData['by_status'] as List?) ?? []).whereType<Map<String, dynamic>>().toList();
    if (key == 'attendance') return ((_attendanceData['rows'] as List?) ?? []).whereType<Map<String, dynamic>>().toList();
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final tabs = _visibleReportTabs(context);
    final canExport = user?.hasPermission('reports.export') ?? false;

    if (tabs.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Text('You do not have permission to view reports.', style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B))),
        ),
      );
    }
    if (_selectedTabIndex >= tabs.length) _selectedTabIndex = 0;
    final activeKey = tabs[_selectedTabIndex];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reports & Analytics Center', style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A))),
                    Text('Date-filtered operational insights across Sales, Calls, Leads & Attendance', style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
                  ],
                ),
                if (canExport)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _exportCsv(activeKey),
                        icon: const Icon(Icons.table_view_rounded, size: 16),
                        label: const Text('Copy CSV'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E3A8A), foregroundColor: Colors.white),
                        onPressed: () => _exportPdf(activeKey),
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                        label: const Text('Export PDF'),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 14),
            GlassCard(
              padding: const EdgeInsets.all(14),
              borderRadius: BorderRadius.circular(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DateRangeFilterBar(
                    onChanged: (from, to) {
                      _dateFrom = from;
                      _dateTo = to;
                      _fetchActiveReport();
                    },
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: tabs.asMap().entries.map((e) {
                      final selected = e.key == _selectedTabIndex;
                      final label = {
                        'sales': 'Sales & Billing',
                        'calls': 'Calls & Telecallers',
                        'leads': 'Lead Pipeline',
                        'attendance': 'HR & Attendance',
                      }[e.value]!;
                      return ChoiceChip(
                        selected: selected,
                        label: Text(
                          label,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? const Color(0xFF1D4ED8) : const Color(0xFF334155),
                          ),
                        ),
                        selectedColor: const Color(0xFFD1FAE5),
                        onSelected: (_) {
                          setState(() => _selectedTabIndex = e.key);
                          _fetchActiveReport();
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: GoogleFonts.inter(color: const Color(0xFFDC2626), fontWeight: FontWeight.w600)),
              ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _buildReportBody(activeKey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportBody(String key) {
    final summary = (key == 'sales'
            ? _salesData['summary']
            : key == 'calls'
                ? _callsData['summary']
                : key == 'leads'
                    ? _leadsData['summary']
                    : _attendanceData['summary']) as Map<String, dynamic>? ??
        {};
    final rows = _getRowsFor(key);

    final hiddenKeys = {
      'can_view_cst',
      'currency',
      'target_currency',
      'target_currency_symbol',
      'has_fx_conversion',
      'fx_breakdown',
    };
    const moneyKeys = {
      'quotation_total',
      'total_invoiced',
      'total_collected',
      'total_refunded',
      'pending_dues',
      'total_cost',
      'gross_margin',
    };
    final sym = (summary['target_currency_symbol'] ?? summary['currency'] ?? '').toString();
    final symPrefix = sym.isEmpty ? '' : (sym.length > 1 ? '$sym ' : sym);
    final fxMap = summary['fx_breakdown'] is Map<String, dynamic>
        ? summary['fx_breakdown'] as Map<String, dynamic>
        : <String, dynamic>{};
    final fxRows = <(String, String)>[
      if ((fxMap['quotations_text'] ?? '').toString().isNotEmpty) ('Quotations', fxMap['quotations_text'].toString()),
      if ((fxMap['invoiced_text'] ?? '').toString().isNotEmpty) ('Invoiced', fxMap['invoiced_text'].toString()),
      if ((fxMap['collected_text'] ?? '').toString().isNotEmpty) ('Collected', fxMap['collected_text'].toString()),
      if ((fxMap['refunded_text'] ?? '').toString().isNotEmpty) ('Refunded', fxMap['refunded_text'].toString()),
      if ((fxMap['pending_text'] ?? '').toString().isNotEmpty) ('Pending', fxMap['pending_text'].toString()),
      if ((fxMap['cost_text'] ?? '').toString().isNotEmpty) ('Total Cost', fxMap['cost_text'].toString()),
      if ((fxMap['margin_text'] ?? '').toString().isNotEmpty) ('Gross Margin', fxMap['margin_text'].toString()),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.isNotEmpty)
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: summary.entries
                .where((e) => !hiddenKeys.contains(e.key))
                .map((e) {
                  final isMoney = moneyKeys.contains(e.key);
                  final displayVal = isMoney && e.value is num
                      ? '$symPrefix${(e.value as num).toStringAsFixed(2)}'
                      : (e.key == 'collection_rate' ? '${e.value}%' : '${e.value}');
                  return Container(
                    width: 175,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.key.toUpperCase().replaceAll('_', ' '),
                          style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          displayVal,
                          style: GoogleFonts.robotoMono(fontSize: 16, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                        ),
                      ],
                    ),
                  );
                })
                .toList(),
          ),
        if (fxRows.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBAE6FD)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MULTI-CURRENCY FX BREAKDOWN (${summary['target_currency'] ?? ''})',
                  style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, color: const Color(0xFF0369A1)),
                ),
                const SizedBox(height: 6),
                ...fxRows.map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 95,
                            child: Text(
                              '${item.$1}:',
                              style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.$2,
                              style: GoogleFonts.robotoMono(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFF0369A1)),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: rows.isEmpty
                ? Center(child: Text('No records for the selected date range.', style: GoogleFonts.inter(color: const Color(0xFF64748B))))
                : SingleChildScrollView(
                    scrollDirection: Axis.vertical,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                        columns: rows.first.keys
                            .map((k) => DataColumn(
                                  label: Text(
                                    k.toUpperCase().replaceAll('_', ' '),
                                    style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: const Color(0xFF334155)),
                                  ),
                                ))
                            .toList(),
                        rows: rows
                            .map((r) => DataRow(
                                  cells: rows.first.keys
                                      .map((k) => DataCell(Text('${r[k] ?? '-'}', style: GoogleFonts.inter(fontSize: 12))))
                                      .toList(),
                                ))
                            .toList(),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
