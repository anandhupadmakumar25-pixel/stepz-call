import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/network/api_client.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/widgets/app_back_button.dart';
import '../../routes/app_routes.dart';

class DataCleanupScreen extends StatefulWidget {
  const DataCleanupScreen({super.key});

  @override
  State<DataCleanupScreen> createState() => _DataCleanupScreenState();
}

class _DataCleanupScreenState extends State<DataCleanupScreen> {
  int _selectedDays = 30; // 30, 60, 90, 0 (All)
  bool _isLoading = true;
  bool _isDeleting = false;
  String? _error;

  Map<String, int> _counts = {};
  Map<String, List<Map<String, dynamic>>> _items = {};
  int _totalRecordingBytes = 0;

  final Map<String, Set<String>> _selectedIds = {
    'deleted_quotations': <String>{},
    'completed_callbacks': <String>{},
    'call_history': <String>{},
    'call_recordings': <String>{},
    'read_notifications': <String>{},
  };

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  static const _categories = <Map<String, dynamic>>[
    {
      'key': 'deleted_quotations',
      'label': 'Deleted Quotations History',
      'desc': 'Soft-deleted quotations from Deleted History',
      'icon': Icons.request_quote_outlined,
      'color': Color(0xFFDC2626),
    },
    {
      'key': 'completed_callbacks',
      'label': 'Completed & Cancelled Callbacks',
      'desc': 'Finished or cancelled callback reminders & history',
      'icon': Icons.phone_callback_rounded,
      'color': Color(0xFFD97706),
    },
    {
      'key': 'call_history',
      'label': 'Call History Logs',
      'desc': 'Old outbound call attempt logs',
      'icon': Icons.call_outlined,
      'color': Color(0xFF2563EB),
    },
    {
      'key': 'call_recordings',
      'label': 'Call Recordings (Audio Files)',
      'desc': 'Old call audio recordings (frees disk space)',
      'icon': Icons.mic_none_rounded,
      'color': Color(0xFF7C3AED),
    },
    {
      'key': 'read_notifications',
      'label': 'Read Notifications',
      'desc': 'Old already-read in-app notifications',
      'icon': Icons.notifications_none_rounded,
      'color': Color(0xFF475569),
    },
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPreview());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPreview() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.get('/core/cleanup/?days=$_selectedDays');
      if (!mounted) return;
      final rawCounts = (res['counts'] as Map?) ?? {};
      final rawItems = (res['items'] as Map?) ?? {};
      final parsedCounts = <String, int>{};
      final parsedItems = <String, List<Map<String, dynamic>>>{};

      for (final cat in _categories) {
        final k = cat['key'] as String;
        parsedCounts[k] = (rawCounts[k] as num?)?.toInt() ?? 0;
        final list = rawItems[k];
        parsedItems[k] = list is List
            ? list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : <Map<String, dynamic>>[];
        _selectedIds[k]?.clear();
      }

