import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/daily_work_report_model.dart';
import '../../providers/lead_provider.dart';

class DailyWorkUpdateCard extends StatefulWidget {
  final bool isMobile;
  const DailyWorkUpdateCard({super.key, this.isMobile = false});

  @override
  State<DailyWorkUpdateCard> createState() => _DailyWorkUpdateCardState();
}

class _DailyWorkUpdateCardState extends State<DailyWorkUpdateCard> {
  int _modeTab = 0; // 0 = Daily Work Update (Shared), 1 = Personal Notes (Private)
  String _selectedTaskValue = 'OTHER'; // task.id or 'OTHER'
  final TextEditingController _otherTitleCtrl = TextEditingController();
  final TextEditingController _summaryCtrl = TextEditingController();
  final TextEditingController _noteTitleCtrl = TextEditingController();
  final TextEditingController _noteBodyCtrl = TextEditingController();
  String _selectedStatus = 'COMPLETED';
  bool _submitting = false;

  @override
  void dispose() {
    _otherTitleCtrl.dispose();
    _summaryCtrl.dispose();
    _noteTitleCtrl.dispose();
    _noteBodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitPersonalNote() async {
    final body = _noteBodyCtrl.text.trim();
    if (body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please type your note before saving.'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    final leadP = context.read<LeadProvider>();
    final ok = await leadP.createPersonalNote(
      title: _noteTitleCtrl.text.trim(),
      content: body,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      _noteTitleCtrl.clear();
      _noteBodyCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Personal note saved (private to you).'),
          backgroundColor: Color(0xFF059669),
        ),
      );
    }
  }

  Future<void> _submitUpdate() async {
    final summary = _summaryCtrl.text.trim();
    if (summary.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your daily work notes before submitting.'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    final leadP = context.read<LeadProvider>();
    final isOther = _selectedTaskValue == 'OTHER';
    final ok = await leadP.createDailyWorkReport(
      taskId: isOther ? 'OTHER' : _selectedTaskValue,
      workTitle: isOther ? _otherTitleCtrl.text.trim() : '',
      summary: summary,
      status: _selectedStatus,
    );
    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      _otherTitleCtrl.clear();
      _summaryCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Daily work update saved!'),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(leadP.errorMessage ?? 'Failed to save work update.'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Color _statusColor(String st) {
    switch (st.toUpperCase()) {
      case 'COMPLETED':
        return const Color(0xFF059669);
      case 'BLOCKED':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF2563EB);
    }
  }

