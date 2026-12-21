class DashboardKpis {
  final int totalRegisteredLeads;
  final int newlyImportedLeads;
  final int assignedLeads;
  final int unassignedLeads;
  final int callsLoggedToday;
  final int callsLoggedTotal;
  final int completedLeads;
  final int totalCustomers;
  final int scheduledCallbacks;
  final int completedCallbacks;
  final int overdueCallbacks;
  final int totalCompanies;
  final int activeCompanies;
  final int suspendedCompanies;
  final int totalEmployees;

  DashboardKpis({
    this.totalRegisteredLeads = 0,
    this.newlyImportedLeads = 0,
    this.assignedLeads = 0,
    this.unassignedLeads = 0,
    this.callsLoggedToday = 0,
    this.callsLoggedTotal = 0,
    this.completedLeads = 0,
    this.totalCustomers = 0,
    this.scheduledCallbacks = 0,
    this.completedCallbacks = 0,
    this.overdueCallbacks = 0,
    this.totalCompanies = 0,
    this.activeCompanies = 0,
    this.suspendedCompanies = 0,
    this.totalEmployees = 0,
  });

  factory DashboardKpis.fromJson(Map<String, dynamic> json) {
    return DashboardKpis(
      totalRegisteredLeads: json['total_registered_leads'] ?? 0,
      newlyImportedLeads: json['newly_imported_leads'] ?? 0,
      assignedLeads: json['assigned_leads'] ?? 0,
      unassignedLeads: json['unassigned_leads'] ?? 0,
      callsLoggedToday: json['calls_logged_today'] ?? 0,
      callsLoggedTotal: json['calls_logged_total'] ?? 0,
      completedLeads: json['completed_leads'] ?? 0,
      totalCustomers: json['total_customers'] ?? 0,
      scheduledCallbacks: json['scheduled_callbacks'] ?? 0,
      completedCallbacks: json['completed_callbacks'] ?? 0,
      overdueCallbacks: json['overdue_callbacks'] ?? 0,
      totalCompanies: json['total_companies'] ?? 0,
      activeCompanies: json['active_companies'] ?? 0,
      suspendedCompanies: json['suspended_companies'] ?? 0,
      totalEmployees: json['total_employees'] ?? 0,
    );
  }
}

class RecentCompanyItem {
  final String id;
  final String name;
  final String status;
  final String email;
  final int userCount;
  final int leadCount;
  final DateTime? createdAt;

  RecentCompanyItem({
    required this.id,
    required this.name,
    required this.status,
    required this.email,
    required this.userCount,
    required this.leadCount,
    this.createdAt,
  });

  factory RecentCompanyItem.fromJson(Map<String, dynamic> json) {
    return RecentCompanyItem(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? 'Company',
      status: json['status'] ?? 'ACTIVE',
      email: json['contact_email'] ?? '',
      userCount: json['user_count'] ?? 0,
      leadCount: json['lead_count'] ?? 0,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }
}

class EmployeePerformanceItem {
  final String employeeId;
  final String name;
  final String email;
  final int assignedLeads;
  final int callsToday;
  final int dailyTarget;
  final int callsTotal;
  final int completedLeads;
  final int callbacksDue;
  final int callbacksDone;
  final int callbacksOverdue;
  final String? lastActivity;

  EmployeePerformanceItem({
    required this.employeeId,
    required this.name,
    required this.email,
    required this.assignedLeads,
    required this.callsToday,
    required this.dailyTarget,
    required this.callsTotal,
    required this.completedLeads,
    required this.callbacksDue,
    required this.callbacksDone,
    required this.callbacksOverdue,
    this.lastActivity,
  });

  factory EmployeePerformanceItem.fromJson(Map<String, dynamic> json) {
    return EmployeePerformanceItem(
      employeeId: json['employee_id']?.toString() ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      assignedLeads: json['assigned_leads'] ?? 0,
      callsToday: json['calls_today'] ?? 0,
      dailyTarget: json['daily_target'] ?? 50,
      callsTotal: json['calls_total'] ?? 0,
      completedLeads: json['completed_leads'] ?? 0,
      callbacksDue: json['callbacks_due'] ?? 0,
      callbacksDone: json['callbacks_done'] ?? 0,
      callbacksOverdue: json['callbacks_overdue'] ?? 0,
      lastActivity: json['last_activity'],
    );
  }
}

class BranchSalesItem {
  final String branchId;
  final String branchName;
  final String branchCode;
  final int quotationsCount;
  final double quotationsValue;
  final int invoicesCount;
  final double totalSales;
  final double collectedAmount;
  final double pendingBalance;
  final int leadsCount;
  final int callsToday;

  BranchSalesItem({
    required this.branchId,
    required this.branchName,
    this.branchCode = '',
    this.quotationsCount = 0,
    this.quotationsValue = 0.0,
    this.invoicesCount = 0,
    this.totalSales = 0.0,
    this.collectedAmount = 0.0,
    this.pendingBalance = 0.0,
    this.leadsCount = 0,
    this.callsToday = 0,
  });

  factory BranchSalesItem.fromJson(Map<String, dynamic> json) {
    return BranchSalesItem(
      branchId: json['branch_id']?.toString() ?? '',
      branchName: json['branch_name']?.toString() ?? 'Branch',
      branchCode: json['branch_code']?.toString() ?? '',
      quotationsCount: json['quotations_count'] ?? 0,
      quotationsValue: (json['quotations_value'] as num?)?.toDouble() ?? 0.0,
      invoicesCount: json['invoices_count'] ?? 0,
      totalSales: (json['total_sales'] as num?)?.toDouble() ?? 0.0,
      collectedAmount: (json['collected_amount'] as num?)?.toDouble() ?? 0.0,
      pendingBalance: (json['pending_balance'] as num?)?.toDouble() ?? 0.0,
      leadsCount: json['leads_count'] ?? 0,
      callsToday: json['calls_today'] ?? 0,
    );
  }
}
