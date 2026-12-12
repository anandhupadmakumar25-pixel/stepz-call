class BranchModel {
  final String id;
  final String name;
  final String code;
  final String address;
  final String logo;
  final String effectiveLogo;
  final double? latitude;
  final double? longitude;
  final int radiusMeters;
  final bool geofenceEnabled;
  final bool isActive;
  final int leadCount;
  final int employeeCount;

  BranchModel({
    required this.id,
    required this.name,
    this.code = '',
    this.address = '',
    this.logo = '',
    this.effectiveLogo = '',
    this.latitude,
    this.longitude,
    this.radiusMeters = 100,
    this.geofenceEnabled = true,
    this.isActive = true,
    this.leadCount = 0,
    this.employeeCount = 0,
  });

  factory BranchModel.fromJson(Map<String, dynamic> json) {
    double? parseCoord(dynamic val) {
      if (val == null) return null;
      if (val is num) return val.toDouble();
      return double.tryParse(val.toString());
    }

    return BranchModel(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? '',
      code: json['code'] ?? '',
      address: json['address'] ?? '',
      logo: json['logo']?.toString() ?? '',
      effectiveLogo: json['effective_logo']?.toString() ?? (json['logo']?.toString() ?? ''),
      latitude: parseCoord(json['latitude']),
      longitude: parseCoord(json['longitude']),
      radiusMeters: json['radius_meters'] is int ? json['radius_meters'] : (int.tryParse(json['radius_meters']?.toString() ?? '100') ?? 100),
      geofenceEnabled: json['geofence_enabled'] ?? true,
      isActive: json['is_active'] ?? true,
      leadCount: json['lead_count'] ?? 0,
      employeeCount: json['employee_count'] ?? 0,
    );
  }
}

class LeadCategoryModel {
  final String id;
  final String name;
  final String colorCode;
  final String description;
  final bool isActive;
  final int leadCount;

  String get color => colorCode;

  LeadCategoryModel({
    required this.id,
    required this.name,
    this.colorCode = '#6366F1',
    this.description = '',
    this.isActive = true,
    this.leadCount = 0,
  });

  factory LeadCategoryModel.fromJson(Map<String, dynamic> json) {
    return LeadCategoryModel(
      id: json['id']?.toString() ?? '',
      name: json['name'] ?? '',
      colorCode: json['color_code'] ?? '#6366F1',
      description: json['description'] ?? '',
      isActive: json['is_active'] ?? true,
      leadCount: json['lead_count'] ?? 0,
    );
  }
}

class CallingTaskModel {
  final String id;
  final String title;
  final String description;
  final String taskType;
  final String targetRole;
  final String? branchId;
  final String? branchName;
  final String? categoryId;
  final String? categoryName;
  final String? categoryColor;
  final String? assignedToId;
  final String? assignedToName;
  final String assignedToRole;
  final String? createdByName;
  final String priority;
  final String status;
  final String? dueDate;
  final String completionReport;
  final String? reportSubmittedAt;
  final int targetCount;
  final int totalLeadsCount;
  final int completedLeadsCount;
  final int inProgressLeadsCount;
  final double progressPercent;
  final String createdAt;

  CallingTaskModel({
    required this.id,
    required this.title,
    this.description = '',
    this.taskType = 'GENERAL',
    this.targetRole = '',
    this.branchId,
    this.branchName,
    this.categoryId,
    this.categoryName,
    this.categoryColor,
    this.assignedToId,
    this.assignedToName,
    this.assignedToRole = '',
    this.createdByName,
    this.priority = 'MEDIUM',
    this.status = 'PENDING',
    this.dueDate,
    this.completionReport = '',
    this.reportSubmittedAt,
    this.targetCount = 0,
    this.totalLeadsCount = 0,
    this.completedLeadsCount = 0,
    this.inProgressLeadsCount = 0,
    this.progressPercent = 0.0,
    required this.createdAt,
  });

  factory CallingTaskModel.fromJson(Map<String, dynamic> json) {
    return CallingTaskModel(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      taskType: json['task_type']?.toString() ?? 'GENERAL',
      targetRole: json['target_role']?.toString() ?? '',
      branchId: json['branch']?.toString(),
      branchName: json['branch_name'],
      categoryId: json['category']?.toString(),
      categoryName: json['category_name'],
      categoryColor: json['category_color'] ?? '#6366F1',
      assignedToId: json['assigned_to']?.toString(),
      assignedToName: json['assigned_to_name'],
      assignedToRole: json['assigned_to_role']?.toString() ?? '',
      createdByName: json['created_by_name'],
      priority: json['priority'] ?? 'MEDIUM',
      status: json['status'] ?? 'PENDING',
      dueDate: json['due_date'],
      completionReport: json['completion_report']?.toString() ?? '',
      reportSubmittedAt: json['report_submitted_at']?.toString(),
      targetCount: json['target_count'] ?? 0,
      totalLeadsCount: json['total_leads_count'] ?? 0,
      completedLeadsCount: json['completed_leads_count'] ?? 0,
      inProgressLeadsCount: json['in_progress_leads_count'] ?? 0,
      progressPercent: (json['progress_percent'] is num) ? (json['progress_percent'] as num).toDouble() : 0.0,
      createdAt: json['created_at'] ?? '',
    );
  }
}