      setState(() {
        _counts = parsedCounts;
        _items = parsedItems;
        _totalRecordingBytes = (res['total_recording_bytes'] as num?)?.toInt() ?? 0;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  int get _totalSelectedCount =>
      _selectedIds.values.fold<int>(0, (sum, set) => sum + set.length);

  String _formatDate(String iso) {
    if (iso.isEmpty) return '--';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt.toLocal());
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }

  Future<void> _confirmAndDeleteSelected() async {
    final total = _totalSelectedCount;
    if (total == 0) return;

    final breakdownLines = <String>[];
    for (final cat in _categories) {
      final k = cat['key'] as String;
      final n = _selectedIds[k]?.length ?? 0;
      if (n > 0) {
        breakdownLines.add('• ${cat['label']}: $n');
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.delete_forever_rounded, color: Color(0xFFDC2626), size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Permanently Delete $total Item${total == 1 ? '' : 's'}?',
                style: GoogleFonts.inter(fontSize: 15.5, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This action is permanent and CANNOT be undone. The following selected records will be erased from the database:',
              style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569), height: 1.4),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: breakdownLines
                    .map((line) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            line,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF991B1B),
                            ),
                          ),
                        ))
                    .toList(),
              ),
            ),
          ],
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
            icon: const Icon(Icons.delete_forever_rounded, size: 17),
            label: Text('Permanently Delete', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await _executeDelete(
      payload: {
        'days': _selectedDays,
        'selected_ids': {
          for (final entry in _selectedIds.entries)
            if (entry.value.isNotEmpty) entry.key: entry.value.toList(),
        },
      },
    );
  }

  Future<void> _confirmBulkDeleteCategory(String catKey, String label, int count) async {
    if (count == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.delete_forever_rounded, color: Color(0xFFDC2626), size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Delete All $count $label?',
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Text(
          'All $count eligible records in "$label" (${_selectedDays > 0 ? '$_selectedDays+ days old' : 'all eligible'}) will be permanently deleted. This cannot be undone.',
          style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF475569), height: 1.4),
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
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete All ($count)', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _executeDelete(
      payload: {
        'days': _selectedDays,
        'categories': [catKey],
      },
    );
  }

  Future<void> _executeDelete({required Map<String, dynamic> payload}) async {
    setState(() => _isDeleting = true);
    try {
      final res = await ApiClient.post('/core/cleanup/delete/', payload);
      if (!mounted) return;
      final totalDel = (res['total_deleted'] as num?)?.toInt() ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Permanently deleted $totalDel record${totalDel == 1 ? '' : 's'}.'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
      await _loadPreview();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: const Color(0xFFDC2626)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: const Color(0xFFDC2626)),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Widget _buildDaysPill(int days, String label) {
    final active = _selectedDays == days;
    return InkWell(
      onTap: () {
        if (_selectedDays != days) {
          setState(() => _selectedDays = days);
          _loadPreview();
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

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveLayout.isMobile(context);
    final isWide = MediaQuery.of(context).size.width >= 860;
    final totalEligible = _counts.values.fold<int>(0, (s, v) => s + v);
    final selectedTotal = _totalSelectedCount;
    final q = _searchQuery.trim().toLowerCase();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            isMobile ? 12 : 24,
            isMobile ? 6 : 16,
            isMobile ? 12 : 24,
            isMobile ? 10 : 20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const AppBackButton(fallbackRoute: AppRoutes.dashboard),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Data Cleanup & Permanent Delete',
                                style: GoogleFonts.inter(
                                  fontSize: isMobile ? 17 : 21,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F172A),
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Review and permanently erase old deleted quotations, completed callbacks, call logs, recordings & read notifications',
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
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: Color(0xFF2563EB)),
                    tooltip: 'Refresh Cleanup List',
                    onPressed: _isLoading || _isDeleting ? null : _loadPreview,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Safety Notice Banner
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.shield_outlined, size: 18, color: Color(0xFFDC2626)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Permanent Delete Zone: Active Leads, Customers, Active Quotations, Invoices, Receipts, Attendance, and Client Visits are protected and never listed here.',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                    if (_totalRecordingBytes > 0) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          'Audio: ${_formatBytes(_totalRecordingBytes)}',
                          style: GoogleFonts.robotoMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF7C3AED),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Control Bar: Age Filter Pills (Left) + Search & Permanent Delete Selected (Right)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Builder(
                  builder: (_) {
                    final ageTrack = Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildDaysPill(30, '30+ Days'),
                          _buildDaysPill(60, '60+ Days'),
                          _buildDaysPill(90, '90+ Days'),
                          _buildDaysPill(0, 'All Eligible'),
                        ],
                      ),
                    );

                    final searchBox = SizedBox(
                      width: isWide ? 230 : double.infinity,
                      height: 36,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        maxLines: 1,
                        textAlignVertical: TextAlignVertical.center,
                        style: GoogleFonts.inter(fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: 'Search eligible items...',
                          hintStyle: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                          prefixIcon: const Icon(Icons.search_rounded, size: 16, color: Color(0xFF64748B)),
                          prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.clear_rounded, size: 15, color: Color(0xFF64748B)),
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
                      ),
                    );

                    final deleteBtn = SizedBox(
                      height: 36,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xFFE2E8F0),
                          disabledForegroundColor: const Color(0xFF94A3B8),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: (selectedTotal == 0 || _isDeleting)
                            ? null
                            : _confirmAndDeleteSelected,
                        icon: _isDeleting
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.delete_forever_rounded, size: 17),
                        label: Text(
                          selectedTotal > 0
                              ? 'Delete Selected ($selectedTotal)'
                              : 'Delete Selected',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    );

                    if (isWide) {
                      return Row(
                        children: [
                          ageTrack,
                          const SizedBox(width: 10),
                          Text(
                            '$totalEligible eligible',
                            style: GoogleFonts.robotoMono(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          const Spacer(),
                          searchBox,
                          const SizedBox(width: 8),
                          deleteBtn,
                        ],
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ageTrack,
                        ),
                        const SizedBox(height: 8),
                        searchBox,
                        const SizedBox(height: 8),
                        deleteBtn,
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),

              // Expandable Category Sections
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Text(
                              _error!,
                              style: GoogleFonts.inter(color: const Color(0xFFDC2626), fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _categories.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              final cat = _categories[idx];
                              final key = cat['key'] as String;
                              final label = cat['label'] as String;
                              final desc = cat['desc'] as String;
                              final icon = cat['icon'] as IconData;
                              final color = cat['color'] as Color;
                              final count = _counts[key] ?? 0;
                              final rawList = _items[key] ?? [];
                              final list = q.isEmpty
                                  ? rawList
                                  : rawList.where((it) {
                                      return (it['title'] ?? '').toString().toLowerCase().contains(q) ||
                                          (it['subtitle'] ?? '').toString().toLowerCase().contains(q) ||
                                          (it['detail'] ?? '').toString().toLowerCase().contains(q);
                                    }).toList();
                              final selectedSet = _selectedIds[key]!;
                              final allVisibleSelected = list.isNotEmpty &&
                                  list.every((it) => selectedSet.contains(it['id']?.toString() ?? ''));

                              return Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Theme(
                                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                                  child: ExpansionTile(
                                    key: ValueKey('cleanup_${key}_$_selectedDays'),
                                    initiallyExpanded: count > 0 && idx == 0,
                                    tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                                    leading: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Icon(icon, size: 18, color: color),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      label,
                                                      style: GoogleFonts.inter(
                                                        fontSize: 13.5,
                                                        fontWeight: FontWeight.w800,
                                                        color: const Color(0xFF0F172A),
                                                      ),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: count > 0
                                                          ? color.withValues(alpha: 0.1)
                                                          : const Color(0xFFF1F5F9),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      '$count',
                                                      style: GoogleFonts.robotoMono(
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w800,
                                                        color: count > 0 ? color : const Color(0xFF94A3B8),
                                                      ),
                                                    ),
                                                  ),
                                                  if (selectedSet.isNotEmpty) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFFEF2F2),
                                                        borderRadius: BorderRadius.circular(8),
                                                        border: Border.all(color: const Color(0xFFFECACA)),
                                                      ),
                                                      child: Text(
                                                        '${selectedSet.length} selected',
                                                        style: GoogleFonts.inter(
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.w700,
                                                          color: const Color(0xFFDC2626),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              Text(
                                                desc,
                                                style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (count > 0 && isWide)
                                          TextButton.icon(
                                            onPressed: _isDeleting
                                                ? null
                                                : () => _confirmBulkDeleteCategory(key, label, count),
                                            style: TextButton.styleFrom(
                                              foregroundColor: const Color(0xFFDC2626),
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            ),
                                            icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                                            label: Text(
                                              'Delete All ($count)',
                                              style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                      ],
                                    ),
                                    children: [
                                      const Divider(height: 10, color: Color(0xFFF1F5F9)),
                                      if (list.isEmpty)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 10),
                                          child: Text(
                                            count == 0
                                                ? 'No items older than ${_selectedDays > 0 ? '$_selectedDays days' : '0 days'} in this category.'
                                                : 'No items match "$_searchQuery".',
                                            style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF94A3B8)),
                                          ),
                                        )
                                      else ...[
                                        Row(
                                          children: [
                                            Checkbox(
                                              value: allVisibleSelected,
                                              onChanged: (v) {
                                                setState(() {
                                                  if (v == true) {
                                                    for (final it in list) {
                                                      final id = it['id']?.toString() ?? '';
                                                      if (id.isNotEmpty) selectedSet.add(id);
                                                    }
                                                  } else {
                                                    for (final it in list) {
                                                      selectedSet.remove(it['id']?.toString() ?? '');
                                                    }
                                                  }
                                                });
                                              },
                                            ),
                                            Text(
                                              'Select all shown (${list.length})',
                                              style: GoogleFonts.inter(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF334155),
                                              ),
                                            ),
                                            const Spacer(),
                                            if (count > 0 && !isWide)
                                              TextButton(
                                                onPressed: _isDeleting
                                                    ? null
                                                    : () => _confirmBulkDeleteCategory(key, label, count),
                                                child: Text(
                                                  'Delete All ($count)',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: const Color(0xFFDC2626),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(maxHeight: 280),
                                          child: ListView.separated(
                                            shrinkWrap: true,
                                            itemCount: list.length,
                                            separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                                            itemBuilder: (_, i) {
                                              final it = list[i];
                                              final id = it['id']?.toString() ?? '';
                                              final checked = selectedSet.contains(id);
                                              final title = (it['title'] ?? '').toString();
                                              final subtitle = (it['subtitle'] ?? '').toString();
                                              final detail = (it['detail'] ?? '').toString();
                                              final dateStr = _formatDate((it['date'] ?? '').toString());

                                              return CheckboxListTile(
                                                value: checked,
                                                dense: true,
                                                controlAffinity: ListTileControlAffinity.leading,
                                                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                                activeColor: const Color(0xFFDC2626),
                                                onChanged: (v) {
                                                  setState(() {
                                                    if (v == true) {
                                                      selectedSet.add(id);
                                                    } else {
                                                      selectedSet.remove(id);
                                                    }
                                                  });
                                                },
                                                title: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        title,
                                                        style: GoogleFonts.inter(
                                                          fontSize: 12.5,
                                                          fontWeight: FontWeight.w700,
                                                          color: const Color(0xFF0F172A),
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      dateStr,
                                                      style: GoogleFonts.robotoMono(
                                                        fontSize: 10.5,
                                                        color: const Color(0xFF64748B),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                subtitle: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    if (subtitle.isNotEmpty)
                                                      Text(
                                                        subtitle,
                                                        style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF475569)),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    if (detail.isNotEmpty)
                                                      Text(
                                                        detail,
                                                        style: GoogleFonts.inter(
                                                          fontSize: 11,
                                                          fontStyle: FontStyle.italic,
                                                          color: const Color(0xFF64748B),
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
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
  }
}
