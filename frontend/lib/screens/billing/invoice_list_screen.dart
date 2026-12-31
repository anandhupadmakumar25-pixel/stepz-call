import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/widgets/glass/app_background.dart';
import '../../core/widgets/glass/glass_card.dart';
import '../../core/widgets/glass/gradient_button.dart';
import '../../core/services/pdf_invoice_service.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/widgets/action_loader.dart';
import '../../core/widgets/date_range_filter_bar.dart';
import '../../models/invoice_model.dart';
import '../../models/plan_model.dart';
import '../../models/quotation_model.dart';
import '../../providers/billing_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/company_provider.dart';
import '../quotations/quotation_form_dialog.dart';
import '../quotations/quotation_detail_dialog.dart';
import '../quotations/convert_quotation_dialog.dart';
import 'record_payment_dialog.dart';
import 'invoice_detail_dialog.dart';

class InvoiceListScreen extends StatefulWidget {
  final int initialTab;
  const InvoiceListScreen({super.key, this.initialTab = 0});

  @override
  State<InvoiceListScreen> createState() => _InvoiceListScreenState();
}

class _InvoiceListScreenState extends State<InvoiceListScreen> {
  // 0 = Bills & Invoices (Fixed Price), 1 = Quotations
  late int _selectedViewTab;
  String _selectedInvoiceStatus = 'ALL';
  String _selectedQuoteStatus = 'ALL';
  String? _dateFrom;
  String? _dateTo;
  final TextEditingController _searchController = TextEditingController();

  void _printInvoiceWithBranding(InvoiceModel invoice) {
    final authUser = context.read<AuthProvider>().currentUser;
    final comp = context.read<CompanyProvider>().activeCompanyDetail;
    final String name = comp?.name.isNotEmpty == true ? comp!.name : ((authUser?.companyName?.isNotEmpty == true) ? authUser!.companyName! : 'Total Desk');
    ActionLoader.run(
      context,
      message: 'Generating Invoice PDF...',
      task: () => PdfInvoiceService.printInvoice(
        invoice,
        companyName: name,
        companyPhone: comp?.contactPhone.isNotEmpty == true ? comp!.contactPhone : authUser?.companyPhone,
        companyEmail: comp?.contactEmail.isNotEmpty == true ? comp!.contactEmail : authUser?.companyEmail,
        companyAddress: comp?.address.isNotEmpty == true ? comp!.address : authUser?.companyAddress,
        companyGstin: comp?.gstin.isNotEmpty == true ? comp!.gstin : authUser?.companyGstin,
        companyWebsite: comp?.website.isNotEmpty == true ? comp!.website : authUser?.companyWebsite,
        companyLogo: comp?.logo.isNotEmpty == true ? comp!.logo : authUser?.companyLogo,
      ),
    );
  }

