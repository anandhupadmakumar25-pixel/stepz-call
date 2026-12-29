import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/widgets/glass/glass_card.dart';
import '../../core/widgets/glass/gradient_button.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../providers/auth_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/lead_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../core/widgets/stepz_punch_widget.dart';
import '../../models/lead_model.dart';
import '../tasks/calling_tasks_screen.dart';
import '../tasks/daily_work_update_card.dart';
import '../callbacks/callback_screen.dart';
import '../leads/lead_directory_screen.dart';
import '../attendance/client_visits_screen.dart';
import '../calls/call_outcome_dialog.dart';
import '../quotations/quotation_form_dialog.dart';

class TelecallerDashboardScreen extends StatefulWidget {
  const TelecallerDashboardScreen({super.key});

  @override
  State<TelecallerDashboardScreen> createState() => _TelecallerDashboardScreenState();
}

class _TelecallerDashboardScreenState extends State<TelecallerDashboardScreen> {
  String _queueSearchQuery = '';
  String _selectedStatusFilter = 'ALL';
  int _mobileWorkspaceTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  void _loadData() {
    context.read<DashboardProvider>().fetchTelecallerDashboard();
    final leadP = context.read<LeadProvider>();
    leadP.fetchTasks();
    leadP.fetchLeads();
    leadP.fetchDailyWorkReports(mineOnly: true);
    leadP.fetchPersonalNotes();
    final attP = context.read<AttendanceProvider>();
    attP.fetchTodayStatus();
    attP.fetchFieldShops();
    attP.fetchMyDutySchedules();
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Color _getOutcomeColor(String outcome) {
    final upper = outcome.toUpperCase();
    if (upper.contains('INTERESTED') || upper.contains('QUALIFIED')) {
      return const Color(0xFF2563EB); // Emerald
    } else if (upper.contains('CALLBACK')) {
      return const Color(0xFFD97706); // Amber
    } else if (upper.contains('BUSY') || upper.contains('NO_ANSWER')) {
      return const Color(0xFF0284C7); // Sky
    } else if (upper.contains('WRONG') || upper.contains('NOT_INTERESTED') || upper.contains('DO_NOT_CALL')) {
      return const Color(0xFFDC2626); // Red
    }
    return const Color(0xFF2563EB); // Sapphire
  }

  Future<void> _openWhatsApp({
    required String phone,
    required String name,
    required String companyName,
  }) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final text = Uri.encodeComponent(
      'Hello $name, I am reaching out from $companyName regarding your inquiry. Please let me know when would be a convenient time to speak.',
    );
    final uri = Uri.parse('https://wa.me/$cleanPhone?text=$text');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open WhatsApp. Please check if WhatsApp is installed on this device.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final dash = context.watch<DashboardProvider>();
    final attP = context.watch<AttendanceProvider>();
    final user = auth.currentUser;
    final isDesktop = ResponsiveLayout.isDesktop(context);
    final isMobile = ResponsiveLayout.isMobile(context);

    final bool isActivelyCheckedIn =
        attP.isCheckedIn ? !attP.isCheckedOut : (user?.isCheckedInNow ?? false);
    final bool isMenuLockedByCheckin = user != null &&
        !user.isSuperAdmin &&
        !user.isCompanyAdmin &&
        user.requireCheckinForMenuAccess &&
        !isActivelyCheckedIn;

    final bool hasCallTarget = dash.telecallerDailyTarget > 0;
    final bool hasVisitTarget = dash.telecallerVisitTarget > 0;
    final bool showPacingCard = hasCallTarget || hasVisitTarget;

    final userName = user?.fullName.isNotEmpty == true ? user!.fullName : 'Staff';
    final companyName = user?.companyName ?? 'Total Desk';
    final branchName = user?.branchName;

    final bool canLeads = user?.hasAnyPermission([
          'leads.view',
          'leads.view_assigned',
          'leads.view_all',
          'leads.create',
        ]) ??
        false;
    final bool canCalls = (user?.hasAnyPermission([
              'calls.make',
              'calls.view_history',
              'calls.log',
            ]) ??
            false) ||
        hasCallTarget;
    final bool canCallbacks =
        (user?.hasAnyPermission(['callbacks.view', 'callbacks.manage']) ?? false) || canLeads;
    final bool canTasks = user?.hasAnyPermission([
          'tasks.view',
          'tasks.view_own',
          'tasks.view_assigned',
          'tasks.execute',
          'tasks.manage',
        ]) ??
        false;
    final String roleSubtitle = attP.isFieldStaff
        ? 'On Field Duty • Client Visits & GPS Tracking'
        : (canCalls || canLeads)
            ? 'Ready for outbound dials'
            : 'Task & Daily Work Overview';

    return RefreshIndicator(
      color: const Color(0xFF2563EB),
      backgroundColor: Colors.white,
      onRefresh: () async {
        _loadData();
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          isMobile ? 12 : 24,
          isMobile ? 8 : 18,
          isMobile ? 12 : 24,
          isMobile ? 16 : 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ==========================================
            // ZONE 1: COMPACT EXECUTIVE HEADER
            // ==========================================
            _buildExecutiveHeader(
              greeting: _getGreeting(),
              userName: userName,
              companyName: companyName,
              branchName: branchName,
              roleSubtitle: roleSubtitle,
              isMobile: isMobile,
              isDesktop: isDesktop,
              canViewTasks: !isMenuLockedByCheckin &&
                  (user?.hasMenuPermission('tasks') ?? false) &&
                  canTasks,
            ),
            const SizedBox(height: 14),

            // Active or Upcoming Duty Schedule Banner
            if (attP.myActiveDutySchedule != null || attP.myUpcomingDutySchedules.isNotEmpty) ...[
              Builder(
                builder: (_) {
                  final active = attP.myActiveDutySchedule;
                  final sched = active ?? attP.myUpcomingDutySchedules.first;
                  final isActive = active != null;
                  final isField = sched.isFieldDuty;
                  final Color accent = isActive
                      ? (isField ? const Color(0xFF0284C7) : const Color(0xFF7C3AED))
                      : const Color(0xFFD97706);
                  final Color bg = isActive
                      ? (isField ? const Color(0xFFF0F9FF) : const Color(0xFFF5F3FF))
                      : const Color(0xFFFFFBEB);
                  final dateLabel = sched.startDate == sched.endDate
                      ? sched.startDate
                      : '${sched.startDate} to ${sched.endDate}';
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(
                            isField ? Icons.directions_car_filled_rounded : Icons.apartment_rounded,
                            size: 18,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isActive
                                    ? '${isField ? 'Field Duty' : 'Office Duty'} Active ($dateLabel)'
                                    : 'Upcoming ${isField ? 'Field Duty' : 'Office Duty'} Scheduled ($dateLabel)',
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                sched.notes.isNotEmpty
                                    ? sched.notes
                                    : (isField
                                        ? 'Dynamic GPS check-in & Client Visits are automatically enabled for these dates.'
                                        : 'Office Branch Geofence check-in is scheduled for these dates.'),
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],

            // Side-by-side Attendance & Dynamic Target Pacing on Desktop/Tablet
            LayoutBuilder(
              builder: (ctx, c) {
                final showPunch = user?.hasAnyPermission(['attendance.mark_own', 'attendance.punch']) ?? false;
                if (!showPunch && !showPacingCard) return const SizedBox.shrink();
                final pacingCard = showPacingCard
                    ? _buildPacingHeroCard(
                        dash: dash,
                        isMobile: isMobile,
                      )
                    : null;
                if (!showPunch && pacingCard != null) return pacingCard;
                if (pacingCard == null) return const StepzPunchWidget();
                if (c.maxWidth >= 900) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Expanded(flex: 5, child: StepzPunchWidget()),
                        const SizedBox(width: 14),
                        Expanded(flex: 7, child: pacingCard),
                      ],
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const StepzPunchWidget(),
                    const SizedBox(height: 12),
                    pacingCard,
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            if (isMenuLockedByCheckin) ...[
              GlassCard(
                padding: EdgeInsets.all(isMobile ? 18 : 24),
                borderRadius: BorderRadius.circular(18),
                borderColor: const Color(0xFFFCD34D),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.lock_clock_rounded,
                        size: 32,
                        color: Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Check-In Required to Access Workspace',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Your company requires an active check-in session to access Leads, Calling Queue, Callbacks, Quotations, and other menus. Please check in using the Attendance card above to unlock your workspace.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: const Color(0xFF475569),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ] else ...[
              // 4 Micro Metric Stat Badges
              _buildLuxuryStatCards(dash, isDesktop, isMobile),
              const SizedBox(height: 16),

              // ==========================================
              // ZONE 2 & 3: PERMISSION-BASED RESPONSIVE WORKSPACE
              // ==========================================
              if (canLeads || canCallbacks || canCalls)
                LayoutBuilder(
                  builder: (ctx, c) {
                    if (c.maxWidth >= 1080) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (canLeads)
                            Expanded(
                              flex: 7,
                              child: _buildMyAssignedLeadsQueue(context, isMobile, companyName),
                            ),
                          if (canLeads && (canCallbacks || canCalls))
                            const SizedBox(width: 16),
                          if (canCallbacks || canCalls)
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (canCallbacks)
                                    _buildPriorityCallbacksCard(context, dash, isMobile),
                                  if (canCallbacks && canCalls)
                                    const SizedBox(height: 16),
                                  if (canCalls)
                                    _buildRecentActivityLedger(dash, isMobile),
                                ],
                              ),
                            ),
                        ],
                      );
                    }
                    final tabEntries = <(int, String, IconData)>[
                      if (canLeads) (0, 'Leads Queue', Icons.people_alt_rounded),
                      if (canCallbacks) (1, 'Callbacks', Icons.phone_callback_rounded),
                      if (canCalls) (2, 'Activity', Icons.history_rounded),
                    ];
                    final activeTab = tabEntries.any((e) => e.$1 == _mobileWorkspaceTab)
                        ? _mobileWorkspaceTab
                        : tabEntries.first.$1;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (tabEntries.length > 1) ...[
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: tabEntries
                                  .map((e) => _buildWorkspaceTabBtn(e.$1, e.$2, e.$3))
                                  .toList(),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (activeTab == 0 && canLeads)
                          _buildMyAssignedLeadsQueue(context, isMobile, companyName)
                        else if (activeTab == 1 && canCallbacks)
                          _buildPriorityCallbacksCard(context, dash, isMobile)
                        else if (canCalls)
                          _buildRecentActivityLedger(dash, isMobile),
                      ],
                    );
                  },
                )
              else if (canTasks)
                _buildMyTasksWorkspaceCard(context, isMobile),
              const SizedBox(height: 16),
              DailyWorkUpdateCard(isMobile: isMobile),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWorkspaceTabBtn(int idx, String label, IconData icon) {
    final active = _mobileWorkspaceTab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _mobileWorkspaceTab = idx),
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF2563EB) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: active ? Colors.white : const Color(0xFF64748B)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? Colors.white : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 1. VIP EXECUTIVE HEADER WIDGET
  // ==========================================
  Widget _buildExecutiveHeader({
    required String greeting,
    required String userName,
    required String companyName,
    required String? branchName,
    String roleSubtitle = 'Ready for outbound dials',
    required bool isMobile,
    required bool isDesktop,
    bool canViewTasks = true,
  }) {
    return GlassCard(
      padding: EdgeInsets.all(isMobile ? 14 : 16),
      borderRadius: BorderRadius.circular(18),
      borderColor: const Color(0xFFE2E8F0),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeaderIdentity(greeting, userName, companyName, branchName, roleSubtitle),
                if (canViewTasks) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: GradientPrimaryButton(
                      text: 'My Assigned Tasks',
                      icon: Icons.assignment_turned_in_rounded,
                      height: 40,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2563EB), Color(0xFF059669)],
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
                        );
                      },
                    ),
                  ),
                ],
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: _buildHeaderIdentity(greeting, userName, companyName, branchName, roleSubtitle),
                ),
                if (canViewTasks) ...[
                  const SizedBox(width: 16),
                  GradientPrimaryButton(
                    text: 'My Assigned Tasks',
                    icon: Icons.assignment_turned_in_rounded,
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    borderRadius: 12,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF059669)],
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
                      );
                    },
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildHeaderIdentity(
      String greeting, String userName, String companyName, String? branchName, String roleSubtitle) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF10B981)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: Text(
              userName.isNotEmpty ? userName[0].toUpperCase() : 'T',
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '$greeting, $userName',
                      style: GoogleFonts.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
                        const SizedBox(width: 4),
                        Text(
                          'ON DUTY',
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF2563EB),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '$companyName${branchName != null ? ' • $branchName' : ''} • $roleSubtitle',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF64748B),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _periodLabel(String period) {
    switch (period.toUpperCase()) {
      case 'WEEKLY':
        return 'Weekly';
      case 'MONTHLY':
        return 'Monthly';
      case 'YEARLY':
        return 'Yearly';
      default:
        return 'Daily';
    }
  }

  Widget _buildTargetProgressBlock({
    required String title,
    required String periodLabel,
    required int achieved,
    required int target,
    required String unitLabel,
    required List<Color> gradientColors,
    required Color accentColor,
    required bool isMobile,
    VoidCallback? onTap,
  }) {
    final pct = target > 0 ? (achieved / target).clamp(0.0, 1.0) : 0.0;
    final remaining = (target - achieved).clamp(0, 999999);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    periodLabel,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              '${(pct * 100).toInt()}% Done',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: pct >= 1.0 ? const Color(0xFF059669) : accentColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(
              '$achieved',
              style: GoogleFonts.inter(
                fontSize: isMobile ? 26 : 30,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.8,
              ),
            ),
            Text(
              '/ $target $unitLabel',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF64748B),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: remaining == 0 ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: remaining == 0 ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                ),
              ),
              child: Text(
                remaining == 0 ? 'Target reached!' : '$remaining $unitLabel left',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: remaining == 0 ? const Color(0xFF059669) : const Color(0xFF334155),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 8,
            color: const Color(0xFFE2E8F0),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: pct,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: gradientColors),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: content,
    );
  }

  // ==========================================
  // 2. PACING HERO GAUGE CARD (DYNAMIC TARGETS)
  // ==========================================
  Widget _buildPacingHeroCard({
    required DashboardProvider dash,
    required bool isMobile,
  }) {
    final hasCallTarget = dash.telecallerDailyTarget > 0;
    final hasVisitTarget = dash.telecallerVisitTarget > 0;

    return Container(
      padding: EdgeInsets.all(isMobile ? 16 : 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.035),
            blurRadius: 16,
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
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: const Icon(Icons.track_changes_rounded, color: Color(0xFF2563EB), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasCallTarget && hasVisitTarget
                          ? 'Performance Targets & Pacing'
                          : hasVisitTarget
                              ? 'Client Visit Target & Pacing'
                              : 'Calling Target & Pacing',
                      style: GoogleFonts.inter(
                        fontSize: isMobile ? 13.5 : 14.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Live performance progress for your assigned period',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (hasCallTarget)
            _buildTargetProgressBlock(
              title: 'Call Target',
              periodLabel: _periodLabel(dash.telecallerCallTargetPeriod),
              achieved: dash.telecallerCallsInPeriod,
              target: dash.telecallerDailyTarget,
              unitLabel: 'calls',
              gradientColors: const [Color(0xFF2563EB), Color(0xFF10B981)],
              accentColor: const Color(0xFF2563EB),
              isMobile: isMobile,
            ),
          if (hasCallTarget && hasVisitTarget)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: Color(0xFFE2E8F0)),
            ),
          if (hasVisitTarget)
            _buildTargetProgressBlock(
              title: 'Client Visit Target',
              periodLabel: _periodLabel(dash.telecallerVisitTargetPeriod),
              achieved: dash.telecallerVisitsInPeriod,
              target: dash.telecallerVisitTarget,
              unitLabel: 'visits',
              gradientColors: const [Color(0xFF0284C7), Color(0xFF38BDF8)],
              accentColor: const Color(0xFF0284C7),
              isMobile: isMobile,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ClientVisitsScreen()),
                ).then((_) {
                  if (mounted) _loadData();
                });
              },
            ),
          if (hasCallTarget) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                _buildMicroMetric(
                  icon: Icons.timer_outlined,
                  label: 'Talk Time',
                  value: '${dash.telecallerTalkTimeMinutes}m today',
                  color: const Color(0xFF0284C7),
                ),
                InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LeadDirectoryScreen(initialStatusFilter: 'INTERESTED'),
                      ),
                    ).then((_) {
                      if (mounted) _loadData();
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: _buildMicroMetric(
                    icon: Icons.thumb_up_alt_outlined,
                    label: 'Interested Leads',
                    value: '${dash.telecallerInterestedCount} converted',
                    color: const Color(0xFF2563EB),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMicroMetric({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Text(
          '$label: ',
          style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w500, color: const Color(0xFF64748B)),
        ),
        Text(
          value,
          style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
        ),
      ],
    );
  }

  // ==========================================
  // 3. PERMISSION-BASED RESPONSIVE STAT CARDS
  // ==========================================
  Widget _buildLuxuryStatCards(DashboardProvider dash, bool isDesktop, bool isMobile) {
    final attP = context.watch<AttendanceProvider>();
    final leadP = context.watch<LeadProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final isFieldStaff = attP.isFieldStaff;
    final pendingTasksCount = leadP.tasks
        .where((t) => t.status != 'COMPLETED' && t.status != 'CANCELLED')
        .length;
    final totalClientVisits = attP.fieldShops.fold<int>(
      0,
      (sum, s) => sum + (s.visitHistory.isNotEmpty ? s.visitHistory.length : s.visitCount),
    );

    final canFieldVisits = isFieldStaff || (user?.hasPermission('attendance.field_visit') ?? false);
    final canCalls = (user?.hasAnyPermission(['calls.make', 'calls.view_history', 'calls.log']) ?? false) ||
        dash.telecallerDailyTarget > 0;
    final canLeads = user?.hasAnyPermission(['leads.view', 'leads.view_assigned', 'leads.view_all', 'leads.create']) ?? false;
    final canCallbacks = (user?.hasAnyPermission(['callbacks.view', 'callbacks.manage']) ?? false) || canLeads;
    final canTasks = user?.hasAnyPermission(['tasks.view', 'tasks.view_own', 'tasks.view_assigned', 'tasks.execute', 'tasks.manage']) ?? false;
    final canBilling = user?.hasAnyPermission(['quotations.view', 'quotations.create', 'invoices.view', 'billing.view']) ?? false;

    final bool isTaskOnlyStaff = canTasks && !canFieldVisits && !canCalls && !canLeads && !canCallbacks;

    final List<_StatCardItem> cards = [];

    if (isTaskOnlyStaff) {
      final completedTasksCount = leadP.tasks.where((t) => t.status == 'COMPLETED').length;
      final highPriorityCount = leadP.tasks
          .where((t) =>
              t.status != 'COMPLETED' &&
              t.status != 'CANCELLED' &&
              (t.priority.toUpperCase() == 'HIGH' || t.priority.toUpperCase() == 'URGENT'))
          .length;
      cards.addAll([
        _StatCardItem(
          title: 'Pending Tasks',
          value: '$pendingTasksCount',
          subtitle: '${leadP.tasks.length} total assigned',
          icon: Icons.assignment_outlined,
          badge: 'Active',
          badgeColor: const Color(0xFF2563EB),
          accentGradient: const [Color(0xFF2563EB), Color(0xFF60A5FA)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
        _StatCardItem(
          title: 'Completed Tasks',
          value: '$completedTasksCount',
          subtitle: 'Finished & submitted',
          icon: Icons.task_alt_rounded,
          badge: 'Done',
          badgeColor: const Color(0xFF059669),
          accentGradient: const [Color(0xFF059669), Color(0xFF34D399)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
        _StatCardItem(
          title: 'High Priority',
          value: '$highPriorityCount',
          subtitle: highPriorityCount > 0 ? 'Needs attention' : 'All under control',
          icon: Icons.priority_high_rounded,
          badge: highPriorityCount > 0 ? 'Urgent' : 'Clear',
          badgeColor: highPriorityCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF059669),
          accentGradient: highPriorityCount > 0
              ? const [Color(0xFFDC2626), Color(0xFFF87171)]
              : const [Color(0xFF059669), Color(0xFF34D399)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
        _StatCardItem(
          title: 'Hours Today',
          value: '${attP.totalHoursToday.toStringAsFixed(1)}h',
          subtitle: '${attP.sessionsTodayCount} punch session(s)',
          icon: Icons.schedule_rounded,
          badge: 'Attendance',
          badgeColor: const Color(0xFF7C3AED),
          accentGradient: const [Color(0xFF7C3AED), Color(0xFFA78BFA)],
          onTap: () {},
        ),
      ]);
    } else if (canFieldVisits) {
      cards.add(
        _StatCardItem(
          title: 'Client Visits',
          value: '$totalClientVisits',
          subtitle: dash.telecallerVisitTarget > 0
              ? '${dash.telecallerVisitsInPeriod}/${dash.telecallerVisitTarget} ${_periodLabel(dash.telecallerVisitTargetPeriod).toLowerCase()}'
              : '${attP.fieldShops.length} clients • ${attP.sessionsTodayCount} today',
          icon: Icons.location_city_rounded,
          badge: 'Field',
          badgeColor: const Color(0xFF0284C7),
          accentGradient: const [Color(0xFF0284C7), Color(0xFF38BDF8)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ClientVisitsScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
      );
    }

    if (!isTaskOnlyStaff && canCalls) {
      cards.add(
        _StatCardItem(
          title: 'Calls Today',
          value: '${dash.telecallerCallsToday}',
          subtitle: dash.telecallerDailyTarget > 0
              ? '${dash.telecallerCallsInPeriod}/${dash.telecallerDailyTarget} ${_periodLabel(dash.telecallerCallTargetPeriod).toLowerCase()}'
              : '${dash.telecallerTalkTimeMinutes}m talk time',
          icon: Icons.call_rounded,
          badge: 'Calls',
          badgeColor: const Color(0xFF2563EB),
          accentGradient: const [Color(0xFF2563EB), Color(0xFF60A5FA)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LeadDirectoryScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
      );
    }

    if (!isTaskOnlyStaff && canLeads) {
      cards.add(
        _StatCardItem(
          title: 'Assigned Leads',
          value: '${dash.telecallerAssignedLeads}',
          subtitle: '${dash.telecallerCompletedLeads} converted',
          icon: Icons.assignment_ind_rounded,
          badge: 'Leads',
          badgeColor: const Color(0xFF10B981),
          accentGradient: const [Color(0xFF10B981), Color(0xFF34D399)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LeadDirectoryScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
      );
    }

    if (!isTaskOnlyStaff && canCallbacks) {
      cards.add(
        _StatCardItem(
          title: 'Callbacks Due',
          value: '${dash.telecallerCallbacksDueToday}',
          subtitle: dash.telecallerCallbacksOverdue > 0
              ? '${dash.telecallerCallbacksOverdue} overdue'
              : '${dash.telecallerCallbacksUpcoming} upcoming',
          icon: Icons.alarm_rounded,
          badge: dash.telecallerCallbacksOverdue > 0 ? 'Overdue' : 'Today',
          badgeColor: dash.telecallerCallbacksOverdue > 0
              ? const Color(0xFFDC2626)
              : const Color(0xFFD97706),
          accentGradient: dash.telecallerCallbacksOverdue > 0
              ? const [Color(0xFFDC2626), Color(0xFFF87171)]
              : const [Color(0xFFD97706), Color(0xFFF59E0B)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CallbackScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
      );
    }

    if (!isTaskOnlyStaff && canTasks) {
      cards.add(
        _StatCardItem(
          title: 'My Tasks',
          value: '$pendingTasksCount',
          subtitle: '${leadP.tasks.length} total assigned',
          icon: Icons.assignment_turned_in_rounded,
          badge: 'Tasks',
          badgeColor: const Color(0xFF7C3AED),
          accentGradient: const [Color(0xFF7C3AED), Color(0xFFA78BFA)],
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
            ).then((_) {
              if (mounted) _loadData();
            });
          },
        ),
      );
    }

    if (!isTaskOnlyStaff && canBilling && cards.length < 5) {
      cards.add(
        _StatCardItem(
          title: 'Quotations & Bills',
          value: '${dash.myQuotationsCount}',
          subtitle: '${dash.myInvoicesCount} bills created',
          icon: Icons.receipt_long_rounded,
          badge: 'Billing',
          badgeColor: const Color(0xFF059669),
          accentGradient: const [Color(0xFF059669), Color(0xFF34D399)],
          onTap: () {},
        ),
      );
    }

    if (cards.isEmpty) {
      return const SizedBox.shrink();
    }

    if (isDesktop) {
      return Row(
        children: cards
            .map((c) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: _buildStatCardView(c),
                  ),
                ))
            .toList(),
      );
    } else {
      final rows = <Widget>[];
      for (int i = 0; i < cards.length; i += 2) {
        if (i > 0) rows.add(const SizedBox(height: 10));
        if (i + 1 < cards.length) {
          rows.add(
            Row(
              children: [
                Expanded(child: _buildStatCardView(cards[i], isCompact: true)),
                const SizedBox(width: 10),
                Expanded(child: _buildStatCardView(cards[i + 1], isCompact: true)),
              ],
            ),
          );
        } else {
          rows.add(_buildStatCardView(cards[i], isCompact: true));
        }
      }
      return Column(children: rows);
    }
  }

  Widget _buildMyTasksWorkspaceCard(BuildContext context, bool isMobile) {
    final tasks = context.watch<LeadProvider>().tasks;
    final activeTasks = tasks.where((t) => t.status != 'COMPLETED' && t.status != 'CANCELLED').toList();
    final displayTasks = activeTasks.isNotEmpty ? activeTasks.take(8).toList() : tasks.take(8).toList();

    Color statusColor(String st) {
      switch (st.toUpperCase()) {
        case 'COMPLETED':
          return const Color(0xFF059669);
        case 'IN_PROGRESS':
          return const Color(0xFF2563EB);
        case 'CANCELLED':
          return const Color(0xFFDC2626);
        default:
          return const Color(0xFFD97706);
      }
    }

    Color priorityColor(String pr) {
      switch (pr.toUpperCase()) {
        case 'URGENT':
        case 'HIGH':
          return const Color(0xFFDC2626);
        case 'LOW':
          return const Color(0xFF64748B);
        default:
          return const Color(0xFFD97706);
      }
    }

    return Container(
      padding: EdgeInsets.all(isMobile ? 14 : 18),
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
                  color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.assignment_turned_in_rounded, size: 18, color: Color(0xFF2563EB)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'My Assigned Tasks',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      '${activeTasks.length} active • ${tasks.length} total assigned',
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
                  ).then((_) {
                    if (mounted) _loadData();
                  });
                },
                icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                label: Text('Open All Tasks',
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          if (displayTasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.task_alt_rounded, size: 36, color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 8),
                    Text(
                      'No tasks assigned yet',
                      style: GoogleFonts.inter(
                          fontSize: 13.5, fontWeight: FontWeight.w700, color: const Color(0xFF475569)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tasks assigned to you by your manager will appear here.',
                      style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 10),
              itemCount: displayTasks.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final t = displayTasks[idx];
                final stColor = statusColor(t.status);
                final prColor = priorityColor(t.priority);
                return InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CallingTasksScreen()),
                    ).then((_) {
                      if (mounted) _loadData();
                    });
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.title,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (t.description.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  t.description,
                                  style: GoogleFonts.inter(fontSize: 11.5, color: const Color(0xFF64748B)),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                              if (t.dueDate != null && t.dueDate!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(Icons.event_outlined, size: 12, color: Color(0xFF64748B)),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Due: ${t.dueDate}',
                                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: stColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                t.status.replaceAll('_', ' '),
                                style: GoogleFonts.inter(
                                    fontSize: 10, fontWeight: FontWeight.w800, color: stColor),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t.priority,
                              style: GoogleFonts.inter(
                                  fontSize: 10, fontWeight: FontWeight.w700, color: prColor),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildStatCardView(_StatCardItem item, {bool isCompact = false}) {
    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.all(isCompact ? 12 : 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: item.accentGradient),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(item.icon, size: 15, color: Colors.white),
                ),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: item.badgeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: item.badgeColor.withValues(alpha: 0.25)),
                    ),
                    child: Text(
                      item.badge,
                      style: GoogleFonts.inter(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: item.badgeColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: isCompact ? 8 : 10),
            Text(
              item.value,
              style: GoogleFonts.inter(
                fontSize: isCompact ? 19 : 22,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF0F172A),
                letterSpacing: -0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              item.title,
              style: GoogleFonts.inter(
                fontSize: isCompact ? 11.5 : 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF334155),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              item.subtitle,
              style: GoogleFonts.inter(
                fontSize: isCompact ? 10 : 10.5,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF64748B),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 4. PRIMARY CALLING WORKSTATION QUEUE
  // ==========================================
  Widget _buildMyAssignedLeadsQueue(BuildContext context, bool isMobile, String companyName) {
    final leadProvider = context.watch<LeadProvider>();
    final currentUserId = context.read<AuthProvider>().currentUser?.id;
    final allLeads = currentUserId != null
        ? leadProvider.leads.where((l) => l.assignedTo == currentUserId).toList()
        : leadProvider.leads;

    final filteredLeads = allLeads.where((lead) {
      if (_selectedStatusFilter != 'ALL') {
        if (_selectedStatusFilter == 'NEW' && !lead.status.toUpperCase().contains('NEW')) return false;
        if (_selectedStatusFilter == 'INTERESTED' && !lead.status.toUpperCase().contains('INTERESTED')) return false;
        if (_selectedStatusFilter == 'CALLBACK' && !lead.status.toUpperCase().contains('CALLBACK')) return false;
      }
      if (_queueSearchQuery.isNotEmpty) {
        final q = _queueSearchQuery.toLowerCase();
        final name = lead.fullName.toLowerCase();
        final phone = lead.phoneNumber.toLowerCase();
        final city = lead.city.toLowerCase();
        return name.contains(q) || phone.contains(q) || city.contains(q);
      }
      return true;
    }).toList();

    return Container(
      padding: EdgeInsets.all(isMobile ? 16 : 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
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
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF10B981)]),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.playlist_play_rounded, size: 20, color: Colors.white),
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
                                  'My Assigned Calling Queue',
                                  style: GoogleFonts.inter(fontSize: isMobile ? 14 : 16, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFA7F3D0)),
                                ),
                                child: Text(
                                  '${allLeads.length} Total',
                                  style: GoogleFonts.inter(fontSize: 9.5, fontWeight: FontWeight.w800, color: const Color(0xFF2563EB)),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Instant 1-tap call, WhatsApp follow-up & quotation',
                            style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LeadDirectoryScreen()));
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: isMobile ? 6 : 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF2563EB)),
                label: Text('All Leads', style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFF2563EB))),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Search Box & Filter Chips
          TextField(
            onChanged: (val) => setState(() => _queueSearchQuery = val.trim()),
            style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF0F172A)),
            decoration: InputDecoration(
              hintText: 'Search assigned leads by name, phone or city...',
              hintStyle: GoogleFonts.inter(color: const Color(0xFF94A3B8), fontSize: 12),
              prefixIcon: const Icon(Icons.search_rounded, size: 17, color: Color(0xFF64748B)),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
            ),
          ),
          const SizedBox(height: 10),

          // Filter Chips Row
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildQueueFilterChip('ALL', 'All Leads (${allLeads.length})'),
              _buildQueueFilterChip('NEW', 'New / Uncalled'),
              _buildQueueFilterChip('INTERESTED', 'Interested'),
              _buildQueueFilterChip('CALLBACK', 'Callbacks'),
            ],
          ),
          const SizedBox(height: 14),

          if (filteredLeads.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              child: Center(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.search_off_rounded, color: Color(0xFF94A3B8), size: 28),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No matching assigned leads',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Try adjusting your search query or status filter above.',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredLeads.take(6).length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final lead = filteredLeads[index];
                return _buildQueueLeadTile(context, lead, isMobile, companyName);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildQueueFilterChip(String filterKey, String label) {
    final isSelected = _selectedStatusFilter == filterKey;
    return InkWell(
      onTap: () => setState(() => _selectedStatusFilter = filterKey),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _buildQueueLeadTile(BuildContext context, LeadModel lead, bool isMobile, String companyName) {
    final statusColor = _getOutcomeColor(lead.status);

    if (isMobile) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Avatar, Name + Status
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.12),
                  child: Text(
                    lead.fullName.isNotEmpty ? lead.fullName[0].toUpperCase() : 'L',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800, color: const Color(0xFF2563EB)),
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
                              lead.fullName,
                              style: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: statusColor.withValues(alpha: 0.25)),
                            ),
                            child: Text(
                              lead.status.replaceAll('_', ' '),
                              style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w800, color: statusColor),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${lead.phoneNumber}${lead.city.isNotEmpty ? ' • ${lead.city}' : ''}',
                        style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B), fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(color: Color(0xFFE2E8F0), height: 1),
            const SizedBox(height: 8),

            // Clean 4-Action Touch Strip on Mobile: Call, WhatsApp, Log Outcome, Quote
            Row(
              children: [
                // 1. Direct Dial
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final phone = lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber;
                      final uri = Uri.parse('tel:$phone');
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri);
                      }
                      if (context.mounted) {
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => CallOutcomeDialog(
                            leadId: lead.id,
                            leadName: lead.fullName,
                            phoneNumber: lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber,
                          ),
                        ).then((_) => _loadData());
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.call_rounded, size: 14, color: Colors.white),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Call',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),

                // 2. WhatsApp
                Expanded(
                  child: InkWell(
                    onTap: () {
                      _openWhatsApp(
                        phone: lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber,
                        name: lead.fullName,
                        companyName: companyName,
                      );
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF25D366).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF25D366).withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.chat_bubble_outline_rounded, size: 13, color: Color(0xFF075E54)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              isMobile ? 'Chat' : 'WhatsApp',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF075E54)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),

                // 3. Log Outcome
                Expanded(
                  child: InkWell(
                    onTap: () {
                      showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => CallOutcomeDialog(
                          leadId: lead.id,
                          leadName: lead.fullName,
                          phoneNumber: lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber,
                        ),
                      ).then((_) => _loadData());
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.add_task_rounded, size: 13, color: Color(0xFF2563EB)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Outcome',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF2563EB)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),

                // 4. Quote
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => QuotationFormDialog(lead: lead),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.request_quote_rounded, size: 13, color: Color(0xFFB45309)),
                          const SizedBox(width: 4),
                          Text(
                            'Quote',
                            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFB45309)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.12),
            child: Text(
              lead.fullName.isNotEmpty ? lead.fullName[0].toUpperCase() : 'L',
              style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF2563EB)),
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
                        lead.fullName,
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        lead.status,
                        style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w800, color: statusColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${lead.phoneNumber}${lead.city.isNotEmpty ? ' • ${lead.city}' : ''}',
                  style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Wrap(
            spacing: 6,
            children: [
              // 1. Call Button
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.12),
                  foregroundColor: const Color(0xFF2563EB),
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(34, 34),
                ),
                icon: const Icon(Icons.call_rounded, size: 16),
                tooltip: 'Direct Call',
                onPressed: () async {
                  final phone = lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber;
                  final uri = Uri.parse('tel:$phone');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri);
                  }
                  if (context.mounted) {
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => CallOutcomeDialog(
                        leadId: lead.id,
                        leadName: lead.fullName,
                        phoneNumber: lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber,
                      ),
                    ).then((_) => _loadData());
                  }
                },
              ),

              // 2. WhatsApp Button
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366).withValues(alpha: 0.14),
                  foregroundColor: const Color(0xFF075E54),
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(34, 34),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                tooltip: 'WhatsApp Message',
                onPressed: () {
                  _openWhatsApp(
                    phone: lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber,
                    name: lead.fullName,
                    companyName: companyName,
                  );
                },
              ),

              // 3. Log Outcome Button
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.1),
                  foregroundColor: const Color(0xFF2563EB),
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(34, 34),
                ),
                icon: const Icon(Icons.add_task_rounded, size: 16),
                tooltip: 'Log Call Outcome',
                onPressed: () {
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => CallOutcomeDialog(
                      leadId: lead.id,
                      leadName: lead.fullName,
                      phoneNumber: lead.normalizedPhone.isNotEmpty ? lead.normalizedPhone : lead.phoneNumber,
                    ),
                  ).then((_) => _loadData());
                },
              ),

              // 4. Send Quotation Button
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                  foregroundColor: const Color(0xFFB45309),
                  padding: const EdgeInsets.all(8),
                  minimumSize: const Size(34, 34),
                ),
                icon: const Icon(Icons.request_quote_rounded, size: 16),
                tooltip: 'Create Quotation',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => QuotationFormDialog(lead: lead),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 5. PRIORITY CALLBACKS CARD
  // ==========================================
  Widget _buildPriorityCallbacksCard(BuildContext context, DashboardProvider dash, bool isMobile) {
    return Container(
      padding: EdgeInsets.all(isMobile ? 16 : 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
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
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFF59E0B)),
                      ),
                      child: const Icon(Icons.phone_callback_rounded, color: Color(0xFFB45309), size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Priority Callbacks Due',
                            style: GoogleFonts.inter(fontSize: isMobile ? 14 : 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Scheduled customer return calls',
                            style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const CallbackScreen()));
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: isMobile ? 6 : 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('View All', style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFF2563EB))),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (dash.telecallerDueCallbacks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 28),
                    const SizedBox(height: 8),
                    Text(
                      'All callbacks cleared!',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'No urgent callbacks scheduled for right now.',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: dash.telecallerDueCallbacks.take(4).length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final cb = dash.telecallerDueCallbacks[index];
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: const Icon(Icons.phone_callback_rounded, color: Color(0xFFB45309), size: 14),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cb.leadName,
                              style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 12.5, color: const Color(0xFF0F172A)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              cb.leadPhone,
                              style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                            ),
                            if (cb.initialNotes.isNotEmpty)
                              Text(
                                cb.initialNotes,
                                style: GoogleFonts.inter(fontSize: 10.5, color: const Color(0xFF475569), fontStyle: FontStyle.italic),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const CallbackScreen()));
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            'Open',
                            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ==========================================
  // 6. RECENT ACTIVITY LEDGER
  // ==========================================
  Widget _buildRecentActivityLedger(DashboardProvider dash, bool isMobile) {
    return Container(
      padding: EdgeInsets.all(isMobile ? 16 : 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 16,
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
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: const Icon(Icons.history_rounded, size: 18, color: Color(0xFF2563EB)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Recent Telecalling Log',
                            style: GoogleFonts.inter(fontSize: isMobile ? 14 : 15, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Live audit of dials completed today',
                            style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Text(
                  'TODAY',
                  style: GoogleFonts.inter(fontSize: 9.5, fontWeight: FontWeight.w800, color: const Color(0xFF2563EB)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (dash.telecallerRecentCalls.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.phone_in_talk_rounded, color: Color(0xFF94A3B8), size: 28),
                    const SizedBox(height: 8),
                    Text(
                      'No calls logged yet today',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF334155)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Dial your assigned leads above to start logging calls!',
                      style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: dash.telecallerRecentCalls.take(4).length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final call = dash.telecallerRecentCalls[index];
                final outcomeColor = _getOutcomeColor(call.outcome);

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: outcomeColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          border: Border.all(color: outcomeColor.withValues(alpha: 0.35)),
                        ),
                        child: Icon(Icons.call_made_rounded, color: outcomeColor, size: 14),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    call.leadName,
                                    style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 12.5, color: const Color(0xFF0F172A)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: outcomeColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    call.outcome,
                                    style: GoogleFonts.inter(fontSize: 9.5, fontWeight: FontWeight.w700, color: outcomeColor),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${call.leadPhone}${call.durationSeconds > 0 ? ' • ${call.durationSeconds}s duration' : ''}',
                              style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _StatCardItem {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final String badge;
  final Color badgeColor;
  final List<Color> accentGradient;
  final VoidCallback onTap;

  _StatCardItem({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.badge,
    required this.badgeColor,
    required this.accentGradient,
    required this.onTap,
  });
}
