import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/widgets/date_range_filter_bar.dart';
import '../../models/attendance_model.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/employee_provider.dart';
import '../../providers/lead_provider.dart';
import '../quotations/quotation_form_dialog.dart';

class VisitedShopsTab extends StatefulWidget {
  const VisitedShopsTab({super.key});

  @override
  State<VisitedShopsTab> createState() => VisitedShopsTabState();
}

class VisitedShopsTabState extends State<VisitedShopsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'ALL'; // ALL, VISITED, LEAD, CUSTOMER
  String _selectedEmployeeId = 'ALL';
  String? _dateFrom;
  String? _dateTo;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadShops();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> reload() => _loadShops();

  Future<void> _loadShops() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    await context.read<AttendanceProvider>().fetchFieldShops(
          employeeId: _selectedEmployeeId,
          startDate: _dateFrom,
          endDate: _dateTo,
        );
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    final uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openBillingForm(FieldShopModel shop, {required bool isBill}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuotationFormDialog(
          fieldShop: shop,
          isBill: isBill,
          asPage: true,
        ),
      ),
    );
    if (!mounted) return;
    await _loadShops();
    if (!mounted) return;
    final leadP = context.read<LeadProvider>();
    leadP.fetchLeads();
    leadP.fetchCustomers();
  }

  Future<void> _showAddOrEditDialog({FieldShopModel? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.shopName ?? '');
    final contactCtrl = TextEditingController(text: existing?.contactPerson ?? '');
    final phoneCtrl = TextEditingController(text: existing?.clientPhone ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String? errMsg;
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Dialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          isEdit
                              ? Icons.edit_location_alt_outlined
                              : Icons.add_business_rounded,
                          color: const Color(0xFF2563EB),
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isEdit
                              ? 'Edit Client Visit Location'
                              : 'Add Client Visit Location',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            size: 19, color: Color(0xFF64748B)),
                        onPressed: saving ? null : () => Navigator.pop(ctx, false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    onChanged: (_) => setDlgState(() => errMsg = null),
                    style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      labelText: 'Client / Site / Shop Name *',
                      prefixIcon: const Icon(Icons.storefront_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: contactCtrl,
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Contact Person (Optional)',
                      prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Client Phone Number',
                      prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: addrCtrl,
                    maxLines: 2,
                    style: GoogleFonts.inter(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: 'Address / Place',
                      prefixIcon:
                          const Icon(Icons.location_on_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: GoogleFonts.inter(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: 'Notes / Remarks (Optional)',
                      prefixIcon: const Icon(Icons.notes_rounded, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  if (errMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errMsg!,
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed:
                            saving ? null : () => Navigator.pop(ctx, false),
                        child: Text('Cancel',
                            style: GoogleFonts.inter(
                                color: const Color(0xFF64748B),
                                fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9)),
                        ),
                        onPressed: saving
                            ? null
                            : () async {
                                if (nameCtrl.text.trim().isEmpty) {
                                  setDlgState(() => errMsg =
                                      'Client / location name is required.');
                                  return;
                                }
                                setDlgState(() {
                                  saving = true;
                                  errMsg = null;
                                });
                                final attP = context.read<AttendanceProvider>();
                                final ok = isEdit
                                    ? await attP.updateFieldShop(
                                        shopId: existing.id,
                                        shopName: nameCtrl.text,
                                        contactPerson: contactCtrl.text,
                                        clientPhone: phoneCtrl.text,
                                        address: addrCtrl.text,
                                        notes: notesCtrl.text,
                                      )
                                    : await attP.createFieldShop(
                                        shopName: nameCtrl.text,
                                        contactPerson: contactCtrl.text,
                                        clientPhone: phoneCtrl.text,
                                        address: addrCtrl.text,
                                        notes: notesCtrl.text,
                                      );
                                if (!ctx.mounted) return;
                                if (ok) {
                                  Navigator.pop(ctx, true);
                                } else {
                                  setDlgState(() {
                                    saving = false;
                                    errMsg = attP.errorMessage ??
                                        'Failed to save shop.';
                                  });
                                }
                              },
                        child: Text(
                          saving
                              ? 'Saving...'
                              : (isEdit ? 'Save Changes' : 'Add Client'),
                          style: GoogleFonts.inter(
                              fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    nameCtrl.dispose();
    contactCtrl.dispose();
    phoneCtrl.dispose();
    addrCtrl.dispose();
    notesCtrl.dispose();

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEdit
              ? 'Shop details updated.'
              : 'Shop added to visited directory.'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    }
  }

  Future<void> _confirmDelete(FieldShopModel shop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.delete_outline_rounded,
                color: Color(0xFFDC2626), size: 22),
            const SizedBox(width: 8),
            Text('Delete Client Record?',
                style: GoogleFonts.inter(
                    fontSize: 15.5, fontWeight: FontWeight.w800)),
          ],
        ),
        content: Text(
          'Remove "${shop.shopName}" from Client Visits? Existing attendance punch history and converted Leads/Customers will not be deleted.',
          style: GoogleFonts.inter(
              fontSize: 12.5, color: const Color(0xFF475569), height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final attP = context.read<AttendanceProvider>();
    final ok = await attP.deleteFieldShop(shop.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok
            ? '"${shop.shopName}" removed.'
            : (attP.errorMessage ?? 'Failed to delete shop.')),
        backgroundColor: ok ? const Color(0xFF0F172A) : const Color(0xFFDC2626),
      ),
    );
  }

  Future<void> _showConvertDialog(FieldShopModel shop, String target) async {
    final isCustomer = target == 'customer';
    final nameCtrl = TextEditingController(text: shop.shopName);
    final contactCtrl = TextEditingController(text: shop.contactPerson);
    final phoneCtrl = TextEditingController(text: shop.clientPhone);
    final emailCtrl = TextEditingController();
    final addrCtrl = TextEditingController(text: shop.address);
    final notesCtrl = TextEditingController(text: shop.notes);
    final branches = context.read<LeadProvider>().branches;
    String? selectedBranchId = branches.isNotEmpty ? branches.first.id : null;
    String? errMsg;
    bool converting = false;

    final okResult = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Dialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (isCustomer
                                  ? const Color(0xFF059669)
                                  : const Color(0xFF2563EB))
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          isCustomer
                              ? Icons.verified_user_outlined
                              : Icons.person_add_alt_1_rounded,
                          color: isCustomer
                              ? const Color(0xFF059669)
                              : const Color(0xFF2563EB),
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isCustomer
                                  ? 'Convert Client to Customer'
                                  : 'Convert Client to Lead',
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                            Text(
                              isCustomer
                                  ? 'Creates an active Customer ready for quotations & invoices'
                                  : 'Adds this shop to your CRM Leads pipeline (source: Field Visit)',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            size: 19, color: Color(0xFF64748B)),
                        onPressed:
                            converting ? null : () => Navigator.pop(ctx, false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    onChanged: (_) => setDlgState(() => errMsg = null),
                    style: GoogleFonts.inter(
                        fontSize: 13, fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      labelText: 'Shop / Client Name *',
                      prefixIcon: const Icon(Icons.storefront_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: contactCtrl,
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Contact Person (Optional)',
                      prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => setDlgState(() => errMsg = null),
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Client Phone Number *',
                      prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Email (Optional)',
                      prefixIcon: const Icon(Icons.email_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  if (branches.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedBranchId,
                      decoration: InputDecoration(
                        labelText: 'Branch',
                        prefixIcon:
                            const Icon(Icons.business_outlined, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: branches
                          .map((b) => DropdownMenuItem(
                                value: b.id,
                                child: Text(b.name,
                                    style: GoogleFonts.inter(fontSize: 13)),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setDlgState(() => selectedBranchId = v),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: addrCtrl,
                    maxLines: 2,
                    style: GoogleFonts.inter(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: 'Address',
                      prefixIcon:
                          const Icon(Icons.location_on_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: GoogleFonts.inter(fontSize: 12.5),
                    decoration: InputDecoration(
                      labelText: 'Notes (Optional)',
                      prefixIcon: const Icon(Icons.notes_rounded, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  if (errMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errMsg!,
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: converting
                            ? null
                            : () => Navigator.pop(ctx, false),
                        child: Text('Cancel',
                            style: GoogleFonts.inter(
                                color: const Color(0xFF64748B),
                                fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isCustomer
                              ? const Color(0xFF059669)
                              : const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9)),
                        ),
                        icon: Icon(
                          isCustomer
                              ? Icons.check_circle_outline_rounded
                              : Icons.person_add_alt_1_rounded,
                          size: 16,
                        ),
                        label: Text(
                          converting
                              ? 'Converting...'
                              : (isCustomer
                                  ? 'Convert to Customer'
                                  : 'Convert to Lead'),
                          style: GoogleFonts.inter(
                              fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: converting
                            ? null
                            : () async {
                                if (nameCtrl.text.trim().isEmpty) {
                                  setDlgState(() =>
                                      errMsg = 'Shop / client name is required.');
                                  return;
                                }
                                if (phoneCtrl.text.trim().isEmpty) {
                                  setDlgState(() => errMsg =
                                      'Phone number is required to convert.');
                                  return;
                                }
                                setDlgState(() {
                                  converting = true;
                                  errMsg = null;
                                });
                                final attP = context.read<AttendanceProvider>();
                                final ok = await attP.convertFieldShop(
                                  shopId: shop.id,
                                  target: target,
                                  shopName: nameCtrl.text,
                                  contactPerson: contactCtrl.text,
                                  clientPhone: phoneCtrl.text,
                                  address: addrCtrl.text,
                                  email: emailCtrl.text,
                                  notes: notesCtrl.text,
                                  branchId: selectedBranchId,
                                );
                                if (!ctx.mounted) return;
                                if (ok) {
                                  Navigator.pop(ctx, true);
                                } else {
                                  setDlgState(() {
                                    converting = false;
                                    errMsg = attP.errorMessage ??
                                        'Conversion failed.';
                                  });
                                }
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    nameCtrl.dispose();
    contactCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    addrCtrl.dispose();
    notesCtrl.dispose();

    if (okResult == true && mounted) {
      final leadP = context.read<LeadProvider>();
      leadP.fetchLeads();
      leadP.fetchCustomers();
      _loadShops();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isCustomer
              ? '"${shop.shopName}" converted to Customer!'
              : '"${shop.shopName}" converted to Lead!'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final attP = context.watch<AttendanceProvider>();
    final authUser = context.watch<AuthProvider>().currentUser;
    final employees = context.watch<EmployeeProvider>().employees;
    final canFilterByEmployee = authUser?.isSuperAdmin == true ||
        authUser?.isCompanyAdmin == true ||
        authUser?.isManager == true ||
        (authUser?.hasPermission('attendance.view_team_board') == true);
    final allShops = attP.fieldShops;

    final totalCount = allShops.length;
    final totalVisitsCount = allShops.fold<int>(
      0,
      (sum, s) => sum + (s.visitHistory.isNotEmpty ? s.visitHistory.length : s.visitCount),
    );
    final newCount = allShops.where((s) => s.crmStatus == 'VISITED').length;
    final leadCount = allShops.where((s) => s.crmStatus == 'LEAD').length;
    final customerCount =
        allShops.where((s) => s.crmStatus == 'CUSTOMER').length;

    final q = _searchQuery.trim().toLowerCase();
    final filtered = allShops.where((s) {
      if (_statusFilter != 'ALL' && s.crmStatus != _statusFilter) return false;
      if (q.isEmpty) return true;
      return s.shopName.toLowerCase().contains(q) ||
          s.contactPerson.toLowerCase().contains(q) ||
          s.clientPhone.toLowerCase().contains(q) ||
          s.address.toLowerCase().contains(q) ||
          s.notes.toLowerCase().contains(q) ||
          s.createdByName.toLowerCase().contains(q);
    }).toList();

    final isWide = MediaQuery.of(context).size.width >= 820;

    return Column(
      children: [
        // Consistent App-Wide Date Range Filter Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: DateRangeFilterBar(
            initialPreset: DatePreset.allTime,
            allTimeLast: true,
            onChanged: (dateFrom, dateTo) {
              setState(() {
                _dateFrom = dateFrom;
                _dateTo = dateTo;
              });
              _loadShops();
            },
          ),
        ),
        const SizedBox(height: 12),

        // Compact KPI Strip
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: isWide
              ? IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildStatItem('Total Clients', '$totalCount',
                            Icons.location_city_rounded, const Color(0xFF2563EB)),
                      ),
                      const VerticalDivider(
                          width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                      Expanded(
                        child: _buildStatItem('Total Client Visits', '$totalVisitsCount',
                            Icons.how_to_reg_rounded, const Color(0xFF0284C7)),
                      ),
                      const VerticalDivider(
                          width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                      Expanded(
                        child: _buildStatItem('Visited (New)', '$newCount',
                            Icons.fiber_new_rounded, const Color(0xFFD97706)),
                      ),
                      const VerticalDivider(
                          width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                      Expanded(
                        child: _buildStatItem(
                            'Converted to Lead',
                            '$leadCount',
                            Icons.person_add_alt_1_rounded,
                            const Color(0xFF7C3AED)),
                      ),
                      const VerticalDivider(
                          width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                      Expanded(
                        child: _buildStatItem(
                            'Converted to Customer',
                            '$customerCount',
                            Icons.verified_user_rounded,
                            const Color(0xFF059669)),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildStatItem(
                                'Total Clients',
                                '$totalCount',
                                Icons.location_city_rounded,
                                const Color(0xFF2563EB)),
                          ),
                          const VerticalDivider(
                              width: 1,
                              thickness: 1,
                              color: Color(0xFFE2E8F0)),
                          Expanded(
                            child: _buildStatItem(
                                'Total Visits',
                                '$totalVisitsCount',
                                Icons.how_to_reg_rounded,
                                const Color(0xFF0284C7)),
                          ),
                        ],
                      ),
                    ),
                    const Divider(
                        height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                    IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildStatItem(
                                'New',
                                '$newCount',
                                Icons.fiber_new_rounded,
                                const Color(0xFFD97706)),
                          ),
                          const VerticalDivider(
                              width: 1,
                              thickness: 1,
                              color: Color(0xFFE2E8F0)),
                          Expanded(
                            child: _buildStatItem(
                                'Leads',
                                '$leadCount',
                                Icons.person_add_alt_1_rounded,
                                const Color(0xFF7C3AED)),
                          ),
                          const VerticalDivider(
                              width: 1,
                              thickness: 1,
                              color: Color(0xFFE2E8F0)),
                          Expanded(
                            child: _buildStatItem(
                                'Customers',
                                '$customerCount',
                                Icons.verified_user_rounded,
                                const Color(0xFF059669)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 12),

        // Main Directory Container
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                // Toolbar: Search + Employee Filter (left) + Status Filters & Add Client (right)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  child: Builder(
                    builder: (_) {
                      final empIds = employees
                          .map((e) => e is Map ? (e['id']?.toString() ?? '') : '')
                          .where((id) => id.isNotEmpty)
                          .toSet();
                      final safeEmpVal = (_selectedEmployeeId == 'ALL' || empIds.contains(_selectedEmployeeId))
                          ? _selectedEmployeeId
                          : 'ALL';

                      final employeeDropdown = (canFilterByEmployee && employees.isNotEmpty)
                          ? Container(
                              width: isWide ? 185 : double.infinity,
                              height: 36,
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: safeEmpVal != 'ALL'
                                      ? const Color(0xFF2563EB)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: safeEmpVal,
                                  isExpanded: true,
                                  dropdownColor: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0F172A),
                                  ),
                                  icon: const Icon(Icons.arrow_drop_down,
                                      size: 18, color: Color(0xFF64748B)),
                                  items: [
                                    const DropdownMenuItem(
                                      value: 'ALL',
                                      child: Text('All Field Staff',
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                    ...employees.whereType<Map>().map((e) {
                                      final id = e['id']?.toString() ?? '';
                                      final nm = '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'.trim();
                                      return DropdownMenuItem(
                                        value: id,
                                        child: Text(
                                          nm.isNotEmpty ? nm : (e['email']?.toString() ?? 'Staff'),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    }),
                                  ],
                                  onChanged: (v) {
                                    setState(() => _selectedEmployeeId = v ?? 'ALL');
                                    _loadShops();
                                  },
                                ),
                              ),
                            )
                          : null;

                      if (isWide) {
                        return Row(
                          children: [
                            SizedBox(
                              width: 260,
                              height: 36,
                              child: _buildSearchInput(),
                            ),
                            if (employeeDropdown != null) ...[
                              const SizedBox(width: 8),
                              employeeDropdown,
                            ],
                            const Spacer(),
                            _buildFilterPill('All', 'ALL'),
                            const SizedBox(width: 6),
                            _buildFilterPill('Visited', 'VISITED'),
                            const SizedBox(width: 6),
                            _buildFilterPill('Lead', 'LEAD'),
                            const SizedBox(width: 6),
                            _buildFilterPill('Customer', 'CUSTOMER'),
                            const SizedBox(width: 10),
                            SizedBox(
                              height: 36,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                                onPressed: () => _showAddOrEditDialog(),
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: Text('Add Visit',
                                    style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700)),
                              ),
                            ),
                          ],
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: 36, child: _buildSearchInput()),
                          if (employeeDropdown != null) ...[
                            const SizedBox(height: 8),
                            employeeDropdown,
                          ],
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      _buildFilterPill('All', 'ALL'),
                                      const SizedBox(width: 6),
                                      _buildFilterPill('Visited', 'VISITED'),
                                      const SizedBox(width: 6),
                                      _buildFilterPill('Lead', 'LEAD'),
                                      const SizedBox(width: 6),
                                      _buildFilterPill('Customer', 'CUSTOMER'),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 34,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF2563EB),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(8)),
                                  ),
                                  onPressed: () => _showAddOrEditDialog(),
                                  icon:
                                      const Icon(Icons.add_rounded, size: 16),
                                  label: Text('Add',
                                      style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

                // List
                Expanded(
                  child: _isLoading && allShops.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  allShops.isEmpty
                                      ? 'No client visits recorded yet. Locations auto-save when field staff check in/out.'
                                      : 'No client visits match your current filter.',
                                  style: GoogleFonts.inter(
                                      fontSize: 13,
                                      color: const Color(0xFF64748B)),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _loadShops,
                              child: ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) => const Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: Color(0xFFF1F5F9)),
                                itemBuilder: (_, i) =>
                                    _buildShopRow(filtered[i], isWide),
                              ),
                            ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatItem(
      String label, String value, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  value,
                  style: GoogleFonts.robotoMono(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchInput() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (v) => setState(() => _searchQuery = v),
      style: GoogleFonts.inter(fontSize: 12.5),
      decoration: InputDecoration(
        hintText: 'Search client, site, phone, address...',
        hintStyle:
            GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
        prefixIcon: const Icon(Icons.search_rounded,
            size: 16, color: Color(0xFF64748B)),
        prefixIconConstraints: const BoxConstraints(minWidth: 34),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.clear_rounded,
                    size: 15, color: Color(0xFF64748B)),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
    );
  }

  Widget _buildFilterPill(String label, String value) {
    final active = _statusFilter == value;
    return InkWell(
      onTap: () => setState(() => _statusFilter = value),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _buildCrmStatusBadge(FieldShopModel shop) {
    Color color = const Color(0xFFD97706);
    String label = 'Visited';
    if (shop.crmStatus == 'CUSTOMER') {
      color = const Color(0xFF059669);
      label = 'Customer';
    } else if (shop.crmStatus == 'LEAD') {
      color = const Color(0xFF7C3AED);
      label = 'Lead';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildVisitStatusPill(String status) {
    Color color = const Color(0xFF059669);
    if (status == 'LATE') color = const Color(0xFFD97706);
    if (status == 'OUT_OF_FENCE') color = const Color(0xFFDC2626);
    if (status == 'ACTIVE') color = const Color(0xFF0284C7);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        status,
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildShopRow(FieldShopModel shop, bool isWide) {
    final authUser = context.read<AuthProvider>().currentUser;
    final canCreateQuotation = authUser?.isSuperAdmin == true ||
        authUser?.isCompanyAdmin == true ||
        (authUser?.hasPermission('quotations.create') == true);
    final canCreateBill = authUser?.isSuperAdmin == true ||
        authUser?.isCompanyAdmin == true ||
        (authUser?.hasAnyPermission([
              'invoices.create',
              'billing.create',
              'quotations.convert_to_invoice',
            ]) ==
            true);
    final lastVisitedStr = shop.lastVisitedAt != null
        ? DateFormat('dd MMM yyyy, hh:mm a')
            .format(shop.lastVisitedAt!.toLocal())
        : '--';
    final hasCoords = shop.latitude != null && shop.longitude != null;

    final actionBar = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (canCreateQuotation)
          SizedBox(
            height: 34,
            child: ElevatedButton.icon(
              onPressed: () => _openBillingForm(shop, isBill: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.description_outlined, size: 15),
              label: Text('Create Quotation',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        if (canCreateBill)
          SizedBox(
            height: 34,
            child: ElevatedButton.icon(
              onPressed: () => _openBillingForm(shop, isBill: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.receipt_long_outlined, size: 15),
              label: Text('Create Bill',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        if (!shop.isConvertedToLead && !shop.isConvertedToCustomer)
          SizedBox(
            height: 34,
            child: ElevatedButton.icon(
              onPressed: () => _showConvertDialog(shop, 'lead'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C3AED),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
              label: Text('Convert to Lead',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        if (!shop.isConvertedToCustomer)
          SizedBox(
            height: 34,
            child: ElevatedButton.icon(
              onPressed: () => _showConvertDialog(shop, 'customer'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.verified_user_outlined, size: 15),
              label: Text('Convert to Customer',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        if (hasCoords)
          SizedBox(
            height: 34,
            child: OutlinedButton.icon(
              onPressed: () => _openGoogleMaps(shop.latitude!, shop.longitude!),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF2563EB),
                side: const BorderSide(color: Color(0xFFBFDBFE)),
                backgroundColor: const Color(0xFFEFF6FF),
                padding: const EdgeInsets.symmetric(horizontal: 11),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.map_outlined, size: 15),
              label: Text('Map',
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        SizedBox(
          height: 34,
          child: OutlinedButton.icon(
            onPressed: () => _showAddOrEditDialog(existing: shop),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF334155),
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              backgroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.edit_outlined, size: 15),
            label: Text('Edit',
                style: GoogleFonts.inter(
                    fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
        SizedBox(
          height: 34,
          child: OutlinedButton.icon(
            onPressed: () => _confirmDelete(shop),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              side: const BorderSide(color: Color(0xFFFECACA)),
              backgroundColor: const Color(0xFFFEF2F2),
              padding: const EdgeInsets.symmetric(horizontal: 11),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 15),
            label: Text('Delete',
                style: GoogleFonts.inter(
                    fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: ValueKey('shop_${shop.id}'),
        backgroundColor: const Color(0xFFFAFCFF),
        collapsedBackgroundColor: Colors.white,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.storefront_rounded,
              size: 18, color: Color(0xFF2563EB)),
        ),
        title: isWide
            ? Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                shop.shopName,
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (shop.contactPerson.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              Text(
                                '• ${shop.contactPerson}',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF475569),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            if (shop.clientPhone.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              Text(
                                shop.clientPhone,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF2563EB),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (shop.address.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              shop.address,
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                color: const Color(0xFF64748B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: const Color(0xFF7DD3FC)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.repeat_rounded,
                                  size: 12, color: Color(0xFF0369A1)),
                              const SizedBox(width: 4),
                              Text(
                                '${shop.visitHistory.isNotEmpty ? shop.visitHistory.length : shop.visitCount} ${(shop.visitHistory.isNotEmpty ? shop.visitHistory.length : shop.visitCount) == 1 ? 'Visit' : 'Visits'}',
                                style: GoogleFonts.robotoMono(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0369A1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          lastVisitedStr,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _buildCrmStatusBadge(shop),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          shop.shopName,
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildCrmStatusBadge(shop),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      if (shop.contactPerson.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.badge_outlined,
                              size: 14, color: Color(0xFF475569)),
                          const SizedBox(width: 4),
                          Text(
                            'Contact: ${shop.contactPerson}',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    if (shop.clientPhone.isNotEmpty)
                        Text(
                          shop.clientPhone,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF2563EB),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          '${shop.visitHistory.isNotEmpty ? shop.visitHistory.length : shop.visitCount} ${(shop.visitHistory.isNotEmpty ? shop.visitHistory.length : shop.visitCount) == 1 ? 'Visit' : 'Visits'}',
                          style: GoogleFonts.robotoMono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0369A1),
                          ),
                        ),
                      ),
                      Text(
                        lastVisitedStr,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
        children: [
          const Divider(height: 12, color: Color(0xFFE2E8F0)),
          // Shop Summary + Standard Action Buttons
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (shop.contactPerson.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.badge_outlined,
                              size: 14, color: Color(0xFF475569)),
                          const SizedBox(width: 4),
                          Text(
                            'Contact: ${shop.contactPerson}',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    if (shop.clientPhone.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.phone_outlined,
                              size: 14, color: Color(0xFF475569)),
                          const SizedBox(width: 5),
                          SelectableText(
                            shop.clientPhone,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                    if (shop.address.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on_outlined,
                              size: 14, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              shop.address,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (shop.createdByName.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.person_outline_rounded,
                              size: 14, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Text(
                            'First visited by ${shop.createdByName}',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (shop.notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color:
                              const Color(0xFFF59E0B).withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      'Shop Note: ${shop.notes}',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF78350F),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                actionBar,
              ],
            ),
          ),

          // Visit History Timeline (Visited Employees, Date, Time, Status, Notes)
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.history_rounded,
                          size: 15, color: Color(0xFF0284C7)),
                      const SizedBox(width: 6),
                      Text(
                        'EMPLOYEE VISIT HISTORY (${shop.visitHistory.length})',
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                if (shop.visitHistory.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'No employee check-in/out logs linked to this shop yet.',
                      style: GoogleFonts.inter(
                          fontSize: 12, color: const Color(0xFF94A3B8)),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: shop.visitHistory.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (_, idx) {
                      final v = shop.visitHistory[idx];
                      final inStr = v.checkInTime != null
                          ? DateFormat('hh:mm a')
                              .format(v.checkInTime!.toLocal())
                          : '--';
                      final outStr = v.checkOutTime != null
                          ? DateFormat('hh:mm a')
                              .format(v.checkOutTime!.toLocal())
                          : (v.checkInTime != null ? 'Active' : '--');
                      final cleanedNote = v.notes
                          .replaceAll(
                            RegExp(r'Check-out note:\s*', caseSensitive: false),
                            'Check-Out: ',
                          )
                          .trim();

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        child: isWide
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 12,
                                          backgroundColor:
                                              const Color(0xFFEFF6FF),
                                          child: Text(
                                            v.employeeName.isNotEmpty
                                                ? v.employeeName[0]
                                                    .toUpperCase()
                                                : '?',
                                            style: GoogleFonts.inter(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFF2563EB),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            v.employeeName,
                                            style: GoogleFonts.inter(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF0F172A),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      '${v.date}  •  $inStr → $outStr (${v.workingHours.toStringAsFixed(1)}h)',
                                      style: GoogleFonts.robotoMono(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      cleanedNote.isNotEmpty
                                          ? cleanedNote
                                          : '—',
                                      style: GoogleFonts.inter(
                                        fontSize: 11.5,
                                        color: cleanedNote.isNotEmpty
                                            ? const Color(0xFF78350F)
                                            : const Color(0xFF94A3B8),
                                        fontWeight: cleanedNote.isNotEmpty
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildVisitStatusPill(v.status),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          v.employeeName,
                                          style: GoogleFonts.inter(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                      _buildVisitStatusPill(v.status),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${v.date}  •  $inStr → $outStr (${v.workingHours.toStringAsFixed(1)}h)',
                                    style: GoogleFonts.robotoMono(
                                      fontSize: 11,
                                      color: const Color(0xFF475569),
                                    ),
                                  ),
                                  if (cleanedNote.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      cleanedNote,
                                      style: GoogleFonts.inter(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF78350F),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
