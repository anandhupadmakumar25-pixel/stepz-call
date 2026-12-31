import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass/animated_status_badge.dart';
import '../../models/attendance_model.dart';
import '../../providers/attendance_provider.dart';

class EmployeeAttendanceDetailScreen extends StatefulWidget {
  final List<AttendanceModel> sessions;

  const EmployeeAttendanceDetailScreen({
    super.key,
    required this.sessions,
  });

  @override
  State<EmployeeAttendanceDetailScreen> createState() =>
      _EmployeeAttendanceDetailScreenState();
}

class _EmployeeAttendanceDetailScreenState
    extends State<EmployeeAttendanceDetailScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _expandAll = false;
  int _expansionEpoch = 0;

  late List<AttendanceModel> _sessions;
  bool _isLoadingRecords = false;

  // Date range mode: DAY, MONTH, CUSTOM, ALL
  String _dateMode = 'DAY';
  late DateTime _selectedDay;
  late DateTime _selectedMonth; // year + month
  DateTimeRange? _customRange;

  // Attribute filters
  String _selectedPlace = 'ALL';
  String _selectedStatus = 'ALL';

  // Keep employee metadata even when a filtered date range has 0 records
  late final String _empId;
  late final String _empName;
  late final String _empDept;
  late final String _empBranch;
  late final bool _empIsFieldStaff;

  @override
  void initState() {
    super.initState();
    _sessions = List<AttendanceModel>.from(widget.sessions);
    final first = _sessions.isNotEmpty ? _sessions.first : null;
    _empId = first?.userId ?? '';
    _empName = first?.userName ?? 'Employee';
    _empDept = (first?.departmentName.isNotEmpty == true)
        ? first!.departmentName
        : 'General';
    _empBranch = (first?.matchedBranchName.isNotEmpty == true)
        ? first!.matchedBranchName
        : 'HQ';
    _empIsFieldStaff = first?.isFieldStaffMode ?? false;

    final parsedInitial =
        first != null ? DateTime.tryParse(first.date) : null;
    _selectedDay = parsedInitial ?? DateTime.now();
    _selectedMonth = DateTime(_selectedDay.year, _selectedDay.month, 1);
    _customRange = DateTimeRange(
      start: _selectedDay.subtract(const Duration(days: 6)),
      end: _selectedDay,
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchByDateMode() async {
    if (_empId.isEmpty) return;
    setState(() => _isLoadingRecords = true);
    final attP = context.read<AttendanceProvider>();
    List<AttendanceModel> fetched = [];

    if (_dateMode == 'DAY') {
      fetched = await attP.fetchEmployeeRecords(
        userId: _empId,
        date: DateFormat('yyyy-MM-dd').format(_selectedDay),
      );
    } else if (_dateMode == 'MONTH') {
      final firstDay = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
      final lastDay = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0);
      fetched = await attP.fetchEmployeeRecords(
        userId: _empId,
        dateFrom: DateFormat('yyyy-MM-dd').format(firstDay),
        dateTo: DateFormat('yyyy-MM-dd').format(lastDay),
      );
    } else if (_dateMode == 'CUSTOM' && _customRange != null) {
      fetched = await attP.fetchEmployeeRecords(
        userId: _empId,
        dateFrom: DateFormat('yyyy-MM-dd').format(_customRange!.start),
        dateTo: DateFormat('yyyy-MM-dd').format(_customRange!.end),
      );
    } else {
      // ALL TIME
      fetched = await attP.fetchEmployeeRecords(
        userId: _empId,
        dateFrom: '2020-01-01',
        dateTo: '2099-12-31',
      );
    }

    if (!mounted) return;
    setState(() {
      _sessions = fetched;
      _selectedPlace = 'ALL';
      _isLoadingRecords = false;
      _expansionEpoch++;
    });
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        _dateMode = 'DAY';
        _selectedDay = picked;
      });
      await _fetchByDateMode();
    }
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 6)),
            end: DateTime.now(),
          ),
    );
    if (picked != null) {
      setState(() {
        _dateMode = 'CUSTOM';
        _customRange = picked;
      });
      await _fetchByDateMode();
    }
  }

  Future<void> _shiftMonth(int delta) async {
    setState(() {
      _dateMode = 'MONTH';
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta, 1);
    });
    await _fetchByDateMode();
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    final uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _callPhone(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (clean.isEmpty) return;
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  List<String> _parseFormattedNotes(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return [];
    return text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
  }

  String _sessionPlaceLabel(AttendanceModel rec) {
    if (rec.checkInShopName.trim().isNotEmpty) return rec.checkInShopName.trim();
    if (rec.checkOutShopName.trim().isNotEmpty) return rec.checkOutShopName.trim();
    if (rec.checkInAddress.trim().isNotEmpty) return rec.checkInAddress.trim();
    if (rec.checkOutAddress.trim().isNotEmpty) return rec.checkOutAddress.trim();
    return '';
  }

  String _effectiveStatus(AttendanceModel rec) {
    if (rec.checkInTime != null && rec.checkOutTime == null) return 'ACTIVE';
    return rec.status;
  }

  String _activePeriodLabel() {
    if (_dateMode == 'DAY') return DateFormat('yyyy-MM-dd').format(_selectedDay);
    if (_dateMode == 'MONTH') return DateFormat('MMMM yyyy').format(_selectedMonth);
    if (_dateMode == 'CUSTOM' && _customRange != null) {
      return '${DateFormat('dd MMM').format(_customRange!.start)} – ${DateFormat('dd MMM yyyy').format(_customRange!.end)}';
    }
    return 'All Time';
  }

  @override
  Widget build(BuildContext context) {
    // Build dynamic list of unique places/clients from loaded sessions
    final uniquePlacesList = <String>[];
    final seenPlacesLower = <String>{};
    for (final s in _sessions) {
      final p = _sessionPlaceLabel(s);
      if (p.isNotEmpty && seenPlacesLower.add(p.toLowerCase())) {
        uniquePlacesList.add(p);
      }
    }
    uniquePlacesList.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final safePlace = (_selectedPlace == 'ALL' || uniquePlacesList.contains(_selectedPlace))
        ? _selectedPlace
        : 'ALL';

    final q = _searchQuery.trim().toLowerCase();
    final filteredEntries = <MapEntry<int, AttendanceModel>>[];
    for (int i = 0; i < _sessions.length; i++) {
      final s = _sessions[i];
      if (safePlace != 'ALL') {
        final placeMatch = s.checkInShopName.trim().toLowerCase() == safePlace.toLowerCase() ||
            s.checkOutShopName.trim().toLowerCase() == safePlace.toLowerCase() ||
            s.checkInAddress.trim().toLowerCase() == safePlace.toLowerCase() ||
            s.checkOutAddress.trim().toLowerCase() == safePlace.toLowerCase();
        if (!placeMatch) continue;
      }
      if (_selectedStatus != 'ALL') {
        if (_effectiveStatus(s) != _selectedStatus) continue;
      }
      if (q.isNotEmpty) {
        final textMatch = s.checkInShopName.toLowerCase().contains(q) ||
            s.checkOutShopName.toLowerCase().contains(q) ||
            s.checkInClientPhone.toLowerCase().contains(q) ||
            s.checkOutClientPhone.toLowerCase().contains(q) ||
            s.checkInAddress.toLowerCase().contains(q) ||
            s.checkOutAddress.toLowerCase().contains(q) ||
            s.earlyCheckoutReason.toLowerCase().contains(q) ||
            s.date.toLowerCase().contains(q);
        if (!textMatch) continue;
      }
      filteredEntries.add(MapEntry(i, s));
    }

    final filteredSessions = filteredEntries.map((e) => e.value).toList();
    final punchSessions =
        filteredSessions.where((s) => s.checkInTime != null).toList();
    final totalHours =
        filteredSessions.fold<double>(0.0, (sum, r) => sum + r.workingHours);

    final uniqueClients = <String>{};
    final uniqueDays = <String>{};
    for (final s in punchSessions) {
      if (s.date.isNotEmpty) uniqueDays.add(s.date);
      if (s.checkInShopName.trim().isNotEmpty) {
        uniqueClients.add(s.checkInShopName.trim().toLowerCase());
      }
      if (s.checkOutShopName.trim().isNotEmpty) {
        uniqueClients.add(s.checkOutShopName.trim().toLowerCase());
      }
    }

    final firstPunch = punchSessions.isNotEmpty ? punchSessions.first : null;
    final lastPunch = punchSessions.isNotEmpty ? punchSessions.last : null;
    final firstInStr = firstPunch?.checkInTime != null
        ? DateFormat('hh:mm a').format(firstPunch!.checkInTime!.toLocal())
        : '--';
    final lastOutStr = lastPunch?.checkOutTime != null
        ? DateFormat('hh:mm a').format(lastPunch!.checkOutTime!.toLocal())
        : (lastPunch?.checkInTime != null ? 'Active' : '--');

    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 820;
    final hPad = isWide ? 24.0 : 12.0;
    final isMultiDay = _dateMode != 'DAY';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        toolbarHeight: 60,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded,
              color: Color(0xFF0F172A), size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: (_empIsFieldStaff
                        ? const Color(0xFF0284C7)
                        : const Color(0xFF10B981))
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                _empIsFieldStaff
                    ? Icons.directions_car_rounded
                    : Icons.fingerprint_rounded,
                color: _empIsFieldStaff
                    ? const Color(0xFF0284C7)
                    : const Color(0xFF059669),
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _empName,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: (_empIsFieldStaff
                                  ? AppColors.neonCyan
                                  : const Color(0xFF10B981))
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: (_empIsFieldStaff
                                    ? AppColors.neonCyan
                                    : const Color(0xFF10B981))
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          _empIsFieldStaff ? 'Field Staff' : 'Regular',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _empIsFieldStaff
                                ? const Color(0xFF0284C7)
                                : const Color(0xFF047857),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '$_empDept • $_empBranch • ${_activePeriodLabel()}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: const Color(0xFF64748B),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded,
                color: Color(0xFF475569), size: 20),
            onPressed: _fetchByDateMode,
          ),
          const SizedBox(width: 6),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
      ),
      body: Column(
        children: [
          // Compact unified KPI Strip
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 10),
            child: Container(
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
                            child: _buildStatItem(
                              label: isMultiDay ? 'Present Days / Punches' : 'Total Punches',
                              value: isMultiDay
                                  ? '${uniqueDays.length}d (${punchSessions.length})'
                                  : '${punchSessions.length}',
                              icon: Icons.fingerprint_rounded,
                              color: const Color(0xFF2563EB),
                            ),
                          ),
                          const VerticalDivider(
                              width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                          Expanded(
                            child: _buildStatItem(
                              label: _empIsFieldStaff
                                  ? 'Clients Visited'
                                  : 'Active Sessions',
                              value: _empIsFieldStaff
                                  ? '${uniqueClients.length}'
                                  : '${punchSessions.where((s) => s.checkOutTime == null).length}',
                              icon: _empIsFieldStaff
                                  ? Icons.location_city_rounded
                                  : Icons.work_history_rounded,
                              color: const Color(0xFF059669),
                            ),
                          ),
                          const VerticalDivider(
                              width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                          Expanded(
                            child: _buildStatItem(
                              label: 'Total Hours',
                              value: '${totalHours.toStringAsFixed(1)}h',
                              icon: Icons.schedule_rounded,
                              color: const Color(0xFF7C3AED),
                            ),
                          ),
                          const VerticalDivider(
                              width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                          Expanded(
                            child: _buildStatItem(
                              label: 'First In / Last Out',
                              value: '$firstInStr – $lastOutStr',
                              icon: Icons.swap_horiz_rounded,
                              color: const Color(0xFFD97706),
                              compactValue: true,
                            ),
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
                                  label: isMultiDay ? 'Days / Punches' : 'Total Punches',
                                  value: isMultiDay
                                      ? '${uniqueDays.length}d (${punchSessions.length})'
                                      : '${punchSessions.length}',
                                  icon: Icons.fingerprint_rounded,
                                  color: const Color(0xFF2563EB),
                                ),
                              ),
                              const VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: Color(0xFFE2E8F0)),
                              Expanded(
                                child: _buildStatItem(
                                  label: _empIsFieldStaff ? 'Clients' : 'Active',
                                  value: _empIsFieldStaff
                                      ? '${uniqueClients.length}'
                                      : '${punchSessions.where((s) => s.checkOutTime == null).length}',
                                  icon: _empIsFieldStaff
                                      ? Icons.location_city_rounded
                                      : Icons.work_history_rounded,
                                  color: const Color(0xFF059669),
                                ),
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
                                  label: 'Total Hours',
                                  value: '${totalHours.toStringAsFixed(1)}h',
                                  icon: Icons.schedule_rounded,
                                  color: const Color(0xFF7C3AED),
                                ),
                              ),
                              const VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: Color(0xFFE2E8F0)),
                              Expanded(
                                child: _buildStatItem(
                                  label: 'First In / Out',
                                  value: '$firstInStr – $lastOutStr',
                                  icon: Icons.swap_horiz_rounded,
                                  color: const Color(0xFFD97706),
                                  compactValue: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          // Unified Filter Bar: Segmented Date Control (Left) + Place & Status Dropdowns (Right)
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Builder(
                builder: (_) {
                  final segmentedTrack = Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildDateModePill('DAY', 'Day'),
                        _buildDateModePill('MONTH', 'Month'),
                        _buildDateModePill('CUSTOM', 'Custom'),
                        _buildDateModePill('ALL', 'All Time'),
                      ],
                    ),
                  );

                  Widget? datePickerControl;
                  if (_dateMode == 'DAY') {
                    datePickerControl = InkWell(
                      onTap: _pickDay,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today_rounded,
                                size: 13, color: Color(0xFF2563EB)),
                            const SizedBox(width: 7),
                            Text(
                              DateFormat('yyyy-MM-dd').format(_selectedDay),
                              style: GoogleFonts.robotoMono(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  } else if (_dateMode == 'MONTH') {
                    datePickerControl = Container(
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                            icon: const Icon(Icons.chevron_left_rounded, size: 18, color: Color(0xFF475569)),
                            onPressed: () => _shiftMonth(-1),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              DateFormat('MMM yyyy').format(_selectedMonth),
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                            icon: const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF475569)),
                            onPressed: () => _shiftMonth(1),
                          ),
                        ],
                      ),
                    );
                  } else if (_dateMode == 'CUSTOM') {
                    datePickerControl = InkWell(
                      onTap: _pickCustomRange,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.date_range_rounded,
                                size: 14, color: Color(0xFF2563EB)),
                            const SizedBox(width: 7),
                            Text(
                              _customRange != null
                                  ? '${DateFormat('dd MMM').format(_customRange!.start)} → ${DateFormat('dd MMM yyyy').format(_customRange!.end)}'
                                  : 'Select Range',
                              style: GoogleFonts.robotoMono(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final placeDropdown = Container(
                    width: isWide ? 190 : double.infinity,
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: safePlace != 'ALL'
                            ? const Color(0xFF2563EB)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: safePlace,
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        style: GoogleFonts.inter(
                            fontSize: 12, color: const Color(0xFF0F172A)),
                        icon: const Icon(Icons.arrow_drop_down_rounded,
                            size: 18, color: Color(0xFF64748B)),
                        items: [
                          const DropdownMenuItem(
                            value: 'ALL',
                            child: Text('All Places / Clients',
                                overflow: TextOverflow.ellipsis),
                          ),
                          ...uniquePlacesList.map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(p, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _selectedPlace = v ?? 'ALL'),
                      ),
                    ),
                  );

                  final statusDropdown = Container(
                    width: isWide ? 140 : double.infinity,
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _selectedStatus != 'ALL'
                            ? const Color(0xFF2563EB)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedStatus,
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        style: GoogleFonts.inter(
                            fontSize: 12, color: const Color(0xFF0F172A)),
                        icon: const Icon(Icons.arrow_drop_down_rounded,
                            size: 18, color: Color(0xFF64748B)),
                        items: const [
                          DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                          DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                          DropdownMenuItem(value: 'PRESENT', child: Text('Present')),
                          DropdownMenuItem(value: 'LATE', child: Text('Late')),
                          DropdownMenuItem(value: 'OUT_OF_FENCE', child: Text('Out of Fence')),
                        ],
                        onChanged: (v) =>
                            setState(() => _selectedStatus = v ?? 'ALL'),
                      ),
                    ),
                  );

                  if (isWide) {
                    return Row(
                      children: [
                        segmentedTrack,
                        if (datePickerControl != null) ...[
                          const SizedBox(width: 10),
                          datePickerControl,
                        ],
                        const Spacer(),
                        placeDropdown,
                        const SizedBox(width: 8),
                        statusDropdown,
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            segmentedTrack,
                            if (datePickerControl != null) ...[
                              const SizedBox(width: 8),
                              datePickerControl,
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: placeDropdown),
                          const SizedBox(width: 8),
                          Expanded(child: statusDropdown),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),

          // Unified Sessions Card
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 16),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    // Card Header Toolbar
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: isWide
                          ? Row(
                              children: [
                                Text(
                                  'Punch & Visit Timeline',
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${filteredEntries.length}',
                                    style: GoogleFonts.robotoMono(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF475569),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                SizedBox(
                                  width: 280,
                                  height: 36,
                                  child: _buildSearchField(),
                                ),
                                const SizedBox(width: 8),
                                _buildExpandToggleButton(),
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 36,
                                    child: _buildSearchField(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _buildExpandToggleButton(),
                              ],
                            ),
                    ),
                    const Divider(
                        height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

                    // Expansion Rows
                    Expanded(
                      child: _isLoadingRecords
                          ? const Center(child: CircularProgressIndicator())
                          : filteredEntries.isEmpty
                              ? Center(
                                  child: Text(
                                    'No attendance sessions found for the selected filter.',
                                    style: GoogleFonts.inter(
                                        color: const Color(0xFF64748B),
                                        fontSize: 13),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: filteredEntries.length,
                                  separatorBuilder: (_, __) => const Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: Color(0xFFF1F5F9)),
                                  itemBuilder: (context, listIdx) {
                                    final entry = filteredEntries[listIdx];
                                    final rec = entry.value;
                                    final isLatest =
                                        listIdx == filteredEntries.length - 1;
                                    final initiallyExpanded =
                                        _expandAll || isLatest;
                                    return _buildSessionRow(
                                      rec: rec,
                                      sessionNumber: listIdx + 1,
                                      initiallyExpanded: initiallyExpanded,
                                      isWide: isWide,
                                      showDateBadge: isMultiDay,
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateModePill(String mode, String label) {
    final active = _dateMode == mode;
    return InkWell(
      onTap: () async {
        if (mode == 'CUSTOM') {
          await _pickCustomRange();
          return;
        }
        if (_dateMode != mode) {
          setState(() => _dateMode = mode);
          await _fetchByDateMode();
        }
      },
      borderRadius: BorderRadius.circular(7),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0F172A) : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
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

  Widget _buildSearchField() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (v) => setState(() => _searchQuery = v),
      maxLines: 1,
      textAlignVertical: TextAlignVertical.center,
      style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF0F172A)),
      decoration: InputDecoration(
        hintText: 'Search client, phone, place, note...',
        hintStyle:
            GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
        prefixIcon: const Icon(Icons.search_rounded,
            size: 16, color: Color(0xFF64748B)),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 34, minHeight: 36),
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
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

  Widget _buildExpandToggleButton() {
    return SizedBox(
      height: 36,
      child: OutlinedButton.icon(
        onPressed: () {
          setState(() {
            _expandAll = !_expandAll;
            _expansionEpoch++;
          });
        },
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF334155),
          side: const BorderSide(color: Color(0xFFCBD5E1)),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: Icon(
          _expandAll ? Icons.unfold_less_rounded : Icons.unfold_more_rounded,
          size: 16,
        ),
        label: Text(
          _expandAll ? 'Collapse' : 'Expand All',
          style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildStatItem({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    bool compactValue = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                const SizedBox(height: 1),
                Text(
                  value,
                  style: GoogleFonts.robotoMono(
                    fontSize: compactValue ? 12 : 14.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionRow({
    required AttendanceModel rec,
    required int sessionNumber,
    required bool initiallyExpanded,
    required bool isWide,
    required bool showDateBadge,
  }) {
    final inTime = rec.checkInTime != null
        ? DateFormat('hh:mm a').format(rec.checkInTime!.toLocal())
        : '--';
    final outTime = rec.checkOutTime != null
        ? DateFormat('hh:mm a').format(rec.checkOutTime!.toLocal())
        : (rec.checkInTime != null ? 'Active' : '--');
    final isActive = rec.checkInTime != null && rec.checkOutTime == null;
    final isFieldStaff = rec.isFieldStaffMode;

    Color statusColor = const Color(0xFF10B981);
    String statusLabel = isActive ? 'ACTIVE' : rec.status;
    if (rec.status == 'LATE') statusColor = const Color(0xFFF59E0B);
    if (rec.status == 'OUT_OF_FENCE') statusColor = const Color(0xFFEF4444);
    if (rec.status == 'ABSENT') statusColor = const Color(0xFF94A3B8);

    final primaryTitle = rec.checkInShopName.isNotEmpty
        ? rec.checkInShopName
        : (rec.checkInAddress.isNotEmpty
            ? rec.checkInAddress
            : (rec.checkInTime == null
                ? 'Not Checked In'
                : 'Session #$sessionNumber'));

    final notesList = _parseFormattedNotes(rec.earlyCheckoutReason);

    final punchInWidget = _buildLocationBlock(
      label: isFieldStaff ? 'PUNCH-IN CLIENT & LOCATION' : 'PUNCH-IN LOCATION',
      accentColor: const Color(0xFF059669),
      shopName: rec.checkInShopName,
      clientPhone: rec.checkInClientPhone,
      address: rec.checkInAddress,
      lat: rec.checkInLat,
      lng: rec.checkInLng,
      timeStr: inTime,
    );

    final punchOutWidget = rec.checkOutTime != null
        ? _buildLocationBlock(
            label: isFieldStaff
                ? 'PUNCH-OUT CLIENT & LOCATION'
                : 'PUNCH-OUT LOCATION',
            accentColor: const Color(0xFFDC2626),
            shopName: rec.checkOutShopName,
            clientPhone: rec.checkOutClientPhone,
            address: rec.checkOutAddress,
            lat: rec.checkOutLat,
            lng: rec.checkOutLng,
            timeStr: outTime,
          )
        : null;

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: ValueKey('session_${rec.id}_${sessionNumber}_$_expansionEpoch'),
        initiallyExpanded: initiallyExpanded,
        backgroundColor: const Color(0xFFFAFCFF),
        collapsedBackgroundColor: Colors.white,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        leading: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '#$sessionNumber',
              style: GoogleFonts.robotoMono(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: statusColor,
              ),
            ),
          ),
        ),
        title: isWide
            ? Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Row(
                      children: [
                        if (showDateBadge && rec.date.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              rec.date,
                              style: GoogleFonts.robotoMono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF475569),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            primaryTitle,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (rec.checkInClientPhone.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            rec.checkInClientPhone,
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF2563EB),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      '$inTime  →  $outTime',
                      style: GoogleFonts.robotoMono(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF475569),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 60,
                    child: Text(
                      '${rec.workingHours.toStringAsFixed(1)}h',
                      style: GoogleFonts.robotoMono(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  AnimatedStatusBadge(
                      label: statusLabel, statusColor: statusColor),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          primaryTitle,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedStatusBadge(
                          label: statusLabel, statusColor: statusColor),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      if (showDateBadge && rec.date.isNotEmpty)
                        Text(
                          rec.date,
                          style: GoogleFonts.robotoMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      Text(
                        '$inTime → $outTime',
                        style: GoogleFonts.robotoMono(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF475569),
                        ),
                      ),
                      Text(
                        '${rec.workingHours.toStringAsFixed(1)}h',
                        style: GoogleFonts.robotoMono(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      if (rec.checkInClientPhone.isNotEmpty)
                        Text(
                          rec.checkInClientPhone,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF2563EB),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
        children: [
          if (isWide && punchOutWidget != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: punchInWidget),
                const SizedBox(width: 10),
                Expanded(child: punchOutWidget),
              ],
            )
          else ...[
            punchInWidget,
            if (punchOutWidget != null) ...[
              const SizedBox(height: 8),
              punchOutWidget,
            ],
          ],
          if (notesList.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.notes_rounded,
                        size: 14, color: Color(0xFFB45309)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: notesList.map((line) {
                        final cleaned = line.replaceFirst(
                          RegExp(r'^Check-out note:\s*', caseSensitive: false),
                          'Check-Out Reason: ',
                        );
                        return Text(
                          cleaned,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF78350F),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (rec.fieldVisits.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.storefront_rounded, size: 14, color: Color(0xFF0284C7)),
                      const SizedBox(width: 6),
                      Text(
                        'FIELD VISITS (${rec.fieldVisits.length})',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: const Color(0xFF0284C7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...rec.fieldVisits.asMap().entries.map((entry) {
                    final vIdx = entry.key + 1;
                    final v = entry.value;
                    final vInStr = v.visitedAt != null
                        ? DateFormat('hh:mm a').format(v.visitedAt!.toLocal())
                        : '--';
                    final vOutStr = v.checkedOutAt != null
                        ? DateFormat('hh:mm a').format(v.checkedOutAt!.toLocal())
                        : 'Active';
                    String vDurStr = '--';
                    if (v.visitedAt != null && v.checkedOutAt != null) {
                      final mins = v.checkedOutAt!.difference(v.visitedAt!).inMinutes;
                      vDurStr = mins >= 60
                          ? '${(mins / 60).toStringAsFixed(1)}h'
                          : '${mins < 0 ? 0 : mins}m';
                    }
                    final vActive = v.checkedOutAt == null;
                    final Color vStatusColor = vActive ? const Color(0xFF059669) : const Color(0xFF0284C7);

                    final visitInBlock = _buildLocationBlock(
                      label: 'VISIT-IN CLIENT & LOCATION',
                      accentColor: const Color(0xFF059669),
                      shopName: v.placeName,
                      clientPhone: v.clientPhone,
                      address: v.address,
                      lat: v.latitude,
                      lng: v.longitude,
                      timeStr: vInStr,
                    );
                    final visitOutBlock = v.checkedOutAt != null
                        ? _buildLocationBlock(
                            label: 'VISIT-OUT LOCATION',
                            accentColor: const Color(0xFFDC2626),
                            shopName: v.placeName,
                            clientPhone: v.clientPhone,
                            address: v.checkOutAddress.isNotEmpty ? v.checkOutAddress : v.address,
                            lat: v.checkOutLatitude,
                            lng: v.checkOutLongitude,
                            timeStr: vOutStr,
                          )
                        : null;

                    final visitNotes = <String>[
                      if (v.contactPerson.trim().isNotEmpty) 'Contact: ${v.contactPerson.trim()}',
                      if (v.remarks.trim().isNotEmpty) 'Visit-In Note: ${v.remarks.trim()}',
                      if (v.checkOutRemarks.trim().isNotEmpty) 'Visit-Out Note: ${v.checkOutRemarks.trim()}',
                    ];

                    return Container(
                      margin: EdgeInsets.only(bottom: vIdx < rec.fieldVisits.length ? 8 : 0),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: vActive
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Visit Header Row (matches Punch #1 header)
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: vStatusColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'V$vIdx',
                                  style: GoogleFonts.robotoMono(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: vStatusColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  v.placeName,
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$vInStr  →  $vOutStr',
                                style: GoogleFonts.robotoMono(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF334155),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                vDurStr,
                                style: GoogleFonts.robotoMono(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: vStatusColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: vStatusColor.withValues(alpha: 0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: vStatusColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      vActive ? 'IN VISIT' : 'VISITED',
                                      style: GoogleFonts.inter(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: vStatusColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Visit In / Visit Out Location Cards (side-by-side on wide, stacked on mobile)
                          if (visitOutBlock != null && isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: visitInBlock),
                                const SizedBox(width: 10),
                                Expanded(child: visitOutBlock),
                              ],
                            )
                          else ...[
                            visitInBlock,
                            if (visitOutBlock != null) ...[
                              const SizedBox(height: 8),
                              visitOutBlock,
                            ],
                          ],
                          if (visitNotes.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.notes_rounded, size: 14, color: Color(0xFFD97706)),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      visitNotes.join('  •  '),
                                      style: GoogleFonts.inter(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF78350F),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLocationBlock({
    required String label,
    required Color accentColor,
    required String shopName,
    required String clientPhone,
    required String address,
    required double? lat,
    required double? lng,
    required String timeStr,
  }) {
    final hasCoords = lat != null && lng != null;
    final hasShop = shopName.isNotEmpty || clientPhone.isNotEmpty;
    final displayAddress = address.isNotEmpty
        ? address
        : (hasCoords
            ? '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'
            : 'Location not captured');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              hasShop ? Icons.location_city_rounded : Icons.location_on_rounded,
              size: 16,
              color: accentColor,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      label,
                      style: GoogleFonts.inter(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      timeStr,
                      style: GoogleFonts.robotoMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
                if (hasShop) ...[
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (shopName.isNotEmpty)
                        Text(
                          shopName,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      if (clientPhone.isNotEmpty)
                        InkWell(
                          onTap: () => _callPhone(clientPhone),
                          borderRadius: BorderRadius.circular(5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(5),
                              border:
                                  Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.phone_rounded,
                                    size: 11, color: Color(0xFF1D4ED8)),
                                const SizedBox(width: 4),
                                Text(
                                  clientPhone,
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF1D4ED8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  displayAddress,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: hasShop ? FontWeight.w500 : FontWeight.w600,
                    color: hasShop
                        ? const Color(0xFF475569)
                        : const Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          ),
          if (hasCoords) ...[
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () => _openGoogleMaps(lat, lng),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF2563EB),
                backgroundColor: const Color(0xFFEFF6FF),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7)),
              ),
              icon: const Icon(Icons.map_outlined, size: 13),
              label: Text(
                'Map',
                style: GoogleFonts.inter(
                    fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