  Future<void> _confirmCancelInvoice(InvoiceModel invoice) async {
    final reasonCtrl = TextEditingController();
    bool deleteLinkedQuote = false;
    final hasLinkedQuote = (invoice.quotationId ?? '').isNotEmpty;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              const Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cancel Bill ${invoice.invoiceNumber}?',
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This unpaid bill will be marked as CANCELLED and deducted from Total Invoiced, Pending Dues, and Reports.',
                  style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569), height: 1.4),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  style: GoogleFonts.inter(fontSize: 12.5),
                  decoration: InputDecoration(
                    labelText: 'Cancel Reason (Optional)',
                    hintText: 'e.g. Converted by mistake, wrong customer...',
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                if (hasLinkedQuote) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: CheckboxListTile(
                      value: deleteLinkedQuote,
                      onChanged: (v) => setDlgState(() => deleteLinkedQuote = v ?? false),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        'Also move linked Quotation (${invoice.quotationNumber.isNotEmpty ? invoice.quotationNumber : "Ref"}) to Deleted History',
                        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                      ),
                      subtitle: Text(
                        deleteLinkedQuote
                            ? 'Linked quotation will be soft-deleted into Deleted History.'
                            : 'Leave unchecked to revert linked quotation back to SENT.',
                        style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep Bill'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Cancel Bill', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );

    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    final bp = context.read<BillingProvider>();
    final ok = await bp.cancelInvoice(
      invoiceId: invoice.id,
      reason: reason,
      deleteQuotation: deleteLinkedQuote,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (hasLinkedQuote
                  ? (deleteLinkedQuote
                      ? 'Bill cancelled and linked quotation moved to Deleted History.'
                      : 'Bill cancelled and linked quotation reverted to SENT.')
                  : 'Bill cancelled and deducted from totals.')
              : (bp.errorMessage ?? 'Failed to cancel bill.'),
        ),
        backgroundColor: ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
      ),
    );
    if (ok) _loadData();
  }

  Future<void> _showRefundInvoiceDialog(InvoiceModel invoice) async {
    final maxRefundable = (invoice.amountPaid - invoice.refundedAmount).clamp(0.0, double.infinity);
    final sym = PlanModel.getSymbolForCurrency(invoice.currency);
    final amountCtrl = TextEditingController(text: maxRefundable.toStringAsFixed(2));
    final refCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final hasLinkedQuote = (invoice.quotationId ?? '').isNotEmpty;
    bool deleteLinkedQuote = false;
    String selectedMode = 'Bank Transfer';
    String? errMsg;
    bool submitting = false;

    final okResult = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              const Icon(Icons.currency_exchange_rounded, color: Color(0xFFD97706), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Issue Refund — ${invoice.invoiceNumber}',
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Paid: $sym ${invoice.amountPaid.toStringAsFixed(2)}  •  Refunded: $sym ${invoice.refundedAmount.toStringAsFixed(2)}',
                          style: GoogleFonts.robotoMono(fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFF92400E)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Max Refundable: $sym ${maxRefundable.toStringAsFixed(2)} (deducted from Total Invoiced & Earnings)',
                          style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF78350F)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDlgState(() => errMsg = null),
                    style: GoogleFonts.robotoMono(fontSize: 13.5, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      labelText: 'Refund Amount ($sym) *',
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedMode,
                    decoration: InputDecoration(
                      labelText: 'Refund Mode',
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const ['Bank Transfer', 'Cash', 'UPI', 'Card', 'Cheque']
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) => setDlgState(() => selectedMode = v ?? 'Bank Transfer'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: refCtrl,
                    style: GoogleFonts.inter(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: 'Reference / Transaction ID (Optional)',
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    onChanged: (_) => setDlgState(() => errMsg = null),
                    style: GoogleFonts.inter(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: 'Refund Reason *',
                      hintText: 'e.g. Order cancelled, item returned, price adjustment...',
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  if (hasLinkedQuote && ((double.tryParse(amountCtrl.text.trim()) ?? 0.0) + 0.01 >= maxRefundable)) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: CheckboxListTile(
                        value: deleteLinkedQuote,
                        onChanged: submitting ? null : (v) => setDlgState(() => deleteLinkedQuote = v ?? false),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          'Also move linked Quotation (${invoice.quotationNumber.isNotEmpty ? invoice.quotationNumber : "Ref"}) to Deleted History',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                        ),
                        subtitle: Text(
                          deleteLinkedQuote
                              ? 'Linked quotation will be soft-deleted into Deleted History.'
                              : 'Leave unchecked to keep the quotation (you can delete it later).',
                          style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B)),
                        ),
                      ),
                    ),
                  ],
                  if (errMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(errMsg!, style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFFDC2626))),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: submitting
                  ? null
                  : () async {
                      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                      if (amt <= 0) {
                        setDlgState(() => errMsg = 'Enter a valid refund amount greater than 0.');
                        return;
                      }
                      if (amt > maxRefundable + 0.01) {
                        setDlgState(() => errMsg = 'Cannot exceed max refundable amount ($sym ${maxRefundable.toStringAsFixed(2)}).');
                        return;
                      }
                      if (reasonCtrl.text.trim().isEmpty) {
                        setDlgState(() => errMsg = 'Please enter a refund reason.');
                        return;
                      }
                      setDlgState(() {
                        submitting = true;
                        errMsg = null;
                      });
                      final isFullRefund = amt + 0.01 >= maxRefundable;
                      final bp = context.read<BillingProvider>();
                      final ok = await bp.refundInvoice(
                        invoiceId: invoice.id,
                        amount: amt,
                        refundMode: selectedMode,
                        refundReference: refCtrl.text,
                        refundReason: reasonCtrl.text,
                        deleteQuotation: hasLinkedQuote && isFullRefund && deleteLinkedQuote,
                      );
                      if (!ctx.mounted) return;
                      if (ok) {
                        Navigator.pop(ctx, true);
                      } else {
                        setDlgState(() {
                          submitting = false;
                          errMsg = bp.errorMessage ?? 'Failed to record refund.';
                        });
                      }
                    },
              child: Text(submitting ? 'Processing...' : 'Confirm Refund', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );

    amountCtrl.dispose();
    refCtrl.dispose();
    reasonCtrl.dispose();
    if (okResult == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            hasLinkedQuote && deleteLinkedQuote
                ? 'Refund recorded and linked quotation moved to Deleted History.'
                : 'Refund recorded and deducted from total earnings.',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
      _loadData();
    }
  }

  Future<void> _confirmDeleteInvoice(InvoiceModel invoice) async {
    final reasonCtrl = TextEditingController();
    final hasLinkedQuote = (invoice.quotationId ?? '').isNotEmpty;
    bool deleteLinkedQuote = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Row(
            children: [
              const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Move Bill to Deleted History?',
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${invoice.invoiceNumber} (${invoice.customerName}) will be removed from active bills and safely archived in Deleted History (not permanently deleted).',
                  style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  style: GoogleFonts.inter(fontSize: 12.5),
                  decoration: InputDecoration(
                    labelText: 'Delete Reason (Optional)',
                    hintText: 'e.g. Refund completed, duplicate bill...',
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                if (hasLinkedQuote) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: CheckboxListTile(
                      value: deleteLinkedQuote,
                      onChanged: (v) => setDlgState(() => deleteLinkedQuote = v ?? false),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        'Also move linked Quotation (${invoice.quotationNumber.isNotEmpty ? invoice.quotationNumber : "Ref"}) to Deleted History',
                        style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                      ),
                      subtitle: Text(
                        deleteLinkedQuote
                            ? 'Linked quotation will also be soft-deleted into Deleted History.'
                            : 'Leave unchecked to keep the quotation.',
                        style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text('Move to Deleted History', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ),
    );

    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    final bp = context.read<BillingProvider>();
    final ok = await bp.deleteInvoice(
      invoiceId: invoice.id,
      reason: reason,
      deleteQuotation: hasLinkedQuote && deleteLinkedQuote,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (hasLinkedQuote && deleteLinkedQuote
                  ? 'Bill and linked quotation moved to Deleted History.'
                  : 'Bill moved to Deleted History.')
              : (bp.errorMessage ?? 'Failed to delete bill.'),
        ),
        backgroundColor: ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
      ),
    );
    if (ok) _loadData();
  }

  Future<void> _confirmAndDeleteQuotation(QuotationModel quote) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Delete Quotation ${quote.quotationNumber}?',
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This quotation for "${quote.customerName}" will be moved to Deleted History (it can be restored later).',
              style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              style: GoogleFonts.inter(fontSize: 12.5),
              decoration: InputDecoration(
                labelText: 'Reason for deletion (optional)',
                hintText: 'e.g. Duplicate quotation or client cancelled',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.inter(color: const Color(0xFF64748B), fontWeight: FontWeight.w600)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.delete_rounded, size: 16),
            label: Text('Delete', style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700)),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    final provider = context.read<BillingProvider>();
    final ok = await provider.deleteQuotation(quote.id, reason: reason);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok
            ? 'Quotation ${quote.quotationNumber} moved to Deleted History.'
            : (provider.errorMessage ?? 'Could not delete quotation.')),
        backgroundColor: ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
      ),
    );
    if (ok) _loadData();
  }

  Future<void> _showDeletedQuotationsDialog() async {
    final provider = context.read<BillingProvider>();
    await provider.fetchDeletedQuotations();
    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => Consumer<BillingProvider>(
        builder: (context, bp, _) {
          final deleted = bp.deletedQuotations;
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720, maxHeight: 580),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              const Icon(Icons.history_rounded, color: Color(0xFFDC2626), size: 22),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Deleted Quotations History (${deleted.length})',
                                  style: GoogleFonts.inter(fontSize: 15.5, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Expanded(
                      child: deleted.isEmpty
                          ? Center(
                              child: Text(
                                'No deleted quotations found.',
                                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                              ),
                            )
                          : ListView.separated(
                              itemCount: deleted.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final q = deleted[idx];
                                final sym = PlanModel.getSymbolForCurrency(q.currency);
                                final deletedWhen = (q.deletedAt ?? '').replaceFirst('T', ' ').split('.').first;
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFFECACA)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            '${q.quotationNumber} • ${q.customerName}',
                                            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                                          ),
                                          Text(
                                            '$sym ${q.grandTotal.toStringAsFixed(2)}',
                                            style: GoogleFonts.robotoMono(fontSize: 12.5, fontWeight: FontWeight.w800, color: const Color(0xFF991B1B)),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Deleted by: ${q.deletedByName.isNotEmpty ? q.deletedByName : "Unknown"}${deletedWhen.isNotEmpty ? "  •  $deletedWhen" : ""}',
                                        style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFFB91C1C)),
                                      ),
                                      if (q.createdByName.isNotEmpty)
                                        Text(
                                          'Created by: ${q.createdByName}  •  Status: ${q.status}',
                                          style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                                        ),
                                      if (q.deleteReason.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'Reason: ${q.deleteReason}',
                                          style: GoogleFonts.inter(fontSize: 11.5, fontStyle: FontStyle.italic, color: const Color(0xFF334155)),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            ),
                                            icon: const Icon(Icons.visibility_outlined, size: 14, color: Color(0xFF475569)),
                                            label: Text('View', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                                            onPressed: () {
                                              showDialog(
                                                context: context,
                                                builder: (_) => QuotationDetailDialog(quotation: q),
                                              );
                                            },
                                          ),
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF059669),
                                              foregroundColor: Colors.white,
                                              elevation: 0,
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            ),
                                            icon: const Icon(Icons.restore_rounded, size: 14),
                                            label: Text('Restore', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                                            onPressed: () async {
                                              final restored = await bp.restoreQuotation(q.id);
                                              if (!mounted) return;
                                              ScaffoldMessenger.of(this.context).showSnackBar(
                                                SnackBar(
                                                  content: Text(restored != null
                                                      ? 'Quotation ${q.quotationNumber} restored.'
                                                      : (bp.errorMessage ?? 'Could not restore quotation.')),
                                                  backgroundColor: restored != null ? const Color(0xFF059669) : const Color(0xFFDC2626),
                                                ),
                                              );
                                              if (restored != null) _loadData();
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _printQuotationWithBranding(QuotationModel quotation) {
    final authUser = context.read<AuthProvider>().currentUser;
    final comp = context.read<CompanyProvider>().activeCompanyDetail;
    final String name = comp?.name.isNotEmpty == true ? comp!.name : ((authUser?.companyName?.isNotEmpty == true) ? authUser!.companyName! : 'Total Desk');
    ActionLoader.run(
      context,
      message: 'Generating Quotation PDF...',
      task: () => PdfInvoiceService.printQuotation(
        quotation,
        companyName: name,
        companyPhone: comp?.contactPhone.isNotEmpty == true ? comp!.contactPhone : authUser?.companyPhone,
        companyEmail: comp?.contactEmail.isNotEmpty == true ? comp!.contactEmail : authUser?.companyEmail,
        companyAddress: comp?.address.isNotEmpty == true ? comp!.address : authUser?.companyAddress,
        companyGstin: comp?.gstin.isNotEmpty == true ? comp!.gstin : authUser?.companyGstin,
        companyWebsite: comp?.website.isNotEmpty == true ? comp!.website : authUser?.companyWebsite,
        companyLogo: comp?.logo.isNotEmpty == true ? comp!.logo : authUser?.companyLogo,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedViewTab = widget.initialTab;
    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    _dateFrom = todayStr;
    _dateTo = todayStr;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void didUpdateWidget(covariant InvoiceListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      setState(() {
        _selectedViewTab = widget.initialTab;
      });
    }
  }

  Future<void> _loadData() async {
    final provider = context.read<BillingProvider>();
    await Future.wait([
      provider.fetchBillingOverview(dateFrom: _dateFrom, dateTo: _dateTo),
      provider.fetchInvoices(
        status: _selectedInvoiceStatus == 'ALL' ? null : _selectedInvoiceStatus,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      ),
      provider.fetchQuotations(
        status: _selectedQuoteStatus == 'ALL' ? null : _selectedQuoteStatus,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
      ),
    ]);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleConvertQuotation(QuotationModel quote) async {
    final invoice = await showDialog<InvoiceModel>(
      context: context,
      builder: (_) => ConvertQuotationDialog(quotation: quote),
    );

    if (invoice != null && mounted) {
      _loadData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Fixed Price Invoice ${invoice.invoiceNumber} generated successfully!'),
          backgroundColor: const Color(0xFF10B981),
          action: SnackBarAction(
            label: 'Record Payment',
            textColor: Colors.white,
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => RecordPaymentDialog(invoice: invoice),
              ).then((_) => _loadData());
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BillingProvider>();
    final auth = context.watch<AuthProvider>();
    final isTelecaller = auth.currentUser?.isEmployee ?? false;
    final kpi = provider.billingOverview;
    final isMobile = ResponsiveLayout.isMobile(context);

    final searchQuery = _searchController.text.trim().toLowerCase();

    final filteredInvoices = provider.invoices.where((inv) {
      if (searchQuery.isEmpty) return true;
      return inv.invoiceNumber.toLowerCase().contains(searchQuery) ||
          inv.customerName.toLowerCase().contains(searchQuery) ||
          inv.customerPhone.contains(searchQuery);
    }).toList();

    final filteredQuotations = provider.quotations.where((q) {
      if (searchQuery.isEmpty) return true;
      return q.quotationNumber.toLowerCase().contains(searchQuery) ||
          q.customerName.toLowerCase().contains(searchQuery) ||
          q.customerPhone.contains(searchQuery);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: AppBackground(
        preset: AppBackgroundPreset.pastelSky,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _loadData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.all(isMobile ? 14 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Header Row
                  isMobile
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF059669).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _selectedViewTab == 1
                                        ? Icons.request_quote_rounded
                                        : Icons.receipt_long_rounded,
                                    color: const Color(0xFF059669),
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedViewTab == 1
                                            ? 'Quotations & Estimates'
                                            : 'Billing & Invoices',
                                        style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                                      ),
                                      Text(
                                        _selectedViewTab == 1
                                            ? 'Create, send & convert quotes'
                                            : 'Customer bills, quotes & receipts',
                                        style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.refresh_rounded, color: Color(0xFF2563EB), size: 20),
                                  onPressed: _loadData,
                                  tooltip: 'Refresh',
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: _selectedViewTab == 1
                                  ? GradientPrimaryButton(
                                      text: 'New Quotation',
                                      icon: Icons.add_rounded,
                                      height: 40,
                                      gradient: const LinearGradient(colors: [Color(0xFF059669), Color(0xFF2563EB)]),
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const QuotationFormDialog(isBill: false, asPage: true),
                                          ),
                                        ).then((_) => _loadData());
                                      },
                                    )
                                  : GradientPrimaryButton(
                                      text: 'New Bill / Invoice',
                                      icon: Icons.add_rounded,
                                      height: 40,
                                      gradient: const LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)]),
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const QuotationFormDialog(isBill: true, asPage: true),
                                          ),
                                        ).then((_) => _loadData());
                                      },
                                    ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF059669).withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      _selectedViewTab == 1
                                          ? Icons.request_quote_rounded
                                          : Icons.receipt_long_rounded,
                                      color: const Color(0xFF059669),
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _selectedViewTab == 1
                                              ? 'Quotations & Estimates'
                                              : 'Billing & Invoices',
                                          style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          _selectedViewTab == 1
                                              ? 'Create, send, track, and convert customer quotations into invoices'
                                              : 'Manage customer bills, invoices, receipts, and receivables',
                                          style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: 40,
                                  width: 40,
                                  child: IconButton(
                                    icon: const Icon(Icons.refresh_rounded, color: Color(0xFF2563EB)),
                                    onPressed: _loadData,
                                    tooltip: 'Refresh',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (_selectedViewTab == 1)
                                  GradientPrimaryButton(
                                    text: 'New Quotation',
                                    icon: Icons.add_rounded,
                                    height: 40,
                                    gradient: const LinearGradient(colors: [Color(0xFF059669), Color(0xFF2563EB)]),
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const QuotationFormDialog(isBill: false, asPage: true),
                                        ),
                                      ).then((_) => _loadData());
                                    },
                                  )
                                else
                                  GradientPrimaryButton(
                                    text: 'New Bill / Invoice',
                                    icon: Icons.add_rounded,
                                    height: 40,
                                    gradient: const LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)]),
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const QuotationFormDialog(isBill: true, asPage: true),
                                        ),
                                      ).then((_) => _loadData());
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                  const SizedBox(height: 20),

                  // Date Range Filter Bar
                  DateRangeFilterBar(
                    initialPreset: DatePreset.today,
                    allTimeLast: true,
                    onChanged: (from, to) {
                      _dateFrom = from;
                      _dateTo = to;
                      _loadData();
                    },
                  ),
                  const SizedBox(height: 14),

                  // KPI Cards Row (Full-width responsive, tab-aware)
                  LayoutBuilder(
                    builder: (ctx, kpiConstraints) {
                      final quotes = provider.quotations;
                      final sentQuotes = quotes.where((q) => q.status == 'SENT').length;
                      final convertedQuotes = quotes
                          .where((q) =>
                              q.status == 'CONVERTED' ||
                              q.status == 'ACCEPTED' ||
                              q.status == 'APPROVED')
                          .length;
                      final draftQuotes = quotes.where((q) => q.status == 'DRAFT').length;
                      final totalQuoteVal = quotes.fold<double>(0.0, (sum, q) => sum + q.grandTotal);
                      final authSym = context.watch<AuthProvider>().currentUser?.companyCurrencySymbol ?? '₹';
                      final sym = (kpi?.targetCurrencySymbol.isNotEmpty == true) ? kpi!.targetCurrencySymbol : authSym;

                      final cards = _selectedViewTab == 1
                          ? [
                              _buildKpiCard(
                                title: isTelecaller ? 'My Quotes Value' : 'Total Quotes Value',
                                value: '$sym ${(kpi?.totalQuotationValue ?? totalQuoteVal).toStringAsFixed(2)}',
                                subtitle: '${quotes.length} quotations',
                                icon: Icons.request_quote_rounded,
                                accentColor: const Color(0xFF059669),
                                isMobile: isMobile,
                              ),
                              _buildKpiCard(
                                title: 'Sent to Customer',
                                value: '$sentQuotes',
                                subtitle: 'Awaiting approval',
                                icon: Icons.send_rounded,
                                accentColor: const Color(0xFF2563EB),
                                isMobile: isMobile,
                              ),
                              _buildKpiCard(
                                title: 'Approved / Converted',
                                value: '$convertedQuotes',
                                subtitle: 'Converted or accepted',
                                icon: Icons.check_circle_outline_rounded,
                                accentColor: const Color(0xFF10B981),
                                isMobile: isMobile,
                              ),
                              _buildKpiCard(
                                title: 'Saved Drafts',
                                value: '$draftQuotes',
                                subtitle: 'Ready to send',
                                icon: Icons.edit_note_rounded,
                                accentColor: const Color(0xFF64748B),
                                isMobile: isMobile,
                              ),
                            ]
                          : [
                              _buildKpiCard(
                                title: isTelecaller ? 'My Invoiced' : 'Total Invoiced',
                                value: '$sym ${(kpi?.totalBilled ?? 0.0).toStringAsFixed(2)}',
                                subtitle: '${kpi?.invoiceCount ?? 0} invoices',
                                icon: Icons.receipt_rounded,
                                accentColor: const Color(0xFF2563EB),
                                isMobile: isMobile,
                              ),
                              _buildKpiCard(
                                title: isTelecaller ? 'My Collected' : 'Total Collected',
                                value: '$sym ${(kpi?.totalCollected ?? 0.0).toStringAsFixed(2)}',
                                subtitle: '${kpi?.paidInvoiceCount ?? 0} settled',
                                icon: Icons.check_circle_outline_rounded,
                                accentColor: const Color(0xFF10B981),
                                isMobile: isMobile,
                              ),
                              _buildKpiCard(
                                title: isTelecaller ? 'Pending Due' : 'Pending Receivables',
                                value: '$sym ${(kpi?.pendingReceivables ?? 0.0).toStringAsFixed(2)}',
                                subtitle: '${kpi?.pendingInvoiceCount ?? 0} pending',
                                icon: Icons.pending_actions_rounded,
                                accentColor: const Color(0xFFDC2626),
                                isMobile: isMobile,
                              ),
                              _buildKpiCard(
                                title: isTelecaller ? 'Active Quotes' : 'Active Quotations',
                                value: '$sym ${(kpi?.totalQuotationValue ?? 0.0).toStringAsFixed(2)}',
                                subtitle: '${kpi?.quotationCount ?? 0} quotes sent',
                                icon: Icons.request_quote_rounded,
                                accentColor: const Color(0xFF8B5CF6),
                                isMobile: isMobile,
                              ),
                            ];

                      if (kpiConstraints.maxWidth >= 760) {
                        return Row(
                          children: [
                            Expanded(child: cards[0]),
                            const SizedBox(width: 12),
                            Expanded(child: cards[1]),
                            const SizedBox(width: 12),
                            Expanded(child: cards[2]),
                            const SizedBox(width: 12),
                            Expanded(child: cards[3]),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: cards[0]),
                              const SizedBox(width: 10),
                              Expanded(child: cards[1]),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: cards[2]),
                              const SizedBox(width: 10),
                              Expanded(child: cards[3]),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  if (kpi?.hasFxConversion == true) ...[
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.35)),
                      ),
                      child: Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                          dense: true,
                          leading: const Icon(Icons.currency_exchange_rounded, size: 17, color: Color(0xFFB45309)),
                          title: Text(
                            'FX Conversion Breakdown (${kpi!.targetCurrency})',
                            style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF92400E)),
                          ),
                          children: [
                            if (kpi.quotationsFxText.isNotEmpty)
                              _buildFxBreakdownRow('Quotations', kpi.quotationsFxText),
                            if (kpi.invoicedFxText.isNotEmpty)
                              _buildFxBreakdownRow('Invoiced', kpi.invoicedFxText),
                            if (kpi.collectedFxText.isNotEmpty)
                              _buildFxBreakdownRow('Collected', kpi.collectedFxText),
                            if (kpi.pendingFxText.isNotEmpty)
                              _buildFxBreakdownRow('Pending', kpi.pendingFxText),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // Search & Filter Tabs (single row on desktop, stacked on mobile)
                  GlassCard(
                    blur: 16,
                    opacity: 0.95,
                    borderRadius: BorderRadius.circular(16),
                    borderColor: const Color(0xFFE2E8F0),
                    padding: const EdgeInsets.all(12),
                    child: LayoutBuilder(
                      builder: (ctx, filterConstraints) {
                        final searchField = TextField(
                          controller: _searchController,
                          onChanged: (_) => setState(() {}),
                          style: GoogleFonts.inter(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: _selectedViewTab == 0
                                ? 'Search by Invoice #, Customer Name, or Phone...'
                                : 'Search by Quotation #, Customer Name, or Phone...',
                            hintStyle: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                            prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Color(0xFF64748B)),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded, size: 16),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            isDense: true,
                          ),
                        );

                        final filterPills = SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _selectedViewTab == 0
                                ? [
                                    _buildFilterPill('ALL', 'All Invoices', _selectedInvoiceStatus, (val) {
                                      setState(() => _selectedInvoiceStatus = val);
                                      _loadData();
                                    }, const Color(0xFF2563EB)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('PENDING', 'Pending', _selectedInvoiceStatus, (val) {
                                      setState(() => _selectedInvoiceStatus = val);
                                      _loadData();
                                    }, const Color(0xFFDC2626)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('PARTIAL', 'Partial', _selectedInvoiceStatus, (val) {
                                      setState(() => _selectedInvoiceStatus = val);
                                      _loadData();
                                    }, const Color(0xFFD97706)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('PAID', 'Paid', _selectedInvoiceStatus, (val) {
                                      setState(() => _selectedInvoiceStatus = val);
                                      _loadData();
                                    }, const Color(0xFF059669)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('REFUNDED', 'Refunded', _selectedInvoiceStatus, (val) {
                                      setState(() => _selectedInvoiceStatus = val);
                                      _loadData();
                                    }, const Color(0xFFEA580C)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('CANCELLED', 'Cancelled', _selectedInvoiceStatus, (val) {
                                      setState(() => _selectedInvoiceStatus = val);
                                      _loadData();
                                    }, const Color(0xFF64748B)),
                                  ]
                                : [
                                    _buildFilterPill('ALL', 'All', _selectedQuoteStatus, (val) {
                                      setState(() => _selectedQuoteStatus = val);
                                      _loadData();
                                    }, const Color(0xFF059669)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('DRAFT', 'Draft', _selectedQuoteStatus, (val) {
                                      setState(() => _selectedQuoteStatus = val);
                                      _loadData();
                                    }, const Color(0xFF64748B)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('REVIEWED', 'Reviewed', _selectedQuoteStatus, (val) {
                                      setState(() => _selectedQuoteStatus = val);
                                      _loadData();
                                    }, const Color(0xFFD97706)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('SENT', 'Sent', _selectedQuoteStatus, (val) {
                                      setState(() => _selectedQuoteStatus = val);
                                      _loadData();
                                    }, const Color(0xFF2563EB)),
                                    const SizedBox(width: 8),
                                    _buildFilterPill('CONVERTED', 'Converted', _selectedQuoteStatus, (val) {
                                      setState(() => _selectedQuoteStatus = val);
                                      _loadData();
                                    }, const Color(0xFF059669)),
                                    if (context.watch<AuthProvider>().currentUser?.hasPermission('quotations.delete') == true) ...[
                                      const SizedBox(width: 10),
                                      Container(
                                        width: 1,
                                        height: 22,
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                      const SizedBox(width: 10),
                                      InkWell(
                                        onTap: _showDeletedQuotationsDialog,
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEF2F2),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: const Color(0xFFFECACA)),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.delete_sweep_outlined, size: 15, color: Color(0xFFDC2626)),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Deleted History',
                                                style: GoogleFonts.inter(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: const Color(0xFFB91C1C),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                          ),
                        );

                        if (filterConstraints.maxWidth >= 860) {
                          return Row(
                            children: [
                              Expanded(flex: 2, child: searchField),
                              const SizedBox(width: 12),
                              Flexible(flex: 3, child: Align(alignment: Alignment.centerRight, child: filterPills)),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            searchField,
                            const SizedBox(height: 10),
                            filterPills,
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),

                  // TAB CONTENT
                  if (provider.isLoading)
                    const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
                  else if (_selectedViewTab == 0) ...[
                    // INVOICES LIST
                    if (filteredInvoices.isEmpty)
                      _buildEmptyState(
                        icon: Icons.receipt_outlined,
                        title: 'No invoices found in this view',
                        subtitle: 'Convert an existing quotation from the Quotations tab or click "New Bill / Invoice" above.',
                        actionText: 'Create Bill / Invoice',
                        onAction: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const QuotationFormDialog(isBill: true, asPage: true),
                            ),
                          ).then((_) => _loadData());
                        },
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filteredInvoices.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, idx) {
                          final invoice = filteredInvoices[idx];
                          return _buildInvoiceCard(invoice, isMobile);
                        },
                      ),
                  ] else ...[
                    // QUOTATIONS LIST
                    if (filteredQuotations.isEmpty)
                      _buildEmptyState(
                        icon: Icons.request_quote_outlined,
                        title: 'No quotations found in this view',
                        subtitle: 'Generate sales estimates with product catalog auto-saving to send to leads.',
                        actionText: 'Create Quotation',
                        onAction: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const QuotationFormDialog(isBill: false, asPage: true),
                            ),
                          ).then((_) => _loadData());
                        },
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filteredQuotations.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, idx) {
                          final quote = filteredQuotations[idx];
                          return _buildQuotationCard(quote, isMobile);
                        },
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionText,
    required VoidCallback onAction,
  }) {
    return GlassCard(
      blur: 16,
      opacity: 0.9,
      borderRadius: BorderRadius.circular(16),
      borderColor: const Color(0xFFE2E8F0),
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: const Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(
            title,
            style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: const Color(0xFF475569)),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: Text(actionText, style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 12)),
            onPressed: onAction,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPill(
    String status,
    String label,
    String currentSelection,
    ValueChanged<String> onSelected,
    Color activeColor,
  ) {
    final isSelected = currentSelection == status;
    return InkWell(
      onTap: () => onSelected(status),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? activeColor : const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _buildFxBreakdownRow(String label, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              '$label:',
              style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF78350F)),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.robotoMono(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFFB45309)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    bool isMobile = false,
  }) {
    return Container(
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: isMobile ? 11 : 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: isMobile ? 15 : 18, color: accentColor),
              ),
            ],
          ),
          SizedBox(height: isMobile ? 6 : 8),
          Text(
            value,
            style: GoogleFonts.robotoMono(
              fontSize: isMobile ? 14 : 18,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: GoogleFonts.inter(
              fontSize: isMobile ? 10 : 11,
              color: const Color(0xFF94A3B8),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildInvoiceCard(InvoiceModel invoice, bool isMobile) {
    final authUser = context.read<AuthProvider>().currentUser;
    final canCancelInvoice = authUser?.isSuperAdmin == true ||
        authUser?.isCompanyAdmin == true ||
        (authUser?.hasPermission('invoices.cancel') == true);
    final canRefundInvoice = authUser?.isSuperAdmin == true ||
        authUser?.isCompanyAdmin == true ||
        (authUser?.hasPermission('invoices.refund') == true);
    final canDeleteInvoice =
        authUser?.isSuperAdmin == true || authUser?.isCompanyAdmin == true;

    final isPaid = invoice.paymentStatus == 'PAID';
    final isPartial = invoice.paymentStatus == 'PARTIAL';
    final isCancelled = invoice.paymentStatus == 'CANCELLED';
    final isRefunded = invoice.paymentStatus == 'REFUNDED';
    final isPartRefunded = invoice.paymentStatus == 'PARTIALLY_REFUNDED';
    final canRecordPay = !isPaid && !isCancelled && !isRefunded && !isPartRefunded;
    final showCancelBtn = canCancelInvoice && !isCancelled && invoice.amountPaid <= 0;
    final showRefundBtn = canRefundInvoice && !isCancelled && (invoice.amountPaid - invoice.refundedAmount) > 0.01;
    final showDeleteBtn = canDeleteInvoice && (isRefunded || isCancelled);

    Color badgeBg = isPaid
        ? const Color(0xFFD1FAE5)
        : isPartial
            ? const Color(0xFFFEF3C7)
            : isCancelled
                ? const Color(0xFFF1F5F9)
                : (isRefunded || isPartRefunded)
                    ? const Color(0xFFFFEDD5)
                    : const Color(0xFFFEE2E2);

    Color badgeFg = isPaid
        ? const Color(0xFF047857)
        : isPartial
            ? const Color(0xFFB45309)
            : isCancelled
                ? const Color(0xFF475569)
                : (isRefunded || isPartRefunded)
                    ? const Color(0xFFC2410C)
                    : const Color(0xFFB91C1C);

    final statusDisplay = isPartRefunded ? 'PARTIALLY REFUNDED' : invoice.paymentStatus;
    final currSym = PlanModel.getSymbolForCurrency(invoice.currency);

    return GlassCard(
      blur: 16,
      opacity: isCancelled ? 0.8 : 0.95,
      borderRadius: BorderRadius.circular(16),
      borderColor: isCancelled
          ? const Color(0xFFCBD5E1)
          : (isRefunded || isPartRefunded)
              ? const Color(0xFFFDBA74)
              : const Color(0xFFE2E8F0),
      padding: EdgeInsets.all(isMobile ? 14 : 18),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.all(isMobile ? 8 : 10),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isCancelled
                      ? Icons.cancel_rounded
                      : (isRefunded || isPartRefunded)
                          ? Icons.currency_exchange_rounded
                          : (isPaid ? Icons.check_circle_rounded : Icons.receipt_rounded),
                  color: badgeFg,
                  size: isMobile ? 18 : 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          invoice.invoiceNumber,
                          style: GoogleFonts.robotoMono(
                            fontSize: isMobile ? 13.5 : 15,
                            fontWeight: FontWeight.w800,
                            color: isCancelled ? const Color(0xFF64748B) : const Color(0xFF0F172A),
                            decoration: isCancelled ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                          decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
                          child: Text(
                            statusDisplay,
                            style: GoogleFonts.inter(fontSize: 9.5, fontWeight: FontWeight.w800, color: badgeFg),
                          ),
                        ),
                        if (invoice.quotationNumber.isNotEmpty)
                          Text('Ref: ${invoice.quotationNumber}', style: GoogleFonts.robotoMono(fontSize: 10.5, color: const Color(0xFF64748B))),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      invoice.customerName,
                      style: GoogleFonts.inter(fontSize: isMobile ? 13 : 14, fontWeight: FontWeight.w700, color: const Color(0xFF1E293B)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 10,
                      runSpacing: 3,
                      children: [
                        if (invoice.customerPhone.isNotEmpty)
                          Text('📞 ${invoice.customerPhone}', style: GoogleFonts.robotoMono(fontSize: 10.5, color: const Color(0xFF64748B))),
                        Text('📅 ${invoice.date}', style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B))),
                        if (invoice.paymentMode.isNotEmpty)
                          Text('💳 ${invoice.paymentMode}', style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF059669))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Totals Block
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    margin: const EdgeInsets.only(bottom: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'FIXED PRICE',
                      style: GoogleFonts.inter(fontSize: 7.5, fontWeight: FontWeight.w800, color: const Color(0xFF2563EB)),
                    ),
                  ),
                  Text(
                    '$currSym ${invoice.grandTotal.toStringAsFixed(2)}',
                    style: GoogleFonts.robotoMono(
                      fontSize: isMobile ? 14 : 16,
                      fontWeight: FontWeight.w800,
                      color: isCancelled ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                      decoration: isCancelled ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (isCancelled)
                    Text(
                      'Voided / Excluded',
                      style: GoogleFonts.inter(fontSize: 10.5, fontWeight: FontWeight.w700, color: const Color(0xFF64748B)),
                    )
                  else if (invoice.refundedAmount > 0)
                    Text(
                      'Refunded: $currSym ${invoice.refundedAmount.toStringAsFixed(2)}',
                      style: GoogleFonts.robotoMono(fontSize: isMobile ? 10.5 : 11.5, fontWeight: FontWeight.w700, color: const Color(0xFFC2410C)),
                    )
                  else if (invoice.balanceDue > 0)
                    Text(
                      'Due: $currSym ${invoice.balanceDue.toStringAsFixed(2)}',
                      style: GoogleFonts.robotoMono(fontSize: isMobile ? 11 : 12, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626)),
                    )
                  else
                    Text(
                      'Paid in Full',
                      style: GoogleFonts.inter(fontSize: 10.5, fontWeight: FontWeight.w700, color: const Color(0xFF059669)),
                    ),
                ],
              ),
            ],
          ),
          if (isCancelled && (invoice.cancelReason.isNotEmpty || invoice.cancelledByName.isNotEmpty)) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                'Cancelled${invoice.cancelledByName.isNotEmpty ? " by ${invoice.cancelledByName}" : ""}${invoice.cancelReason.isNotEmpty ? " • Reason: ${invoice.cancelReason}" : ""}',
                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569)),
              ),
            ),
          ],
          if (invoice.refundedAmount > 0) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFDBA74)),
              ),
              child: Text(
                'Refunded $currSym ${invoice.refundedAmount.toStringAsFixed(2)} (${invoice.refundMode.isNotEmpty ? invoice.refundMode : "Refund"})${invoice.refundedByName.isNotEmpty ? " by ${invoice.refundedByName}" : ""}${invoice.refundReason.isNotEmpty ? " • ${invoice.refundReason}" : ""}',
                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF9A3412)),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(color: Color(0xFFF1F5F9), height: 1),
          const SizedBox(height: 10),

          // Actions Row
          isMobile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 0,
                            ),
                            icon: const Icon(Icons.chat_rounded, size: 14),
                            label: Text('WhatsApp', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () => ActionLoader.run(
                              context,
                              message: 'Opening WhatsApp...',
                              task: () => PdfInvoiceService.shareInvoiceToWhatsApp(
                                invoice,
                                defaultCountryCode: context.read<AuthProvider>().currentUser?.companyCountryCode ?? '+91',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            icon: const Icon(Icons.print_outlined, size: 14, color: Color(0xFF475569)),
                            label: Text('Print / PDF', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                            onPressed: () => _printInvoiceWithBranding(invoice),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            icon: const Icon(Icons.visibility_outlined, size: 14, color: Color(0xFF475569)),
                            label: Text('Details', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (_) => InvoiceDetailDialog(invoice: invoice),
                              ).then((_) => _loadData());
                            },
                          ),
                        ),
                        if (canRecordPay) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.payment_rounded, size: 14),
                              label: Text('Record Pay', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => RecordPaymentDialog(invoice: invoice),
                                ).then((_) => _loadData());
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (showCancelBtn || showRefundBtn || showDeleteBtn) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (showCancelBtn)
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  side: const BorderSide(color: Color(0xFFFECACA)),
                                  backgroundColor: const Color(0xFFFEF2F2),
                                ),
                                icon: const Icon(Icons.cancel_outlined, size: 14, color: Color(0xFFDC2626)),
                                label: Text('Cancel Bill', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                                onPressed: () => _confirmCancelInvoice(invoice),
                              ),
                            ),
                          if (showRefundBtn)
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  side: const BorderSide(color: Color(0xFFFDBA74)),
                                  backgroundColor: const Color(0xFFFFF7ED),
                                ),
                                icon: const Icon(Icons.currency_exchange_rounded, size: 14, color: Color(0xFFC2410C)),
                                label: Text('Refund', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFC2410C))),
                                onPressed: () => _showRefundInvoiceDialog(invoice),
                              ),
                            ),
                          if (showDeleteBtn)
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                                  backgroundColor: const Color(0xFFFEF2F2),
                                ),
                                icon: const Icon(Icons.delete_outline_rounded, size: 14, color: Color(0xFFDC2626)),
                                label: Text('Delete Bill', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                                onPressed: () => _confirmDeleteInvoice(invoice),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.chat_rounded, size: 15),
                      label: Text('WhatsApp Receipt', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                      onPressed: () => ActionLoader.run(
                        context,
                        message: 'Opening WhatsApp...',
                        task: () => PdfInvoiceService.shareInvoiceToWhatsApp(
                          invoice,
                          defaultCountryCode: context.read<AuthProvider>().currentUser?.companyCountryCode ?? '+91',
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          icon: const Icon(Icons.print_outlined, size: 15, color: Color(0xFF475569)),
                          label: Text('Print / PDF', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                          onPressed: () => _printInvoiceWithBranding(invoice),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          icon: const Icon(Icons.visibility_outlined, size: 15, color: Color(0xFF475569)),
                          label: Text('View Details', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => InvoiceDetailDialog(invoice: invoice),
                            ).then((_) => _loadData());
                          },
                        ),
                        if (canRecordPay)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 0,
                            ),
                            icon: const Icon(Icons.payment_rounded, size: 15),
                            label: Text('Record Payment', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (_) => RecordPaymentDialog(invoice: invoice),
                              ).then((_) => _loadData());
                            },
                          ),
                        if (showCancelBtn)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFFECACA)),
                              backgroundColor: const Color(0xFFFEF2F2),
                            ),
                            icon: const Icon(Icons.cancel_outlined, size: 15, color: Color(0xFFDC2626)),
                            label: Text('Cancel Bill', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                            onPressed: () => _confirmCancelInvoice(invoice),
                          ),
                        if (showRefundBtn)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFFDBA74)),
                              backgroundColor: const Color(0xFFFFF7ED),
                            ),
                            icon: const Icon(Icons.currency_exchange_rounded, size: 15, color: Color(0xFFC2410C)),
                            label: Text('Refund', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFC2410C))),
                            onPressed: () => _showRefundInvoiceDialog(invoice),
                          ),
                        if (showDeleteBtn)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              backgroundColor: const Color(0xFFFEF2F2),
                            ),
                            icon: const Icon(Icons.delete_outline_rounded, size: 15, color: Color(0xFFDC2626)),
                            label: Text('Delete Bill', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                            onPressed: () => _confirmDeleteInvoice(invoice),
                          ),
                      ],
                    ),
                  ],
                ),
        ],
      ),
    );
  }

  Widget _buildQuotationCard(QuotationModel quote, bool isMobile) {
    final isConverted = quote.status == 'CONVERTED';
    final isReviewed = quote.status == 'REVIEWED';
    final isDraft = quote.status == 'DRAFT';
    final isAccepted = quote.status == 'ACCEPTED' || quote.status == 'APPROVED';
    final hasActiveLinkedBill = isConverted &&
        context.read<BillingProvider>().invoices.any(
              (inv) =>
                  inv.quotationId == quote.id &&
                  inv.paymentStatus != 'REFUNDED' &&
                  inv.paymentStatus != 'CANCELLED' &&
                  !inv.isDeleted,
            );
    final canDeleteQuotation =
        (context.watch<AuthProvider>().currentUser?.hasPermission('quotations.delete') == true) &&
            (!isConverted || !hasActiveLinkedBill);
    final isPendingApproval = quote.status == 'PENDING_APPROVAL';
    final isRejected = quote.status == 'REJECTED';

    Color badgeBg = isConverted
        ? const Color(0xFFD1FAE5)
        : isReviewed
            ? const Color(0xFFFEF3C7)
            : isDraft
                ? const Color(0xFFF1F5F9)
                : isAccepted
                    ? const Color(0xFFDCFCE7)
                    : isPendingApproval
                        ? const Color(0xFFFEF3C7)
                        : isRejected
                            ? const Color(0xFFFEE2E2)
                            : const Color(0xFFEFF6FF);

    Color badgeFg = isConverted
        ? const Color(0xFF059669)
        : isReviewed
            ? const Color(0xFFB45309)
            : isDraft
                ? const Color(0xFF475569)
                : isAccepted
                    ? const Color(0xFF15803D)
                    : isPendingApproval
                        ? const Color(0xFFB45309)
                        : isRejected
                            ? const Color(0xFFB91C1C)
                            : const Color(0xFF1D4ED8);

    String statusLabel = isConverted
        ? 'CONVERTED'
        : isReviewed
            ? 'REVIEWED'
            : isDraft
                ? 'DRAFT'
                : quote.status == 'APPROVED'
                    ? 'APPROVED'
                    : quote.status == 'ACCEPTED'
                        ? 'ACCEPTED'
                        : isPendingApproval
                            ? 'PENDING APPROVAL'
                            : quote.status;

    return GlassCard(
      blur: 16,
      opacity: 0.95,
      borderRadius: BorderRadius.circular(16),
      borderColor: const Color(0xFFE2E8F0),
      padding: EdgeInsets.all(isMobile ? 14 : 18),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.all(isMobile ? 8 : 10),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isConverted ? Icons.check_circle_rounded : Icons.request_quote_rounded,
                  color: badgeFg,
                  size: isMobile ? 18 : 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          quote.quotationNumber,
                          style: GoogleFonts.robotoMono(fontSize: isMobile ? 13.5 : 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Change quotation status',
                          padding: EdgeInsets.zero,
                          onSelected: (newStatus) async {
                            if (newStatus == quote.status) return;
                            final prov = context.read<BillingProvider>();
                            final updated = await prov.updateQuotation(quote.id, {'status': newStatus});
                            if (!mounted) return;
                            if (updated != null) {
                              await _loadData();
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('${quote.quotationNumber} marked as $newStatus')),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(prov.errorMessage ?? 'Failed to update status')),
                              );
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'DRAFT', child: Text('Draft')),
                            PopupMenuItem(value: 'REVIEWED', child: Text('Reviewed')),
                            PopupMenuItem(value: 'SENT', child: Text('Sent')),
                            PopupMenuItem(value: 'CONVERTED', child: Text('Converted')),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: badgeFg.withValues(alpha: 0.25)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  statusLabel,
                                  style: GoogleFonts.inter(fontSize: 9.5, fontWeight: FontWeight.w800, color: badgeFg),
                                ),
                                const SizedBox(width: 3),
                                Icon(Icons.arrow_drop_down_rounded, size: 14, color: badgeFg),
                              ],
                            ),
                          ),
                        ),
                        if (quote.items.isNotEmpty)
                          Text('${quote.items.length} items', style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B))),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      quote.customerName,
                      style: GoogleFonts.inter(fontSize: isMobile ? 13 : 14, fontWeight: FontWeight.w700, color: const Color(0xFF1E293B)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 10,
                      runSpacing: 3,
                      children: [
                        if (quote.customerPhone.isNotEmpty)
                          Text('📞 ${quote.customerPhone}', style: GoogleFonts.robotoMono(fontSize: 10.5, color: const Color(0xFF64748B))),
                        Text('📅 ${quote.date}', style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B))),
                        if (quote.validUntil != null)
                          Text('⏳ Valid: ${quote.validUntil}', style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFFD97706))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Totals Block
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    margin: const EdgeInsets.only(bottom: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'SALES QUOTE',
                      style: GoogleFonts.inter(fontSize: 7.5, fontWeight: FontWeight.w800, color: const Color(0xFFB45309)),
                    ),
                  ),
                  Text('${PlanModel.getSymbolForCurrency(quote.currency)} ${quote.grandTotal.toStringAsFixed(2)}', style: GoogleFonts.robotoMono(fontSize: isMobile ? 14 : 16, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A))),
                  const SizedBox(height: 2),
                  Text(
                    isConverted ? 'Locked to Fixed Bill' : 'Quotation',
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isConverted ? const Color(0xFF059669) : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: Color(0xFFF1F5F9), height: 1),
          const SizedBox(height: 10),

          // Actions Row
          isMobile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 0,
                            ),
                            icon: const Icon(Icons.chat_rounded, size: 14),
                            label: Text('WhatsApp', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                            onPressed: () => ActionLoader.run(
                              context,
                              message: 'Opening WhatsApp...',
                              task: () => PdfInvoiceService.shareQuotationToWhatsApp(
                                quote,
                                companyName: context.read<AuthProvider>().currentUser?.companyName ?? 'Total Desk',
                                defaultCountryCode: context.read<AuthProvider>().currentUser?.companyCountryCode ?? '+91',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            icon: const Icon(Icons.print_outlined, size: 14, color: Color(0xFF475569)),
                            label: Text('Print / PDF', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                            onPressed: () => _printQuotationWithBranding(quote),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            icon: const Icon(Icons.visibility_outlined, size: 14, color: Color(0xFF475569)),
                            label: Text('Details', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (_) => QuotationDetailDialog(quotation: quote),
                              ).then((_) => _loadData());
                            },
                          ),
                        ),
                        if (!isConverted) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                side: const BorderSide(color: Color(0xFF3B82F6)),
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF2563EB)),
                              label: Text('Edit', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF2563EB))),
                              onPressed: () async {
                                final res = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => QuotationFormDialog(quotationToEdit: quote, asPage: true),
                                  ),
                                );
                                if (res != null) {
                                  _loadData();
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (quote.status != 'PENDING_APPROVAL' && quote.status != 'REJECTED')
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  elevation: 0,
                                ),
                                icon: const Icon(Icons.receipt_long_rounded, size: 14),
                                label: Text('Convert', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                                onPressed: () => _handleConvertQuotation(quote),
                              ),
                            ),
                        ],
                        if (canDeleteQuotation) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Delete Quotation',
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFFFEF2F2),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                            onPressed: () => _confirmAndDeleteQuotation(quote),
                          ),
                        ],
                      ],
                    ),
                  ],
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.chat_rounded, size: 15),
                      label: Text('WhatsApp Quote', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                      onPressed: () => ActionLoader.run(
                        context,
                        message: 'Opening WhatsApp...',
                        task: () => PdfInvoiceService.shareQuotationToWhatsApp(
                          quote,
                          companyName: context.read<AuthProvider>().currentUser?.companyName ?? 'Total Desk',
                          defaultCountryCode: context.read<AuthProvider>().currentUser?.companyCountryCode ?? '+91',
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          icon: const Icon(Icons.print_outlined, size: 15, color: Color(0xFF475569)),
                          label: Text('Print / PDF', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                          onPressed: () => _printQuotationWithBranding(quote),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          icon: const Icon(Icons.visibility_outlined, size: 15, color: Color(0xFF475569)),
                          label: Text('View Details', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF475569))),
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => QuotationDetailDialog(quotation: quote),
                            ).then((_) => _loadData());
                          },
                        ),
                        if (!isConverted) ...[
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFF3B82F6)),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 15, color: Color(0xFF2563EB)),
                            label: Text('Edit Quote', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF2563EB))),
                            onPressed: () async {
                              final res = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => QuotationFormDialog(quotationToEdit: quote, asPage: true),
                                ),
                              );
                              if (res != null) {
                                _loadData();
                              }
                            },
                          ),
                          if (quote.status != 'PENDING_APPROVAL' && quote.status != 'REJECTED')
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.receipt_long_rounded, size: 15),
                              label: Text('Convert to Fixed Bill', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700)),
                              onPressed: () => _handleConvertQuotation(quote),
                            ),
                        ],
                        if (canDeleteQuotation)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              backgroundColor: const Color(0xFFFEF2F2),
                            ),
                            icon: const Icon(Icons.delete_outline_rounded, size: 15, color: Color(0xFFDC2626)),
                            label: Text('Delete', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                            onPressed: () => _confirmAndDeleteQuotation(quote),
                          ),
                      ],
                    ),
                  ],
                ),
        ],
      ),
    );
  }
}