class LeadModel {
  final String id;
  final String firstName;
  final String lastName;
  final String fullName;
  final String rawPhone;
  final String normalizedPhone;
  final String secondaryPhone;
  final String businessName;
  final String email;
  final String city;
  final String state;
  final String source;
  final String status;
  final String? branchId;
  final String? branchName;
  final String? categoryId;
  final String? categoryName;
  final String? categoryColor;
  final String? taskId;
  final String? taskTitle;
  final String? assignedTo;
  final String? assignedToName;
  final String? assignedAt;
  final String notes;
  final bool isAssignedEver;
  final int callAttemptsCount;
  final int callbacksCount;
  final String createdAt;

  String get phoneNumber => normalizedPhone.isNotEmpty ? normalizedPhone : rawPhone;
  String get phone => phoneNumber;

  LeadModel({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.fullName,
    required this.rawPhone,
    required this.normalizedPhone,
    this.secondaryPhone = '',
    this.businessName = '',
    required this.email,
    required this.city,
    required this.state,
    required this.source,
    required this.status,
    this.branchId,
    this.branchName,
    this.categoryId,
    this.categoryName,
    this.categoryColor,
    this.taskId,
    this.taskTitle,
    this.assignedTo,
    this.assignedToName,
    this.assignedAt,
    this.notes = '',
    this.isAssignedEver = false,
    this.callAttemptsCount = 0,
    this.callbacksCount = 0,
    required this.createdAt,
  });

  factory LeadModel.fromJson(Map<String, dynamic> json) {
    return LeadModel(
      id: json['id']?.toString() ?? '',
      firstName: json['first_name'] ?? '',
      lastName: json['last_name'] ?? '',
      fullName: json['full_name'] ?? '${json['first_name'] ?? ''} ${json['last_name'] ?? ''}'.trim(),
      rawPhone: json['raw_phone'] ?? '',
      normalizedPhone: json['normalized_phone'] ?? '',
      secondaryPhone: json['secondary_phone'] ?? '',
      businessName: json['business_name'] ?? '',
      email: json['email'] ?? '',
      city: json['city'] ?? '',
      state: json['state'] ?? '',
      source: json['source'] ?? 'MANUAL',
      status: json['status'] ?? 'UNASSIGNED',
      branchId: json['branch']?.toString(),
      branchName: json['branch_name'],
      categoryId: json['category']?.toString(),
      categoryName: json['category_name'],
      categoryColor: json['category_color'] ?? '#6366F1',
      taskId: json['task']?.toString(),
      taskTitle: json['task_title'],
      assignedTo: json['assigned_to']?.toString(),
      assignedToName: json['assigned_to_name'],
      assignedAt: json['assigned_at'],
      notes: json['notes'] ?? (json['custom_fields'] is Map ? json['custom_fields']['notes'] ?? '' : ''),
      isAssignedEver: json['is_assigned_ever'] ?? false,
      callAttemptsCount: json['call_attempts_count'] ?? 0,
      callbacksCount: json['callbacks_count'] ?? 0,
      createdAt: json['created_at'] ?? '',
    );
  }
}

class ImportBatchModel {
  final String id;
  final String fileName;
  final int totalRows;
  final int validNewCount;
  final int duplicateInFileCount;
  final int previouslyRegisteredCount;
  final int permanentlyBlockedCount;
  final int invalidRowsCount;
  final String status;
  final List<dynamic> stagingData;
  final List<dynamic> rowErrors;

  ImportBatchModel({
    required this.id,
    required this.fileName,
    required this.totalRows,
    required this.validNewCount,
    required this.duplicateInFileCount,
    required this.previouslyRegisteredCount,
    required this.permanentlyBlockedCount,
    required this.invalidRowsCount,
    required this.status,
    this.stagingData = const [],
    this.rowErrors = const [],
  });

  factory ImportBatchModel.fromJson(Map<String, dynamic> json) {
    return ImportBatchModel(
      id: json['id']?.toString() ?? '',
      fileName: json['file_name'] ?? '',
      totalRows: json['total_rows'] ?? 0,
      validNewCount: json['valid_new_count'] ?? 0,
      duplicateInFileCount: json['duplicate_in_file_count'] ?? 0,
      previouslyRegisteredCount: json['previously_registered_count'] ?? 0,
      permanentlyBlockedCount: json['permanently_blocked_count'] ?? 0,
      invalidRowsCount: json['invalid_rows_count'] ?? 0,
      status: json['status'] ?? 'PENDING',
      stagingData: json['staging_data'] ?? [],
      rowErrors: json['row_errors'] ?? [],
    );
  }
}
