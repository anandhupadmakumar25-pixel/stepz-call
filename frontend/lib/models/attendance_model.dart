class FieldShopVisitLog {
  final String id;
  final String employeeName;
  final String date;
  final DateTime? checkInTime;
  final DateTime? checkOutTime;
  final double workingHours;
  final String status;
  final String notes;
  final String address;

  FieldShopVisitLog({
    required this.id,
    required this.employeeName,
    required this.date,
    this.checkInTime,
    this.checkOutTime,
    this.workingHours = 0.0,
    this.status = 'PRESENT',
    this.notes = '',
    this.address = '',
  });

  factory FieldShopVisitLog.fromJson(Map<String, dynamic> json) {
    return FieldShopVisitLog(
      id: json['id']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      checkInTime: json['check_in_time'] != null
          ? DateTime.tryParse(json['check_in_time'].toString())
          : null,
      checkOutTime: json['check_out_time'] != null
          ? DateTime.tryParse(json['check_out_time'].toString())
          : null,
      workingHours: (json['working_hours'] as num?)?.toDouble() ?? 0.0,
      status: json['status']?.toString() ?? 'PRESENT',
      notes: json['notes']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
    );
  }
}

class FieldShopModel {
  final String id;
  final String shopName;
  final String contactPerson;
  final String clientPhone;
  final String address;
  final String notes;
  final double? latitude;
  final double? longitude;
  final int visitCount;
  final DateTime? lastVisitedAt;
  final String createdByName;
  final String? convertedLeadId;
  final String? convertedCustomerId;
  final String crmStatus; // VISITED, LEAD, CUSTOMER
  final List<FieldShopVisitLog> visitHistory;

  FieldShopModel({
    required this.id,
    required this.shopName,
    this.contactPerson = '',
    this.clientPhone = '',
    this.address = '',
    this.notes = '',
    this.latitude,
    this.longitude,
    this.visitCount = 1,
    this.lastVisitedAt,
    this.createdByName = '',
    this.convertedLeadId,
    this.convertedCustomerId,
    this.crmStatus = 'VISITED',
    this.visitHistory = const [],
  });

  bool get isConvertedToLead => convertedLeadId != null && convertedLeadId!.isNotEmpty;
  bool get isConvertedToCustomer => convertedCustomerId != null && convertedCustomerId!.isNotEmpty;

  factory FieldShopModel.fromJson(Map<String, dynamic> json) {
    double? parseCoord(dynamic val) {
      if (val == null) return null;
      if (val is num) return val.toDouble();
      return double.tryParse(val.toString());
    }

    final rawHistory = json['visit_history'];
    final historyList = rawHistory is List
        ? rawHistory
            .whereType<Map<String, dynamic>>()
            .map(FieldShopVisitLog.fromJson)
            .toList()
        : <FieldShopVisitLog>[];

    return FieldShopModel(
      id: json['id']?.toString() ?? '',
      shopName: json['shop_name']?.toString() ?? '',
      contactPerson: json['contact_person']?.toString() ?? '',
      clientPhone: json['client_phone']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      latitude: parseCoord(json['latitude']),
      longitude: parseCoord(json['longitude']),
      visitCount: (json['visit_count'] as num?)?.toInt() ?? 1,
      lastVisitedAt: json['last_visited_at'] != null
          ? DateTime.tryParse(json['last_visited_at'].toString())
          : null,
      createdByName: json['created_by_name']?.toString() ?? '',
      convertedLeadId: json['converted_lead']?.toString(),
      convertedCustomerId: json['converted_customer']?.toString(),
      crmStatus: json['crm_status']?.toString() ?? 'VISITED',
      visitHistory: historyList,
    );
  }
}

class FieldVisitModel {
  final String id;
  final String userName;
  final String placeName;
  final String contactPerson;
  final String clientPhone;
  final double? latitude;
  final double? longitude;
  final String address;
  final DateTime? visitedAt;
  final String remarks;
  final DateTime? checkedOutAt;
  final double? checkOutLatitude;
  final double? checkOutLongitude;
  final String checkOutAddress;
  final String checkOutRemarks;

  bool get isOpen => checkedOutAt == null;

  FieldVisitModel({
    required this.id,
    this.userName = '',
    required this.placeName,
    this.contactPerson = '',
    this.clientPhone = '',
    this.latitude,
    this.longitude,
    this.address = '',
    this.visitedAt,
    this.remarks = '',
    this.checkedOutAt,
    this.checkOutLatitude,
    this.checkOutLongitude,
    this.checkOutAddress = '',
    this.checkOutRemarks = '',
  });

  factory FieldVisitModel.fromJson(Map<String, dynamic> json) {
    double? parseCoord(dynamic val) {
      if (val == null) return null;
      if (val is num) return val.toDouble();
      return double.tryParse(val.toString());
    }

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      return DateTime.tryParse(val.toString());
    }

