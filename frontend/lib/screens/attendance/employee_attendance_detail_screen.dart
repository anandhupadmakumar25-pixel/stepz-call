import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass/animated_status_badge.dart';
import '../../models/attendance_model.dart';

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

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    final sessions = widget.sessions;
    if (sessions.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0F172A),
          elevation: 0,
          title: Text('Attendance Details',
              style: GoogleFonts.inter(fontWeight: FontWeight.w800)),
        ),
        body: Center(
          child: Text('No attendance records found.',
              style: GoogleFonts.inter(color: const Color(0xFF64748B))),
        ),
      );
    }

    final first = sessions.first;
    final last = sessions.last;
    final isFieldStaff = first.isFieldStaffMode;
    final punchSessions =
        sessions.where((s) => s.checkInTime != null).toList();
    final totalHours =
        sessions.fold<double>(0.0, (sum, r) => sum + r.workingHours);

    final uniqueShops = <String>{};
    for (final s in punchSessions) {
      if (s.checkInShopName.trim().isNotEmpty) {
        uniqueShops.add(s.checkInShopName.trim().toLowerCase());
      }
      if (s.checkOutShopName.trim().isNotEmpty) {
        uniqueShops.add(s.checkOutShopName.trim().toLowerCase());
      }
    }

    final firstInStr = first.checkInTime != null
        ? DateFormat('hh:mm a').format(first.checkInTime!.toLocal())
        : '--';
    final lastOutStr = last.checkOutTime != null
        ? DateFormat('hh:mm a').format(last.checkOutTime!.toLocal())
        : (last.checkInTime != null ? 'Active' : '--');

    final q = _searchQuery.trim().toLowerCase();
    final filteredEntries = <MapEntry<int, AttendanceModel>>[];
    for (int i = 0; i < sessions.length; i++) {
      final s = sessions[i];
      if (q.isEmpty ||
          s.checkInShopName.toLowerCase().contains(q) ||
          s.checkOutShopName.toLowerCase().contains(q) ||
          s.checkInClientPhone.toLowerCase().contains(q) ||
          s.checkOutClientPhone.toLowerCase().contains(q) ||
          s.checkInAddress.toLowerCase().contains(q) ||
          s.checkOutAddress.toLowerCase().contains(q) ||
          s.earlyCheckoutReason.toLowerCase().contains(q) ||
          s.date.toLowerCase().contains(q)) {
        filteredEntries.add(MapEntry(i, s));
      }
    }

    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 820;
    final hPad = isWide ? 24.0 : 12.0;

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
                color: (isFieldStaff
                        ? const Color(0xFF0284C7)
                        : const Color(0xFF10B981))
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                isFieldStaff
                    ? Icons.directions_car_rounded
                    : Icons.fingerprint_rounded,
                color: isFieldStaff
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
                          first.userName,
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
                          color: (isFieldStaff
                                  ? AppColors.neonCyan
                                  : const Color(0xFF10B981))
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: (isFieldStaff
                                    ? AppColors.neonCyan
                                    : const Color(0xFF10B981))
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          isFieldStaff ? 'Field Staff' : 'Office',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: isFieldStaff
                                ? const Color(0xFF0284C7)
                                : const Color(0xFF047857),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '${first.departmentName.isNotEmpty ? first.departmentName : 'General'} • ${first.matchedBranchName.isNotEmpty ? first.matchedBranchName : 'HQ'} • ${first.date}',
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
      ),
      body: Column(
        children: [
          // Compact unified KPI Strip (full width, low height)
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 12),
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
                              label: 'Total Punches',
                              value: '${punchSessions.length}',
                              icon: Icons.fingerprint_rounded,
                              color: const Color(0xFF2563EB),
                            ),
                          ),
                          const VerticalDivider(
                              width: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                          Expanded(
                            child: _buildStatItem(
                              label: isFieldStaff
                                  ? 'Shops Visited'
                                  : 'Active Sessions',
                              value: isFieldStaff
                                  ? '${uniqueShops.length}'
                                  : '${punchSessions.where((s) => s.checkOutTime == null).length}',
                              icon: isFieldStaff
                                  ? Icons.storefront_rounded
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
                                  label: 'Total Punches',
                                  value: '${punchSessions.length}',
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
                                  label: isFieldStaff
                                      ? 'Shops Visited'
                                      : 'Active',
                                  value: isFieldStaff
                                      ? '${uniqueShops.length}'
                                      : '${punchSessions.where((s) => s.checkOutTime == null).length}',
                                  icon: isFieldStaff
                                      ? Icons.storefront_rounded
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

          // Unified Sessions Card (header toolbar + expansion rows)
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
                                  height: 34,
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
                      child: filteredEntries.isEmpty
                          ? Center(
                              child: Text(
                                'No sessions match "$_searchQuery".',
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
                                final originalIdx = entry.key;
                                final rec = entry.value;
                                final isLatest =
                                    originalIdx == sessions.length - 1;
                                final initiallyExpanded =
                                    _expandAll || isLatest;
                                return _buildSessionRow(
                                  rec: rec,
                                  sessionNumber: originalIdx + 1,
                                  initiallyExpanded: initiallyExpanded,
                                  isWide: isWide,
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

  Widget _buildSearchField() {
    return TextField(
      controller: _searchCtrl,
      onChanged: (v) => setState(() => _searchQuery = v),
      style: GoogleFonts.inter(fontSize: 12.5),
      decoration: InputDecoration(
        hintText: 'Search shop, phone, place, note...',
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

  Widget _buildExpandToggleButton() {
    return SizedBox(
      height: 34,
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
      label: isFieldStaff ? 'PUNCH-IN SHOP & LOCATION' : 'PUNCH-IN LOCATION',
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
                ? 'PUNCH-OUT SHOP & LOCATION'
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
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FIELD ROUTE STOPS (${rec.fieldVisits.length})',
                    style: GoogleFonts.inter(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: const Color(0xFF0284C7),
                    ),
                  ),
                  const SizedBox(height: 5),
                  ...rec.fieldVisits.map((v) {
                    final vTime = v.visitedAt != null
                        ? DateFormat('hh:mm a').format(v.visitedAt!.toLocal())
                        : '';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          const Icon(Icons.circle,
                              size: 5, color: Color(0xFF0284C7)),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              '${v.placeName}${v.address.isNotEmpty ? ' — ${v.address}' : ''}',
                              style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF334155)),
                            ),
                          ),
                          if (vTime.isNotEmpty)
                            Text(
                              vTime,
                              style: GoogleFonts.robotoMono(
                                  fontSize: 10.5,
                                  color: const Color(0xFF64748B)),
                            ),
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
              hasShop ? Icons.storefront_rounded : Icons.location_on_rounded,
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
