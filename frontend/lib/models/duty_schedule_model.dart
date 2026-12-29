class DutyScheduleModel {
  final String id;
  final String employeeId;
  final String employeeName;
  final String employeeEmail;
  final String employeeBranchName;
  final String employeeDepartmentName;
  final String createdByName;
  final String dutyMode; // FIELD_STAFF or GEOFENCE
  final String startDate;
  final String endDate;
  final List<String> extraPermissions;
  final List<String> effectivePermissions;
  final String notes;
  final String status; // SCHEDULED or CANCELLED
  final String liveState; // ACTIVE, UPCOMING, COMPLETED, CANCELLED
  final String cancelledByName;

  DutyScheduleModel({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    this.employeeEmail = '',
    this.employeeBranchName = '',
    this.employeeDepartmentName = '',
    this.createdByName = '',
    required this.dutyMode,
    required this.startDate,
    required this.endDate,
    this.extraPermissions = const [],
    this.effectivePermissions = const [],
    this.notes = '',
    this.status = 'SCHEDULED',
    this.liveState = 'UPCOMING',
    this.cancelledByName = '',
  });

  bool get isFieldDuty => dutyMode == 'FIELD_STAFF';
  bool get isActive => liveState == 'ACTIVE';
  bool get isUpcoming => liveState == 'UPCOMING';
  bool get isCompleted => liveState == 'COMPLETED';
  bool get isCancelled => liveState == 'CANCELLED' || status == 'CANCELLED';

  factory DutyScheduleModel.fromJson(Map<String, dynamic> json) {
    List<String> parseList(dynamic raw) {
      if (raw is List) {
        return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      }
      return [];
    }

    return DutyScheduleModel(
      id: json['id']?.toString() ?? '',
      employeeId: json['employee']?.toString() ?? '',
      employeeName: (json['employee_name'] ?? '').toString(),
      employeeEmail: (json['employee_email'] ?? '').toString(),
      employeeBranchName: (json['employee_branch_name'] ?? '').toString(),
      employeeDepartmentName: (json['employee_department_name'] ?? '').toString(),
      createdByName: (json['created_by_name'] ?? '').toString(),
      dutyMode: (json['duty_mode'] ?? 'FIELD_STAFF').toString(),
      startDate: (json['start_date'] ?? '').toString(),
      endDate: (json['end_date'] ?? '').toString(),
      extraPermissions: parseList(json['extra_permissions']),
      effectivePermissions: parseList(json['effective_permissions']),
      notes: (json['notes'] ?? '').toString(),
      status: (json['status'] ?? 'SCHEDULED').toString(),
      liveState: (json['live_state'] ?? 'UPCOMING').toString(),
      cancelledByName: (json['cancelled_by_name'] ?? '').toString(),
    );
  }
}