    return FieldVisitModel(
      id: json['id']?.toString() ?? '',
      userName: json['user_name'] ?? '',
      placeName: json['place_name'] ?? '',
      contactPerson: json['contact_person'] ?? '',
      clientPhone: json['client_phone'] ?? '',
      latitude: parseCoord(json['latitude']),
      longitude: parseCoord(json['longitude']),
      address: json['address'] ?? '',
      visitedAt: parseDate(json['visited_at']),
      remarks: json['remarks'] ?? '',
      checkedOutAt: parseDate(json['checked_out_at']),
      checkOutLatitude: parseCoord(json['check_out_latitude']),
      checkOutLongitude: parseCoord(json['check_out_longitude']),
      checkOutAddress: json['check_out_address'] ?? '',
      checkOutRemarks: json['check_out_remarks'] ?? '',
    );
  }
}

class AttendanceModel {
  final String id;
  final String userId;
  final String userName;
  final String userEmail;
  final String userPhone;
  final String departmentName;
  final String matchedBranchName;
  final String date;
  final String trackingMode;
  final DateTime? checkInTime;
  final double? checkInLat;
  final double? checkInLng;
  final String checkInAddress;
  final String checkInShopName;
  final String checkInClientPhone;
  final double? checkInDistanceMeters;
  final bool checkInInGeofence;
  final DateTime? checkOutTime;
  final double? checkOutLat;
  final double? checkOutLng;
  final String checkOutAddress;
  final String checkOutShopName;
  final String checkOutClientPhone;
  final double? checkOutDistanceMeters;
  final double workingHours;
  final String status;
  final String notes;
  final List<FieldVisitModel> fieldVisits;

  AttendanceModel({
    required this.id,
    this.userId = '',
    this.userName = '',
    this.userEmail = '',
    this.userPhone = '',
    this.departmentName = '',
    this.matchedBranchName = '',
    required this.date,
    this.trackingMode = 'GEOFENCE',
    this.checkInTime,
    this.checkInLat,
    this.checkInLng,
    this.checkInAddress = '',
    this.checkInShopName = '',
    this.checkInClientPhone = '',
    this.checkInDistanceMeters,
    this.checkInInGeofence = false,
    this.checkOutTime,
    this.checkOutLat,
    this.checkOutLng,
    this.checkOutAddress = '',
    this.checkOutShopName = '',
    this.checkOutClientPhone = '',
    this.checkOutDistanceMeters,
    this.workingHours = 0.0,
    this.status = 'PRESENT',
    this.notes = '',
    this.fieldVisits = const [],
  });

  bool get isPresent => status == 'PRESENT';
  bool get isLate => status == 'LATE';
  bool get isOutOfFence => status == 'OUT_OF_FENCE';
  bool get isFieldStaff => trackingMode == 'FIELD_STAFF';
  bool get isFieldStaffMode => trackingMode == 'FIELD_STAFF';
  bool get isGeofenceMode => trackingMode == 'GEOFENCE';
  String get earlyCheckoutReason => notes.trim();

  factory AttendanceModel.fromJson(Map<String, dynamic> json) {
    double? parseCoord(dynamic val) {
      if (val == null) return null;
      if (val is num) return val.toDouble();
      return double.tryParse(val.toString());
    }

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      return DateTime.tryParse(val.toString());
    }

    final rawVisits = json['field_visits'] as List<dynamic>?;
    final List<FieldVisitModel> visits = rawVisits != null
        ? rawVisits.map((e) => FieldVisitModel.fromJson(e as Map<String, dynamic>)).toList()
        : [];

    return AttendanceModel(
      id: json['id']?.toString() ?? '',
      userId: json['user']?.toString() ?? '',
      userName: json['user_name'] ?? '',
      userEmail: json['user_email'] ?? '',
      userPhone: json['user_phone'] ?? '',
      departmentName: json['department_name'] ?? '',
      matchedBranchName: json['matched_branch_name'] ?? '',
      date: json['date'] ?? '',
      trackingMode: json['tracking_mode'] ?? 'GEOFENCE',
      checkInTime: parseDate(json['check_in_time']),
      checkInLat: parseCoord(json['check_in_lat']),
      checkInLng: parseCoord(json['check_in_lng']),
      checkInAddress: json['check_in_address'] ?? '',
      checkInShopName: json['check_in_shop_name']?.toString() ?? '',
      checkInClientPhone: json['check_in_client_phone']?.toString() ?? '',
      checkInDistanceMeters: parseCoord(json['check_in_distance_meters']),
      checkInInGeofence: json['check_in_in_geofence'] ?? false,
      checkOutTime: parseDate(json['check_out_time']),
      checkOutLat: parseCoord(json['check_out_lat']),
      checkOutLng: parseCoord(json['check_out_lng']),
      checkOutAddress: json['check_out_address'] ?? '',
      checkOutShopName: json['check_out_shop_name']?.toString() ?? '',
      checkOutClientPhone: json['check_out_client_phone']?.toString() ?? '',
      checkOutDistanceMeters: parseCoord(json['check_out_distance_meters']),
      workingHours: (json['working_hours'] is num)
          ? (json['working_hours'] as num).toDouble()
          : double.tryParse(json['working_hours']?.toString() ?? '0.0') ?? 0.0,
      status: json['status'] ?? 'PRESENT',
      notes: json['notes'] ?? '',
      fieldVisits: visits,
    );
  }
}