  @override
  Widget build(BuildContext context) {
    final leadP = context.watch<LeadProvider>();
    final tasks = leadP.tasks
        .where((t) => t.status != 'CANCELLED')
        .toList();
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final todayReports = leadP.dailyWorkReports
        .where((r) => r.workDate == todayStr)
        .toList();
    final personalNotes = leadP.personalNotes;

    final validIds = tasks.map((t) => t.id).toSet();
    final safeValue = (_selectedTaskValue == 'OTHER' || validIds.contains(_selectedTaskValue))
        ? _selectedTaskValue
        : 'OTHER';

    return Container(
      padding: EdgeInsets.all(widget.isMobile ? 14 : 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (_modeTab == 0 ? const Color(0xFF059669) : const Color(0xFFD97706))
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _modeTab == 0 ? Icons.edit_note_rounded : Icons.sticky_note_2_outlined,
                  size: 19,
                  color: _modeTab == 0 ? const Color(0xFF059669) : const Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _modeTab == 0 ? 'Daily Work Update' : 'My Personal Notes',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      _modeTab == 0
                          ? 'Select an assigned task or "Other / General Work" (shared with Manager)'
                          : 'Private quick notes & reminders — visible only to you',
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Mode Switcher Pills: Daily Work Update vs Personal Notes
          Row(
            children: [
              _buildModePill(
                label: 'Daily Work Update (${todayReports.length})',
                icon: Icons.assignment_outlined,
                selected: _modeTab == 0,
                activeColor: const Color(0xFF059669),
                onTap: () => setState(() => _modeTab = 0),
              ),
              const SizedBox(width: 8),
              _buildModePill(
                label: 'Personal Notes (${personalNotes.length})',
                icon: Icons.lock_outline_rounded,
                selected: _modeTab == 1,
                activeColor: const Color(0xFFD97706),
                onTap: () => setState(() => _modeTab = 1),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_modeTab == 1) ...[
            TextField(
              controller: _noteTitleCtrl,
              style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                labelText: 'Note Title (Optional)',
                hintText: 'e.g. Follow-up checklist, Important numbers...',
                prefixIcon: const Icon(Icons.title_rounded, size: 17),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFFFFBEB),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFFDE68A)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFFDE68A)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteBodyCtrl,
              maxLines: 3,
              style: GoogleFonts.inter(fontSize: 12.5),
              decoration: InputDecoration(
                labelText: 'Private Note *',
                hintText: 'Write a quick reminder or note for yourself...',
                alignLabelWithHint: true,
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFFFFBEB),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFFDE68A)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFFDE68A)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                height: 36,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD97706),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                  ),
                  onPressed: _submitting ? null : _submitPersonalNote,
                  icon: const Icon(Icons.save_outlined, size: 15),
                  label: Text(
                    _submitting ? 'Saving...' : 'Save Private Note',
                    style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            if (personalNotes.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 10),
              Text(
                'MY SAVED NOTES',
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 8),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: personalNotes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, idx) {
                  final n = personalNotes[idx];
                  final dtStr = n.createdAt != null
                      ? DateFormat('dd MMM, hh:mm a').format(n.createdAt!.toLocal())
                      : n.workDate;
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.lock_outline_rounded, size: 12, color: Color(0xFFB45309)),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      n.workTitle,
                                      style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF78350F),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    dtStr,
                                    style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF92400E)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                n.summary,
                                style: GoogleFonts.inter(
                                    fontSize: 12, color: const Color(0xFF451A03), height: 1.35),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete note',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFB45309)),
                          onPressed: () => context.read<LeadProvider>().deleteDailyWorkReport(n.id),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ] else ...[

          // Task Dropdown + Status Dropdown
          if (!widget.isMobile)
            Row(
              children: [
                Expanded(flex: 3, child: _buildTaskDropdown(tasks, safeValue)),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: _buildStatusDropdown()),
              ],
            )
          else ...[
            _buildTaskDropdown(tasks, safeValue),
            const SizedBox(height: 10),
            _buildStatusDropdown(),
          ],

          if (safeValue == 'OTHER') ...[
            const SizedBox(height: 10),
            TextField(
              controller: _otherTitleCtrl,
              style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                labelText: 'Work Title (Optional)',
                hintText: 'e.g. Vendor follow-ups, Office filing, Support calls...',
                prefixIcon: const Icon(Icons.work_outline_rounded, size: 17),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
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
          ],

          const SizedBox(height: 10),
          TextField(
            controller: _summaryCtrl,
            maxLines: 3,
            style: GoogleFonts.inter(fontSize: 12.5),
            decoration: InputDecoration(
              labelText: 'Today\'s Work Notes / Summary *',
              hintText: 'Describe what you completed, key outcomes, or any pending items...',
              alignLabelWithHint: true,
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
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
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 36,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
                onPressed: _submitting ? null : _submitUpdate,
                icon: const Icon(Icons.send_rounded, size: 15),
                label: Text(
                  _submitting ? 'Saving...' : 'Save Work Update',
                  style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),

          if (todayReports.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            const SizedBox(height: 10),
            Text(
              'TODAY\'S SUBMITTED UPDATES',
              style: GoogleFonts.inter(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 8),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: todayReports.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, idx) => _buildReportRow(todayReports[idx]),
            ),
          ],
          ],
        ],
      ),
    );
  }

  Widget _buildModePill({
    required String label,
    required IconData icon,
    required bool selected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? activeColor : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? activeColor : const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? Colors.white : const Color(0xFF475569)),
            const SizedBox(width: 5),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF334155),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskDropdown(List tasks, String safeValue) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeValue,
          isExpanded: true,
          dropdownColor: Colors.white,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF0F172A),
          ),
          items: [
            ...tasks.map((t) => DropdownMenuItem<String>(
                  value: t.id,
                  child: Text('Task: ${t.title}', overflow: TextOverflow.ellipsis),
                )),
            const DropdownMenuItem<String>(
              value: 'OTHER',
              child: Text('Other / General Work', overflow: TextOverflow.ellipsis),
            ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _selectedTaskValue = v);
          },
        ),
      ),
    );
  }

  Widget _buildStatusDropdown() {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedStatus,
          isExpanded: true,
          dropdownColor: Colors.white,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF0F172A),
          ),
          items: const [
            DropdownMenuItem(value: 'COMPLETED', child: Text('Status: Completed')),
            DropdownMenuItem(value: 'IN_PROGRESS', child: Text('Status: In Progress')),
            DropdownMenuItem(value: 'BLOCKED', child: Text('Status: Blocked / Pending')),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _selectedStatus = v);
          },
        ),
      ),
    );
  }

  Widget _buildReportRow(DailyWorkReportModel r) {
    final stColor = _statusColor(r.status);
    final timeStr = r.createdAt != null ? DateFormat('hh:mm a').format(r.createdAt!.toLocal()) : '';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: r.isOtherWork
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        r.isOtherWork ? 'Other Work' : 'Assigned Task',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: r.isOtherWork
                              ? const Color(0xFF475569)
                              : const Color(0xFF1D4ED8),
                        ),
                      ),
                    ),
                    Text(
                      r.workTitle,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: stColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        r.status.replaceAll('_', ' '),
                        style: GoogleFonts.inter(
                            fontSize: 9.5, fontWeight: FontWeight.w800, color: stColor),
                      ),
                    ),
                    if (timeStr.isNotEmpty)
                      Text(
                        timeStr,
                        style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF94A3B8)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  r.summary,
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF334155), height: 1.35),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Delete update',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFF94A3B8)),
            onPressed: () => context.read<LeadProvider>().deleteDailyWorkReport(r.id),
          ),
        ],
      ),
    );
  }
}
