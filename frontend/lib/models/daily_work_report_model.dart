class DailyWorkReportModel {
  final String id;
  final String employeeId;
  final String employeeName;
  final String employeeEmail;
  final String employeeBranchName;
  final String? taskId;
  final String taskTitle;
  final bool isOtherWork;
  final String workDate;
  final String workTitle;
  final String summary;
  final String status; // COMPLETED, IN_PROGRESS, BLOCKED
  final bool isPrivate;
  final String managerNote;
  final DateTime? createdAt;

  DailyWorkReportModel({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    this.employeeEmail = '',
    this.employeeBranchName = '',
    this.taskId,
    this.taskTitle = '',
    this.isOtherWork = false,
    required this.workDate,
    required this.workTitle,
    required this.summary,
    this.status = 'COMPLETED',
    this.isPrivate = false,
    this.managerNote = '',
    this.createdAt,
  });

  factory DailyWorkReportModel.fromJson(Map<String, dynamic> json) {
    return DailyWorkReportModel(
      id: json['id']?.toString() ?? '',
      employeeId: json['employee']?.toString() ?? '',
      employeeName: (json['employee_name'] ?? '').toString(),
      employeeEmail: (json['employee_email'] ?? '').toString(),
      employeeBranchName: (json['employee_branch_name'] ?? '').toString(),
      taskId: json['task']?.toString(),
      taskTitle: (json['task_title'] ?? '').toString(),
      isOtherWork: json['is_other_work'] == true || json['task'] == null,
      workDate: (json['work_date'] ?? '').toString(),
      workTitle: (json['work_title'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      status: (json['status'] ?? 'COMPLETED').toString(),
      isPrivate: json['is_private'] == true,
      managerNote: (json['manager_note'] ?? '').toString(),
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
    );
  }
}
