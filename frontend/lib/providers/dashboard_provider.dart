import 'package:flutter/material.dart';
import '../core/network/api_client.dart';
import '../models/dashboard_model.dart';
import '../models/call_model.dart';
import '../models/callback_model.dart';

class DashboardProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _errorMessage;

  DashboardKpis _adminKpis = DashboardKpis();
  List<dynamic> _outcomeCounts = [];
  List<dynamic> _activityTimeline = [];
  List<EmployeePerformanceItem> _employeePerformance = [];
  List<BranchSalesItem> _branchSales = [];
  List<RecentCompanyItem> _recentCompanies = [];
  int _onboardingRate = 75;

  // Telecaller Dashboard
  int _telecallerAssignedLeads = 0;
  int _telecallerCompletedLeads = 0;
  int _telecallerCallsToday = 0;
  int _telecallerDailyTarget = 0;
  String _telecallerCallTargetPeriod = 'DAILY';
  int _telecallerCallsInPeriod = 0;
  int _telecallerVisitTarget = 0;
  String _telecallerVisitTargetPeriod = 'DAILY';
  int _telecallerVisitsInPeriod = 0;
  int _myQuotationsCount = 0;
  int _myInvoicesCount = 0;
  int _telecallerCallbacksDueToday = 0;
  int _telecallerCallbacksUpcoming = 0;
  int _telecallerCallbacksOverdue = 0;
  int _telecallerInterestedCount = 0;
  double _telecallerTalkTimeMinutes = 0.0;
  List<CallAttemptModel> _telecallerRecentCalls = [];
  List<CallbackModel> _telecallerDueCallbacks = [];

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  DashboardKpis get adminKpis => _adminKpis;
  List<dynamic> get outcomeCounts => _outcomeCounts;
  List<dynamic> get activityTimeline => _activityTimeline;
  List<EmployeePerformanceItem> get employeePerformance => _employeePerformance;
  List<BranchSalesItem> get branchSales => _branchSales;
  List<RecentCompanyItem> get recentCompanies => _recentCompanies;
  int get onboardingRate => _onboardingRate;

  int get telecallerAssignedLeads => _telecallerAssignedLeads;
  int get telecallerCompletedLeads => _telecallerCompletedLeads;
  int get telecallerCallsToday => _telecallerCallsToday;
  int get telecallerDailyTarget => _telecallerDailyTarget;
  String get telecallerCallTargetPeriod => _telecallerCallTargetPeriod;
  int get telecallerCallsInPeriod => _telecallerCallsInPeriod;
  int get telecallerVisitTarget => _telecallerVisitTarget;
  String get telecallerVisitTargetPeriod => _telecallerVisitTargetPeriod;
  int get telecallerVisitsInPeriod => _telecallerVisitsInPeriod;
  int get myQuotationsCount => _myQuotationsCount;
  int get myInvoicesCount => _myInvoicesCount;
  int get telecallerCallbacksDueToday => _telecallerCallbacksDueToday;
  int get telecallerCallbacksUpcoming => _telecallerCallbacksUpcoming;
  int get telecallerCallbacksOverdue => _telecallerCallbacksOverdue;
  int get telecallerInterestedCount => _telecallerInterestedCount;
  double get telecallerTalkTimeMinutes => _telecallerTalkTimeMinutes;
  List<CallAttemptModel> get telecallerRecentCalls => _telecallerRecentCalls;
  List<CallbackModel> get telecallerDueCallbacks => _telecallerDueCallbacks;

  Future<void> fetchAdminDashboard({String? branchId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final query = (branchId != null && branchId.isNotEmpty && branchId != 'ALL')
          ? '?branch_id=${Uri.encodeComponent(branchId)}'
          : '';
      final res = await ApiClient.get('/analytics/admin-dashboard/$query');
      if (res['kpis'] != null) {
        _adminKpis = DashboardKpis.fromJson(res['kpis']);
      }
      _outcomeCounts = res['outcomes'] ?? [];
      _activityTimeline = res['activity_timeline'] ?? [];
      if (res['employee_performance'] != null) {
        _employeePerformance = (res['employee_performance'] as List)
            .map((e) => EmployeePerformanceItem.fromJson(e))
            .toList();
      }
      if (res['branch_sales'] != null) {
        _branchSales = (res['branch_sales'] as List)
            .map((b) => BranchSalesItem.fromJson(b))
            .toList();
      }
      if (res['recent_companies'] != null) {
        _recentCompanies = (res['recent_companies'] as List)
            .map((c) => RecentCompanyItem.fromJson(c))
            .toList();
      }
      _onboardingRate = res['onboarding_rate'] ?? 75;
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchTelecallerDashboard() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await ApiClient.get('/analytics/telecaller-dashboard/');
      final kpis = res['kpis'] ?? {};
      _telecallerAssignedLeads = kpis['assigned_leads'] ?? 0;
      _telecallerCompletedLeads = kpis['completed_leads'] ?? 0;
      _telecallerCallsToday = kpis['calls_today'] ?? 0;
      _telecallerDailyTarget = kpis['daily_target'] ?? 0;
      _telecallerCallTargetPeriod = (kpis['call_target_period'] ?? 'DAILY').toString();
      _telecallerCallsInPeriod = kpis['calls_in_period'] ?? _telecallerCallsToday;
      _telecallerVisitTarget = kpis['visit_target'] ?? 0;
      _telecallerVisitTargetPeriod = (kpis['visit_target_period'] ?? 'DAILY').toString();
      _telecallerVisitsInPeriod = kpis['visits_in_period'] ?? 0;
      _myQuotationsCount = kpis['my_quotations_count'] ?? 0;
      _myInvoicesCount = kpis['my_invoices_count'] ?? 0;
      _telecallerCallbacksDueToday = kpis['callbacks_due_today'] ?? 0;
      _telecallerCallbacksUpcoming = kpis['callbacks_upcoming'] ?? 0;
      _telecallerCallbacksOverdue = kpis['callbacks_overdue'] ?? 0;

      _telecallerInterestedCount = kpis['interested_count'] ?? 0;
      _telecallerTalkTimeMinutes = (kpis['talk_time_minutes'] is num) ? (kpis['talk_time_minutes'] as num).toDouble() : 0.0;

      if (res['recent_calls'] != null) {
        _telecallerRecentCalls = (res['recent_calls'] as List)
            .map((c) => CallAttemptModel.fromJson(c))
            .toList();
      }

      if (res['due_callbacks'] != null) {
        _telecallerDueCallbacks = (res['due_callbacks'] as List)
            .map((cb) => CallbackModel.fromJson(cb))
            .toList();
      }
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
