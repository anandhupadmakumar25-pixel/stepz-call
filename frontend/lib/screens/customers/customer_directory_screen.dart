import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/date_range_filter_bar.dart';
import '../../core/widgets/glass/glass_card.dart';
import '../../core/widgets/glass/glass_scaffold.dart';
import '../../models/customer_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/lead_provider.dart';
import 'customer_detail_screen.dart';

class CustomerDirectoryScreen extends StatefulWidget {
  const CustomerDirectoryScreen({super.key});

  @override
  State<CustomerDirectoryScreen> createState() => _CustomerDirectoryScreenState();
}

class _CustomerDirectoryScreenState extends State<CustomerDirectoryScreen> {
  final _searchController = TextEditingController();
  String _selectedBranch = 'ALL';
  String? _dateFrom;
  String? _dateTo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<LeadProvider>();
      p.fetchBranches();
      p.fetchCustomers();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _triggerFilter() {
    context.read<LeadProvider>().fetchCustomers(
          branchId: _selectedBranch,
          search: _searchController.text,
          dateFrom: _dateFrom,
          dateTo: _dateTo,
        );
  }

  Future<void> _openAddCustomerDialog() async {
    final nameCtrl = TextEditingController();
    final businessCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final secondaryPhoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final gstinCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final leadProvider = context.read<LeadProvider>();
    String? branchId = leadProvider.branches.isNotEmpty ? leadProvider.branches.first.id : null;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'Add New Customer',
            style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Contact Name *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: businessCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Business / Company Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Primary Phone *',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: secondaryPhoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Contact Number 2',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'City',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (leadProvider.branches.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: branchId,
                      decoration: const InputDecoration(
                        labelText: 'Branch',
                        border: OutlineInputBorder(),
                      ),
                      items: leadProvider.branches
                          .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
                          .toList(),
                      onChanged: (v) => setDialogState(() => branchId = v),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: gstinCtrl,
                    decoration: const InputDecoration(
                      labelText: 'GSTIN / TRN / Tax ID',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: addressCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Billing Address',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Name and primary phone are required.')),
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      final created = await leadProvider.createCustomer({
                        'name': nameCtrl.text.trim(),
                        'business_name': businessCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'secondary_phone': secondaryPhoneCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        'city': cityCtrl.text.trim(),
                        'address': addressCtrl.text.trim(),
                        'gstin_trn': gstinCtrl.text.trim(),
                        'notes': notesCtrl.text.trim(),
                        if (branchId != null) 'branch': branchId,
                      });
                      setDialogState(() => saving = false);
                      if (!ctx.mounted) return;
                      if (created != null) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('Customer "${created.name}" added.')),
                        );
                      } else {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(leadProvider.errorMessage ?? 'Failed to add customer')),
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save Customer'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveLayout.isMobile(context);
    final auth = context.watch<AuthProvider>().currentUser;
    final sym = auth?.companyCurrencySymbol ?? '₹';
    final isAdminOrAll = auth?.hasPermission('leads.view_all') == true || auth?.isCompanyAdmin == true;

    return GlassScaffold(
      body: Consumer<LeadProvider>(
        builder: (context, provider, _) {
          final customers = provider.customers;
          final totalBilled = customers.fold<double>(0.0, (s, c) => s + c.totalInvoiced);
          final totalPaid = customers.fold<double>(0.0, (s, c) => s + c.totalPaid);
          final totalDue = customers.fold<double>(0.0, (s, c) => s + c.balanceDue);

          return Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF059669), Color(0xFF10B981)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.verified_user_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isAdminOrAll ? 'Customers & Dealings' : 'My Customers',
                            style: GoogleFonts.inter(
                              fontSize: isMobile ? 18 : 22,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'Converted leads & direct clients with complete quotation, invoice, and call dealings history',
                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _openAddCustomerDialog,
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                      label: Text(isMobile ? 'Add' : '+ Add Customer'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // KPI Summary Row
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cards = [
                      _kpiCard('Total Customers', '${customers.length}', Icons.groups_rounded, const Color(0xFF059669)),
                      _kpiCard('Total Invoiced', '$sym ${totalBilled.toStringAsFixed(2)}', Icons.receipt_long_rounded, const Color(0xFF2563EB)),
                      _kpiCard('Total Collected', '$sym ${totalPaid.toStringAsFixed(2)}', Icons.payments_rounded, const Color(0xFF10B981)),
                      _kpiCard('Pending Due', '$sym ${totalDue.toStringAsFixed(2)}', Icons.pending_actions_rounded, const Color(0xFFDC2626)),
                    ];
                    if (c.maxWidth >= 760) {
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

                // Filter Bar
                GlassCard(
                  blur: 18,
                  opacity: 0.96,
                  borderRadius: BorderRadius.circular(16),
                  borderColor: const Color(0xFFE2E8F0),
                  padding: EdgeInsets.all(isMobile ? 12 : 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DateRangeFilterBar(
                        initialPreset: DatePreset.allTime,
                        allTimeLast: true,
                        onChanged: (from, to) {
                          _dateFrom = from;
                          _dateTo = to;
                          _triggerFilter();
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: SizedBox(
                              height: 38,
                              child: TextField(
                                controller: _searchController,
                                onChanged: (_) => _triggerFilter(),
                                style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF0F172A)),
                                decoration: InputDecoration(
                                  hintText: 'Search customer name, business, phone, GSTIN/TRN...',
                                  hintStyle: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                                  prefixIcon: const Icon(Icons.search_rounded, size: 17, color: Color(0xFF64748B)),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 38,
                              child: DropdownButtonFormField<String>(
                                initialValue: _selectedBranch,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                ),
                                items: [
                                  const DropdownMenuItem(value: 'ALL', child: Text('All Branches', style: TextStyle(fontSize: 12))),
                                  ...provider.branches.map((b) => DropdownMenuItem(
                                        value: b.id,
                                        child: Text(b.name, style: const TextStyle(fontSize: 12)),
                                      )),
                                ],
                                onChanged: (v) {
                                  if (v == null) return;
                                  setState(() => _selectedBranch = v);
                                  _triggerFilter();
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Customer List
                Expanded(
                  child: provider.isLoading && customers.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : customers.isEmpty
                          ? GlassCard(
                              borderRadius: BorderRadius.circular(16),
                              borderColor: const Color(0xFFE2E8F0),
                              padding: const EdgeInsets.all(32),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.verified_user_outlined, size: 44, color: Color(0xFF94A3B8)),
                                    const SizedBox(height: 10),
                                    Text(
                                      'No Customers Yet',
                                      style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: const Color(0xFF1E293B)),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Won / converted leads automatically appear here with their full dealings history.',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: customers.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, index) => _buildCustomerRow(customers[index], sym, isMobile),
                            ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color) {
    return GlassCard(
      borderRadius: BorderRadius.circular(14),
      borderColor: const Color(0xFFE2E8F0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: const Color(0xFF64748B))),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerRow(CustomerModel c, String sym, bool isMobile) {
    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => CustomerDetailScreen(customerId: c.id)),
        );
        if (mounted) _triggerFilter();
      },
      borderRadius: BorderRadius.circular(14),
      child: GlassCard(
        borderRadius: BorderRadius.circular(14),
        borderColor: const Color(0xFFE2E8F0),
        padding: EdgeInsets.all(isMobile ? 12 : 14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: const Color(0xFFD1FAE5),
              child: Text(
                c.name.isNotEmpty ? c.name[0].toUpperCase() : 'C',
                style: GoogleFonts.inter(fontWeight: FontWeight.w800, color: const Color(0xFF065F46)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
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
                          style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1FAE5),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Customer',
                          style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFF065F46)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (c.businessName.isNotEmpty) c.name,
                      c.phone,
                      if (c.city.isNotEmpty) c.city,
                      if (c.branchName.isNotEmpty) c.branchName,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            if (!isMobile) ...[
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${c.quotationsCount} Quotes • ${c.invoicesCount} Invoices',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF334155)),
                    ),
                    if (c.accountManagerName.isNotEmpty)
                      Text(
                        'Rep: ${c.accountManagerName}',
                        style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$sym ${c.totalInvoiced.toStringAsFixed(2)}',
                    style: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                  ),
                  Text(
                    c.balanceDue > 0 ? 'Due: $sym ${c.balanceDue.toStringAsFixed(2)}' : 'Settled',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: c.balanceDue > 0 ? const Color(0xFFDC2626) : const Color(0xFF059669),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 10),
            ],
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
