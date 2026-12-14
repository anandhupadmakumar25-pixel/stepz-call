import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/services/pdf_invoice_service.dart';
import '../../core/widgets/action_loader.dart';
import '../../core/widgets/app_back_button.dart';
import '../../core/widgets/glass/glass_card.dart';
import '../../core/widgets/glass/glass_scaffold.dart';
import '../../models/customer_model.dart';
import '../../models/invoice_model.dart';
import '../../models/quotation_model.dart';
import '../../models/receipt_voucher_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/billing_provider.dart';
import '../../providers/company_provider.dart';
import '../../providers/lead_provider.dart';
import '../billing/invoice_detail_dialog.dart';
import '../billing/receipt_voucher_dialog.dart';
import '../billing/record_payment_dialog.dart';
import '../quotations/convert_quotation_dialog.dart';
import '../quotations/quotation_detail_dialog.dart';
import '../quotations/quotation_form_dialog.dart';

class CustomerDetailScreen extends StatefulWidget {
  final String customerId;
  const CustomerDetailScreen({super.key, required this.customerId});

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  CustomerModel? _customer;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await context.read<LeadProvider>().fetchCustomerDetail(widget.customerId);
    if (mounted) {
      setState(() {
        _customer = res;
        _loading = false;
      });
    }
  }

  Future<void> _openCreateDocument({required bool isBill}) async {
    final c = _customer;
    if (c == null) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => QuotationFormDialog(
          customer: c,
          isBill: isBill,
          asPage: true,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _load();
    }
  }

  Future<void> _openEditCustomerDialog() async {
    final c = _customer;
    if (c == null) return;
    final nameCtrl = TextEditingController(text: c.name);
    final businessCtrl = TextEditingController(text: c.businessName);
    final phoneCtrl = TextEditingController(text: c.phone);
    final secPhoneCtrl = TextEditingController(text: c.secondaryPhone);
    final emailCtrl = TextEditingController(text: c.email);
    final cityCtrl = TextEditingController(text: c.city);
    final addressCtrl = TextEditingController(text: c.address);
    final gstinCtrl = TextEditingController(text: c.gstinTrn);
    final notesCtrl = TextEditingController(text: c.notes);
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text('Edit Customer', style: GoogleFonts.inter(fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Contact Name *', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: businessCtrl, decoration: const InputDecoration(labelText: 'Business Name', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Primary Phone *', border: OutlineInputBorder()))),
                      const SizedBox(width: 10),
                      Expanded(child: TextField(controller: secPhoneCtrl, decoration: const InputDecoration(labelText: 'Contact Number 2', border: OutlineInputBorder()))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()))),
                      const SizedBox(width: 10),
                      Expanded(child: TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder()))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: gstinCtrl, decoration: const InputDecoration(labelText: 'GSTIN / TRN', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: addressCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Billing Address', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: notesCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Notes', border: OutlineInputBorder())),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      final ok = await context.read<LeadProvider>().updateCustomer(c.id, {
                        'name': nameCtrl.text.trim(),
                        'business_name': businessCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'secondary_phone': secPhoneCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        'city': cityCtrl.text.trim(),
                        'address': addressCtrl.text.trim(),
                        'gstin_trn': gstinCtrl.text.trim(),
                        'notes': notesCtrl.text.trim(),
                      });
                      setDialogState(() => saving = false);
                      if (ok && ctx.mounted) {
                        Navigator.pop(ctx);
                        await _load();
                      }
                    },
              child: saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  void _printQuotation(QuotationModel q) {
    final authUser = context.read<AuthProvider>().currentUser;
    final comp = context.read<CompanyProvider>().activeCompanyDetail;
    final String name = comp?.name.isNotEmpty == true ? comp!.name : (authUser?.companyName ?? 'Total Desk');
    ActionLoader.run(
      context,
      message: 'Generating Quotation PDF...',
      task: () => PdfInvoiceService.printQuotation(
        q,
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

  void _printInvoice(InvoiceModel inv) {
    final authUser = context.read<AuthProvider>().currentUser;
    final comp = context.read<CompanyProvider>().activeCompanyDetail;
    final String name = comp?.name.isNotEmpty == true ? comp!.name : (authUser?.companyName ?? 'Total Desk');
    ActionLoader.run(
      context,
      message: 'Generating Invoice PDF...',
      task: () => PdfInvoiceService.printInvoice(
        inv,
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
  Widget build(BuildContext context) {
    final isMobile = ResponsiveLayout.isMobile(context);
    final auth = context.watch<AuthProvider>().currentUser;
    final sym = auth?.companyCurrencySymbol ?? '₹';

    return GlassScaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _customer == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Customer not found.'),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Go Back')),
                    ],
                  ),
                )
              : Builder(
                  builder: (context) {
                    final c = _customer!;
                    final dealings = c.dealings;
                    final summary = dealings?.summary;

                    return Padding(
                      padding: EdgeInsets.all(isMobile ? 12 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Top Header
                          Row(
                            children: [
                              const AppBackButton(),
                              const SizedBox(width: 8),
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: const Color(0xFFD1FAE5),
                                child: Text(
                                  c.name.isNotEmpty ? c.name[0].toUpperCase() : 'C',
                                  style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF065F46)),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            c.businessName.isNotEmpty ? c.businessName : c.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.inter(fontSize: isMobile ? 17 : 21, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(20)),
                                          child: Text('Active Customer', style: GoogleFonts.inter(fontSize: 10.5, fontWeight: FontWeight.w700, color: const Color(0xFF065F46))),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      [
                                        if (c.businessName.isNotEmpty) 'Contact: ${c.name}',
                                        c.phone,
                                        if (c.secondaryPhone.isNotEmpty) c.secondaryPhone,
                                        if (c.email.isNotEmpty) c.email,
                                        if (c.gstinTrn.isNotEmpty) 'TRN/GSTIN: ${c.gstinTrn}',
                                      ].join(' • '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isMobile) ...[
                                OutlinedButton.icon(
                                  onPressed: _openEditCustomerDialog,
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  label: const Text('Edit'),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () => _openCreateDocument(isBill: false),
                                  icon: const Icon(Icons.request_quote_outlined, size: 16),
                                  label: const Text('+ Quotation'),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  onPressed: () => _openCreateDocument(isBill: true),
                                  icon: const Icon(Icons.receipt_long_rounded, size: 16),
                                  label: const Text('+ New Invoice'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF2563EB),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (isMobile) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(onPressed: _openEditCustomerDialog, icon: const Icon(Icons.edit_outlined, size: 15), label: const Text('Edit')),
                                OutlinedButton.icon(onPressed: () => _openCreateDocument(isBill: false), icon: const Icon(Icons.request_quote_outlined, size: 15), label: const Text('+ Quote')),
                                ElevatedButton.icon(
                                  onPressed: () => _openCreateDocument(isBill: true),
                                  icon: const Icon(Icons.receipt_long_rounded, size: 15),
                                  label: const Text('+ Invoice'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF2563EB),
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),

                          // Dealings Summary KPIs
                          LayoutBuilder(
                            builder: (ctx, kpiC) {
                              final cards = [
                                _kpiCard('Total Quoted', '$sym ${(summary?.totalQuoted ?? 0).toStringAsFixed(2)}', '${summary?.quotationsCount ?? 0} quotes', const Color(0xFF8B5CF6)),
                                _kpiCard('Total Invoiced', '$sym ${(summary?.totalInvoiced ?? c.totalInvoiced).toStringAsFixed(2)}', '${summary?.invoicesCount ?? 0} invoices', const Color(0xFF2563EB)),
                                _kpiCard('Total Paid', '$sym ${(summary?.totalPaid ?? c.totalPaid).toStringAsFixed(2)}', '${summary?.receiptsCount ?? 0} receipts', const Color(0xFF10B981)),
                                _kpiCard('Balance Due', '$sym ${(summary?.balanceDue ?? c.balanceDue).toStringAsFixed(2)}', '${summary?.callsCount ?? 0} calls logged', const Color(0xFFDC2626)),
                              ];
                              if (kpiC.maxWidth >= 760) {
                                return Row(
                                  children: [
                                    Expanded(child: cards[0]),
                                    const SizedBox(width: 10),
                                    Expanded(child: cards[1]),
                                    const SizedBox(width: 10),
                                    Expanded(child: cards[2]),
                                    const SizedBox(width: 10),
                                    Expanded(child: cards[3]),
                                  ],
                                );
                              }
                              return Column(
                                children: [
                                  Row(children: [Expanded(child: cards[0]), const SizedBox(width: 8), Expanded(child: cards[1])]),
                                  const SizedBox(height: 8),
                                  Row(children: [Expanded(child: cards[2]), const SizedBox(width: 8), Expanded(child: cards[3])]),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 14),

                          // Dealings History Tabs
                          GlassCard(
                            borderRadius: BorderRadius.circular(14),
                            borderColor: const Color(0xFFE2E8F0),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: TabBar(
                              controller: _tabController,
                              isScrollable: isMobile,
                              labelColor: const Color(0xFF1E3A8A),
                              unselectedLabelColor: const Color(0xFF64748B),
                              indicatorColor: const Color(0xFF2563EB),
                              labelStyle: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700),
                              tabs: [
                                Tab(text: 'Quotations (${dealings?.quotations.length ?? 0})'),
                                Tab(text: 'Invoices & Bills (${dealings?.invoices.length ?? 0})'),
                                Tab(text: 'Receipts (${dealings?.receipts.length ?? 0})'),
                                Tab(text: 'Calls & Follow-ups (${(dealings?.calls.length ?? 0) + (dealings?.callbacks.length ?? 0)})'),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          Expanded(
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                _buildQuotationsTab(dealings?.quotations ?? [], sym),
                                _buildInvoicesTab(dealings?.invoices ?? [], sym),
                                _buildReceiptsTab(dealings?.receipts ?? [], sym),
                                _buildCallsTab(dealings?.calls ?? [], dealings?.callbacks ?? []),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  Widget _kpiCard(String title, String value, String subtitle, Color color) {
    return GlassCard(
      borderRadius: BorderRadius.circular(14),
      borderColor: const Color(0xFFE2E8F0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF64748B))),
          const SizedBox(height: 3),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          Text(subtitle, style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF94A3B8))),
        ],
      ),
    );
  }

  Widget _buildQuotationsTab(List<QuotationModel> quotes, String sym) {
    if (quotes.isEmpty) {
      return _emptyTab('No quotations sent to this customer yet.');
    }
    return ListView.separated(
      itemCount: quotes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final q = quotes[i];
        return GlassCard(
          borderRadius: BorderRadius.circular(14),
          borderColor: const Color(0xFFE2E8F0),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(q.quotationNumber, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A))),
                        const SizedBox(width: 8),
                        PopupMenuButton<String>(
                          tooltip: 'Change quotation status',
                          padding: EdgeInsets.zero,
                          onSelected: (newStatus) async {
                            if (newStatus == q.status) return;
                            final updated = await context.read<BillingProvider>().updateQuotation(q.id, {'status': newStatus});
                            if (updated != null && mounted) {
                              await _load();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'DRAFT', child: Text('Draft')),
                            PopupMenuItem(value: 'REVIEWED', child: Text('Reviewed')),
                            PopupMenuItem(value: 'SENT', child: Text('Sent')),
                            PopupMenuItem(value: 'CONVERTED', child: Text('Converted')),
                          ],
                          child: _badge(
                            '${q.status} ▾',
                            q.status == 'CONVERTED'
                                ? const Color(0xFF059669)
                                : q.status == 'REVIEWED'
                                    ? const Color(0xFFD97706)
                                    : q.status == 'DRAFT'
                                        ? const Color(0xFF64748B)
                                        : const Color(0xFF2563EB),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text('Date: ${q.date} • ${q.items.length} items', style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B))),
                  ],
                ),
              ),
              Text('$sym ${q.grandTotal.toStringAsFixed(2)}', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'View Quotation',
                icon: const Icon(Icons.visibility_outlined, size: 19),
                onPressed: () => showDialog(context: context, builder: (_) => QuotationDetailDialog(quotation: q)),
              ),
              IconButton(
                tooltip: 'Print PDF',
                icon: const Icon(Icons.print_outlined, size: 19),
                onPressed: () => _printQuotation(q),
              ),
              if (q.status != 'CONVERTED')
                TextButton(
                  onPressed: () async {
                    final inv = await showDialog<InvoiceModel>(
                      context: context,
                      builder: (_) => ConvertQuotationDialog(quotation: q),
                    );
                    if (inv != null && mounted) _load();
                  },
                  child: const Text('Convert'),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInvoicesTab(List<InvoiceModel> invoices, String sym) {
    if (invoices.isEmpty) {
      return _emptyTab('No invoices or bills recorded for this customer yet.');
    }
    return ListView.separated(
      itemCount: invoices.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final inv = invoices[i];
        final isPaid = inv.paymentStatus == 'PAID';
        return GlassCard(
          borderRadius: BorderRadius.circular(14),
          borderColor: const Color(0xFFE2E8F0),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(inv.invoiceNumber, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A))),
                        const SizedBox(width: 8),
                        _badge(inv.paymentStatus, isPaid ? const Color(0xFF059669) : const Color(0xFFDC2626)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Date: ${inv.date} • Paid: $sym ${inv.amountPaid.toStringAsFixed(2)} • Due: $sym ${inv.balanceDue.toStringAsFixed(2)}',
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              Text('$sym ${inv.grandTotal.toStringAsFixed(2)}', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'View Invoice',
                icon: const Icon(Icons.visibility_outlined, size: 19),
                onPressed: () => showDialog(context: context, builder: (_) => InvoiceDetailDialog(invoice: inv)),
              ),
              IconButton(
                tooltip: 'Print PDF',
                icon: const Icon(Icons.print_outlined, size: 19),
                onPressed: () => _printInvoice(inv),
              ),
              if (!isPaid)
                TextButton(
                  onPressed: () async {
                    final paid = await showDialog<bool>(
                      context: context,
                      builder: (_) => RecordPaymentDialog(invoice: inv),
                    );
                    if (paid == true && mounted) _load();
                  },
                  child: const Text('Pay'),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReceiptsTab(List<ReceiptVoucherModel> receipts, String sym) {
    if (receipts.isEmpty) {
      return _emptyTab('No payment receipts recorded yet.');
    }
    return ListView.separated(
      itemCount: receipts.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final r = receipts[i];
        return GlassCard(
          borderRadius: BorderRadius.circular(14),
          borderColor: const Color(0xFFE2E8F0),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.receipt_rounded, color: Color(0xFF059669)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.voucherNumber, style: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w800)),
                    Text(
                      'Date: ${r.date} • ${r.paymentMethod}${r.invoiceNumber.isNotEmpty ? ' • Inv: ${r.invoiceNumber}' : ''}',
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              Text('$sym ${r.amount.toStringAsFixed(2)}', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w800, color: const Color(0xFF059669))),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'View / Print Receipt',
                icon: const Icon(Icons.print_outlined, size: 19),
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => ReceiptVoucherDialog(voucher: r),
                ),
              ),
              IconButton(
                tooltip: 'Send on WhatsApp',
                icon: const Icon(Icons.chat_rounded, size: 18, color: Color(0xFF25D366)),
                onPressed: () {
                  final authUser = context.read<AuthProvider>().currentUser;
                  final comp = context.read<CompanyProvider>().activeCompanyDetail;
                  final compName = comp?.name.isNotEmpty == true ? comp!.name : (authUser?.companyName ?? 'Total Desk');
                  PdfInvoiceService.shareReceiptVoucherToWhatsApp(r, companyName: compName);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCallsTab(List<CustomerCallEntry> calls, List<CustomerCallbackEntry> callbacks) {
    if (calls.isEmpty && callbacks.isEmpty) {
      return _emptyTab('No call logs or follow-ups recorded for this customer.');
    }
    return ListView(
      children: [
        ...callbacks.map((cb) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                borderRadius: BorderRadius.circular(14),
                borderColor: const Color(0xFFE2E8F0),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.event_repeat_rounded, color: Color(0xFF2563EB), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Follow-up (${cb.status})', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                          if (cb.notes.isNotEmpty) Text(cb.notes, style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569))),
                          Text('Scheduled: ${cb.scheduledAt} • ${cb.employeeName}', style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )),
        ...calls.map((cl) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                borderRadius: BorderRadius.circular(14),
                borderColor: const Color(0xFFE2E8F0),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.call_rounded, color: Color(0xFF059669), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Call • ${cl.outcome} (${cl.durationSeconds}s)', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                          if (cl.notes.isNotEmpty) Text(cl.notes, style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569))),
                          Text('${cl.createdAt} • ${cl.employeeName}', style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
    );
  }

  Widget _emptyTab(String msg) {
    return GlassCard(
      borderRadius: BorderRadius.circular(14),
      borderColor: const Color(0xFFE2E8F0),
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(msg, style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B))),
      ),
    );
  }
}
