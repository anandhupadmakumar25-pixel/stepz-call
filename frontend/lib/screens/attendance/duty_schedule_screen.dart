import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/duty_schedule_model.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/employee_provider.dart';
import '../../providers/lead_provider.dart';

class DutyScheduleScreen extends StatefulWidget {
  const DutyScheduleScreen({super.key});

  @override
  State<DutyScheduleScreen> createState() => _DutyScheduleScreenState();
}

class _DutyScheduleScreenState extends State<DutyScheduleScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _stateFilter = 'ALL'; // ALL, ACTIVE, UPCOMING, COMPLETED, CANCELLED
  String _selectedBranchId = 'ALL';
  bool _isLoading = false;

  static const List<Map<String, String>> _tempPermissionOptions = [
    {'key': 'attendance.field_visit', 'label': 'Client Visits & GPS Check-In'},
    {'key': 'leads.create', 'label': 'Create Leads'},
    {'key': 'leads.edit', 'label': 'Edit Leads'},
    {'key': 'quotations.create', 'label': 'Create Quotations'},
    {'key': 'quotations.view', 'label': 'View Quotations'},
    {'key': 'invoices.view', 'label': 'View Bills / Invoices'},
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    final attP = context.read<AttendanceProvider>();
    final empP = context.read<EmployeeProvider>();
    final leadP = context.read<LeadProvider>();
    await Future.wait([
      attP.fetchDutySchedules(branchId: _selectedBranchId),
      empP.fetchEmployees(status: 'active'),
      leadP.fetchBranches(),
    ]);
    if (mounted) setState(() => _isLoading = false);
  }

  String _fmtDate(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return DateFormat('dd MMM yyyy').format(dt);
  }

  Future<void> _openScheduleDialog({DutyScheduleModel? existing}) async {
    final isEdit = existing != null;
    final employees = context.read<EmployeeProvider>().employees.whereType<Map>().toList();

    final Set<String> selectedEmpIds = isEdit ? {existing.employeeId} : <String>{};
    String dutyMode = existing?.dutyMode ?? 'FIELD_STAFF';
    DateTime startDate = existing != null
        ? (DateTime.tryParse(existing.startDate) ?? DateTime.now())
        : DateTime.now();
    DateTime endDate = existing != null
        ? (DateTime.tryParse(existing.endDate) ?? DateTime.now())
        : DateTime.now();
    final Set<String> selectedPerms = existing != null
        ? Set<String>.from(existing.effectivePermissions)
        : {'attendance.field_visit'};
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String empSearch = '';
    String? errMsg;
    bool saving = false;

    final fmtApi = DateFormat('yyyy-MM-dd');
    final fmtDisp = DateFormat('dd MMM yyyy');

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final filteredEmps = employees.where((e) {
            if (empSearch.trim().isEmpty) return true;
            final q = empSearch.trim().toLowerCase();
            final nm = '${e['first_name'] ?? ''} ${e['last_name'] ?? ''} ${e['email'] ?? ''}'.toLowerCase();
            return nm.contains(q);
          }).toList();

          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540, maxHeight: 720),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 14, 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.event_available_rounded,
                              size: 20, color: Color(0xFF2563EB)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEdit ? 'Edit Duty Schedule' : 'Schedule Staff Duty & Permissions',
                                style: GoogleFonts.inter(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                'Staff will be notified immediately with dates & duty mode',
                                style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF64748B)),
                          onPressed: saving ? null : () => Navigator.pop(ctx, false),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),

                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Employee Picker
                          Text(
                            isEdit ? 'Employee' : 'Select Employee(s) *',
                            style: GoogleFonts.inter(
                                fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          if (isEdit)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Text(
                                existing.employeeName,
                                style: GoogleFonts.inter(
                                    fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                              ),
                            )
                          else ...[
                            TextField(
                              onChanged: (v) => setDlg(() => empSearch = v),
                              style: GoogleFonts.inter(fontSize: 12.5),
                              decoration: InputDecoration(
                                hintText: 'Search staff by name or email...',
                                prefixIcon: const Icon(Icons.search_rounded, size: 17),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              constraints: const BoxConstraints(maxHeight: 150),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: filteredEmps.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text('No active staff found.',
                                          style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
                                    )
                                  : ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: filteredEmps.length,
                                      itemBuilder: (_, idx) {
                                        final e = filteredEmps[idx];
                                        final id = e['id']?.toString() ?? '';
                                        final nm = '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'.trim();
                                        final deptMode = (e['department_attendance_mode'] ?? 'GEOFENCE').toString();
                                        final checked = selectedEmpIds.contains(id);
                                        return CheckboxListTile(
                                          dense: true,
                                          controlAffinity: ListTileControlAffinity.leading,
                                          value: checked,
                                          onChanged: (v) {
                                            setDlg(() {
                                              errMsg = null;
                                              if (v == true) {
                                                selectedEmpIds.add(id);
                                              } else {
                                                selectedEmpIds.remove(id);
                                              }
                                            });
                                          },
                                          title: Text(
                                            nm.isNotEmpty ? nm : (e['email']?.toString() ?? 'Staff'),
                                            style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
                                          ),
                                          subtitle: Text(
                                            '${e['branch_name'] ?? 'No Branch'} • ${deptMode == 'FIELD_STAFF' ? 'Field Staff' : 'Office Staff'}',
                                            style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF64748B)),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],

                          const SizedBox(height: 14),
                          // Duty Mode
                          Text(
                            'Scheduled Duty Mode *',
                            style: GoogleFonts.inter(
                                fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: _buildModeOption(
                                  label: 'Field Duty',
                                  subtitle: 'Dynamic GPS & Client Visits',
                                  icon: Icons.directions_car_filled_rounded,
                                  selected: dutyMode == 'FIELD_STAFF',
                                  color: const Color(0xFF0284C7),
                                  onTap: () => setDlg(() {
                                    dutyMode = 'FIELD_STAFF';
                                    selectedPerms.add('attendance.field_visit');
                                  }),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _buildModeOption(
                                  label: 'Office Duty',
                                  subtitle: 'Branch Geofence Check-In',
                                  icon: Icons.apartment_rounded,
                                  selected: dutyMode == 'GEOFENCE',
                                  color: const Color(0xFF7C3AED),
                                  onTap: () => setDlg(() {
                                    dutyMode = 'GEOFENCE';
                                    selectedPerms.remove('attendance.field_visit');
                                  }),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),
                          // Date Range + Quick Chips
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Schedule Dates *',
                                style: GoogleFonts.inter(
                                    fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                              ),
                              Wrap(
                                spacing: 6,
                                children: [
                                  _quickDateChip('Today', () {
                                    final t = DateTime.now();
                                    setDlg(() {
                                      startDate = t;
                                      endDate = t;
                                    });
                                  }),
                                  _quickDateChip('Tomorrow', () {
                                    final t = DateTime.now().add(const Duration(days: 1));
                                    setDlg(() {
                                      startDate = t;
                                      endDate = t;
                                    });
                                  }),
                                  _quickDateChip('7 Days', () {
                                    final t = DateTime.now();
                                    setDlg(() {
                                      startDate = t;
                                      endDate = t.add(const Duration(days: 6));
                                    });
                                  }),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: ctx,
                                      initialDate: startDate,
                                      firstDate: DateTime(2024),
                                      lastDate: DateTime(2035),
                                    );
                                    if (picked != null) {
                                      setDlg(() {
                                        startDate = picked;
                                        if (endDate.isBefore(startDate)) endDate = startDate;
                                      });
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.calendar_today_rounded, size: 15, color: Color(0xFF2563EB)),
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('Start Date',
                                                style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B))),
                                            Text(fmtDisp.format(startDate),
                                                style: GoogleFonts.inter(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: const Color(0xFF0F172A))),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: ctx,
                                      initialDate: endDate.isBefore(startDate) ? startDate : endDate,
                                      firstDate: startDate,
                                      lastDate: DateTime(2035),
                                    );
                                    if (picked != null) {
                                      setDlg(() => endDate = picked);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.event_rounded, size: 15, color: Color(0xFF2563EB)),
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('End Date',
                                                style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B))),
                                            Text(fmtDisp.format(endDate),
                                                style: GoogleFonts.inter(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: const Color(0xFF0F172A))),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),
                          // Temporary Permissions
                          Text(
                            'Temporary Extra Permissions (Active only during scheduled dates)',
                            style: GoogleFonts.inter(
                                fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _tempPermissionOptions.map((opt) {
                              final key = opt['key']!;
                              final label = opt['label']!;
                              final selected = selectedPerms.contains(key);
                              final locked = dutyMode == 'FIELD_STAFF' && key == 'attendance.field_visit';
                              return FilterChip(
                                label: Text(
                                  label,
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                    color: selected ? const Color(0xFF1E3A8A) : const Color(0xFF334155),
                                  ),
                                ),
                                selected: selected,
                                selectedColor: const Color(0xFFDBEAFE),
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                    color: selected ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0)),
                                onSelected: locked
                                    ? null
                                    : (v) {
                                        setDlg(() {
                                          if (v) {
                                            selectedPerms.add(key);
                                          } else {
                                            selectedPerms.remove(key);
                                          }
                                        });
                                      },
                              );
                            }).toList(),
                          ),

                          const SizedBox(height: 14),
                          TextField(
                            controller: notesCtrl,
                            maxLines: 2,
                            style: GoogleFonts.inter(fontSize: 12.5),
                            decoration: InputDecoration(
                              labelText: 'Duty Note / Instructions (Sent in staff notification)',
                              hintText: 'e.g. Client visits in Kakkanad area, collect feedback...',
                              prefixIcon: const Icon(Icons.notes_rounded, size: 18),
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),

                          if (errMsg != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFCA5A5)),
                              ),
                              child: Text(
                                errMsg!,
                                style: GoogleFonts.inter(
                                    fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFFDC2626)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: saving ? null : () => Navigator.pop(ctx, false),
                          child: Text('Cancel',
                              style: GoogleFonts.inter(
                                  color: const Color(0xFF64748B), fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.notifications_active_outlined, size: 16),
                          label: Text(
                            saving
                                ? 'Saving...'
                                : (isEdit ? 'Save & Notify Staff' : 'Schedule & Notify Staff'),
                            style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          onPressed: saving
                              ? null
                              : () async {
                                  if (!isEdit && selectedEmpIds.isEmpty) {
                                    setDlg(() => errMsg = 'Please select at least one employee.');
                                    return;
                                  }
                                  setDlg(() {
                                    saving = true;
                                    errMsg = null;
                                  });
                                  final attP = context.read<AttendanceProvider>();
                                  final ok = isEdit
                                      ? await attP.updateDutySchedule(
                                          scheduleId: existing.id,
                                          dutyMode: dutyMode,
                                          startDate: fmtApi.format(startDate),
                                          endDate: fmtApi.format(endDate),
                                          extraPermissions: selectedPerms.toList(),
                                          notes: notesCtrl.text,
                                        )
                                      : await attP.createDutySchedule(
                                          employeeIds: selectedEmpIds.toList(),
                                          dutyMode: dutyMode,
                                          startDate: fmtApi.format(startDate),
                                          endDate: fmtApi.format(endDate),
                                          extraPermissions: selectedPerms.toList(),
                                          notes: notesCtrl.text,
                                        );
                                  if (!ctx.mounted) return;
                                  if (ok) {
                                    Navigator.pop(ctx, true);
                                  } else {
                                    setDlg(() {
                                      saving = false;
                                      errMsg = attP.errorMessage ?? 'Failed to save schedule.';
                                    });
                                  }
                                },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    notesCtrl.dispose();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEdit
              ? 'Duty schedule updated and staff notified.'
              : 'Duty scheduled and staff notified.'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    }
  }

  Future<void> _confirmCancel(DutyScheduleModel s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('Cancel Duty Schedule?',
            style: GoogleFonts.inter(fontSize: 15.5, fontWeight: FontWeight.w800)),
        content: Text(
          'Cancel ${s.isFieldDuty ? 'Field Duty' : 'Office Duty'} for ${s.employeeName} (${_fmtDate(s.startDate)} – ${_fmtDate(s.endDate)})? They will be notified and reverted to their regular mode.',
          style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Schedule'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      final ok = await context.read<AttendanceProvider>().cancelDutySchedule(s.id);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Schedule cancelled and staff notified.'),
            backgroundColor: Color(0xFF059669),
          ),
        );
      }
    }
  }

  Widget _quickDateChip(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(fontSize: 10.5, fontWeight: FontWeight.w700, color: const Color(0xFF1D4ED8)),
        ),
      ),
    );
  }

  Widget _buildModeOption({
    required String label,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.08) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: selected ? color : const Color(0xFFE2E8F0), width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19, color: selected ? color : const Color(0xFF64748B)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: selected ? color : const Color(0xFF0F172A))),
                  Text(subtitle,
                      style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attP = context.watch<AttendanceProvider>();
    final branches = context.watch<LeadProvider>().branches;
    final allSchedules = attP.dutySchedules;

    final activeCount = allSchedules.where((s) => s.isActive).length;
    final upcomingCount = allSchedules.where((s) => s.isUpcoming).length;
    final fieldActiveCount = allSchedules.where((s) => s.isActive && s.isFieldDuty).length;
    final completedCount = allSchedules.where((s) => s.isCompleted).length;

    final q = _searchQuery.trim().toLowerCase();
    final filtered = allSchedules.where((s) {
      if (_stateFilter != 'ALL' && s.liveState != _stateFilter) return false;
      if (q.isEmpty) return true;
      return s.employeeName.toLowerCase().contains(q) ||
          s.employeeEmail.toLowerCase().contains(q) ||
          s.employeeBranchName.toLowerCase().contains(q) ||
          s.notes.toLowerCase().contains(q);
    }).toList();

    final isWide = MediaQuery.of(context).size.width >= 820;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Padding(
        padding: EdgeInsets.all(isWide ? 20 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Page Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.event_available_rounded,
                      size: 22, color: Color(0xFF2563EB)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Duty & Permission Schedule',
                        style: GoogleFonts.inter(
                          fontSize: isWide ? 20 : 17,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Schedule temporary Field Duty or Office Duty dates with automatic check-in/out switching & staff notifications',
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _loadAll,
                  icon: const Icon(Icons.refresh_rounded, color: Color(0xFF475569)),
                ),
                const SizedBox(width: 4),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _openScheduleDialog(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text('Schedule Duty',
                      style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // KPI Strip
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(child: _buildKpi('Active Today', '$activeCount', Icons.play_circle_outline_rounded, const Color(0xFF059669))),
                    const VerticalDivider(width: 1, color: Color(0xFFE2E8F0)),
                    Expanded(child: _buildKpi('On Field Duty', '$fieldActiveCount', Icons.directions_car_filled_rounded, const Color(0xFF0284C7))),
                    const VerticalDivider(width: 1, color: Color(0xFFE2E8F0)),
                    Expanded(child: _buildKpi('Upcoming', '$upcomingCount', Icons.schedule_rounded, const Color(0xFFD97706))),
                    const VerticalDivider(width: 1, color: Color(0xFFE2E8F0)),
                    Expanded(child: _buildKpi('Completed', '$completedCount', Icons.check_circle_outline_rounded, const Color(0xFF64748B))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Main Table Card
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: isWide
                          ? Row(
                              children: [
                                SizedBox(
                                  width: 240,
                                  height: 36,
                                  child: TextField(
                                    controller: _searchCtrl,
                                    onChanged: (v) => setState(() => _searchQuery = v),
                                    textAlignVertical: TextAlignVertical.center,
                                    style: GoogleFonts.inter(fontSize: 12.5),
                                    decoration: InputDecoration(
                                      hintText: 'Search staff, branch, note...',
                                      prefixIcon: const Icon(Icons.search_rounded, size: 16),
                                      isDense: true,
                                      filled: true,
                                      fillColor: const Color(0xFFF8FAFC),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                      enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                    ),
                                  ),
                                ),
                                if (branches.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    height: 36,
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        value: _selectedBranchId,
                                        dropdownColor: Colors.white,
                                        style: GoogleFonts.inter(
                                            fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                                        items: [
                                          const DropdownMenuItem(value: 'ALL', child: Text('All Branches')),
                                          ...branches.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))),
                                        ],
                                        onChanged: (v) {
                                          setState(() => _selectedBranchId = v ?? 'ALL');
                                          _loadAll();
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                                const Spacer(),
                                _buildStatePill('All', 'ALL'),
                                const SizedBox(width: 6),
                                _buildStatePill('Active', 'ACTIVE'),
                                const SizedBox(width: 6),
                                _buildStatePill('Upcoming', 'UPCOMING'),
                                const SizedBox(width: 6),
                                _buildStatePill('Completed', 'COMPLETED'),
                                const SizedBox(width: 6),
                                _buildStatePill('Cancelled', 'CANCELLED'),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: 36,
                                  child: TextField(
                                    controller: _searchCtrl,
                                    onChanged: (v) => setState(() => _searchQuery = v),
                                    textAlignVertical: TextAlignVertical.center,
                                    style: GoogleFonts.inter(fontSize: 12.5),
                                    decoration: InputDecoration(
                                      hintText: 'Search staff, branch, note...',
                                      prefixIcon: const Icon(Icons.search_rounded, size: 16),
                                      isDense: true,
                                      filled: true,
                                      fillColor: const Color(0xFFF8FAFC),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                      enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                    ),
                                  ),
                                ),
                                if (branches.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    height: 36,
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        value: _selectedBranchId,
                                        isExpanded: true,
                                        dropdownColor: Colors.white,
                                        style: GoogleFonts.inter(
                                            fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                                        items: [
                                          const DropdownMenuItem(value: 'ALL', child: Text('All Branches')),
                                          ...branches.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))),
                                        ],
                                        onChanged: (v) {
                                          setState(() => _selectedBranchId = v ?? 'ALL');
                                          _loadAll();
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      _buildStatePill('All', 'ALL'),
                                      const SizedBox(width: 6),
                                      _buildStatePill('Active', 'ACTIVE'),
                                      const SizedBox(width: 6),
                                      _buildStatePill('Upcoming', 'UPCOMING'),
                                      const SizedBox(width: 6),
                                      _buildStatePill('Completed', 'COMPLETED'),
                                      const SizedBox(width: 6),
                                      _buildStatePill('Cancelled', 'CANCELLED'),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    Expanded(
                      child: _isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : filtered.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.event_note_rounded, size: 42, color: Color(0xFFCBD5E1)),
                                      const SizedBox(height: 10),
                                      Text('No duty schedules found',
                                          style: GoogleFonts.inter(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF475569))),
                                      const SizedBox(height: 4),
                                      Text('Click "Schedule Duty" to assign Field or Office duty dates.',
                                          style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8))),
                                    ],
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                                  itemBuilder: (_, idx) => _buildScheduleCard(filtered[idx]),
                                ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpi(String label, String value, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 10.5, fontWeight: FontWeight.w600, color: const Color(0xFF64748B)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                Text(value,
                    style: GoogleFonts.robotoMono(
                        fontSize: 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatePill(String label, String state) {
    final active = _stateFilter == state;
    return InkWell(
      onTap: () => setState(() => _stateFilter = state),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0)),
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

  Widget _buildScheduleCard(DutyScheduleModel s) {
    Color stateColor = const Color(0xFF64748B);
    String stateLabel = s.liveState;
    if (s.isActive) {
      stateColor = const Color(0xFF059669);
      stateLabel = 'ACTIVE TODAY';
    } else if (s.isUpcoming) {
      stateColor = const Color(0xFFD97706);
      stateLabel = 'UPCOMING';
    } else if (s.isCancelled) {
      stateColor = const Color(0xFFDC2626);
      stateLabel = 'CANCELLED';
    }

    final modeColor = s.isFieldDuty ? const Color(0xFF0284C7) : const Color(0xFF7C3AED);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: s.isCancelled ? const Color(0xFFFAFAFA) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: s.isActive ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: modeColor.withValues(alpha: 0.12),
                child: Icon(
                  s.isFieldDuty ? Icons.directions_car_filled_rounded : Icons.apartment_rounded,
                  size: 17,
                  color: modeColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            s.employeeName,
                            style: GoogleFonts.inter(
                                fontSize: 13.5, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: modeColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            s.isFieldDuty ? 'Field Duty' : 'Office Duty',
                            style: GoogleFonts.inter(fontSize: 10.5, fontWeight: FontWeight.w700, color: modeColor),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        '${_fmtDate(s.startDate)} → ${_fmtDate(s.endDate)}',
                        if (s.employeeBranchName.isNotEmpty) s.employeeBranchName,
                        if (s.employeeDepartmentName.isNotEmpty) s.employeeDepartmentName,
                      ].join(' • '),
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: stateColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: stateColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  stateLabel,
                  style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, color: stateColor),
                ),
              ),
            ],
          ),
          if (s.effectivePermissions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: s.effectivePermissions
                  .map((p) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          p,
                          style: GoogleFonts.robotoMono(
                              fontSize: 10, fontWeight: FontWeight.w600, color: const Color(0xFF334155)),
                        ),
                      ))
                  .toList(),
            ),
          ],
          if (s.notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Note: ${s.notes}',
              style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF475569)),
            ),
          ],
          if (!s.isCancelled && !s.isCompleted) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(
                  height: 34,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF334155),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _openScheduleDialog(existing: s),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: Text('Edit', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 34,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      backgroundColor: const Color(0xFFFEF2F2),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _confirmCancel(s),
                    icon: const Icon(Icons.cancel_outlined, size: 15),
                    label: Text('Cancel Duty', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
