import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_back_button.dart';
import '../../providers/auth_provider.dart';
import '../../providers/employee_provider.dart';
import '../../providers/lead_provider.dart';
import '../../routes/app_routes.dart';
import 'visited_shops_tab.dart';

class ClientVisitsScreen extends StatefulWidget {
  const ClientVisitsScreen({super.key});

  @override
  State<ClientVisitsScreen> createState() => _ClientVisitsScreenState();
}

class _ClientVisitsScreenState extends State<ClientVisitsScreen> {
  final GlobalKey<VisitedShopsTabState> _tabKey = GlobalKey<VisitedShopsTabState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LeadProvider>().fetchBranches();
      final user = context.read<AuthProvider>().currentUser;
      final canViewAll = user?.isSuperAdmin == true ||
          user?.isCompanyAdmin == true ||
          user?.isManager == true ||
          (user?.hasPermission('attendance.view_team_board') == true);
      if (canViewAll) {
        context.read<EmployeeProvider>().fetchEmployees();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveLayout.isMobile(context);
    final user = context.watch<AuthProvider>().currentUser;
    final canViewAll = user?.isSuperAdmin == true ||
        user?.isCompanyAdmin == true ||
        user?.isManager == true ||
        (user?.hasPermission('attendance.view_team_board') == true);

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
                                'Client Visits',
                                style: GoogleFonts.inter(
                                  fontSize: isMobile ? 18 : 22,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF0F172A),
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                canViewAll
                                    ? 'Track all visited clients, sites & locations across field staff and convert to Leads or Customers'
                                    : 'Your visited clients, sites & locations — manage details and convert to Leads or Customers',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF64748B),
                                ),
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
                    icon: const Icon(Icons.refresh_rounded, color: AppColors.neonCyan),
                    tooltip: 'Refresh Client Visits',
                    onPressed: () => _tabKey.currentState?.reload(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: VisitedShopsTab(key: _tabKey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
