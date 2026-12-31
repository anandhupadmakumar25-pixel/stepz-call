import 'package:flutter/material.dart';
import '../core/network/api_client.dart';
import '../models/attendance_model.dart';
import '../models/duty_schedule_model.dart';

class AttendanceProvider extends ChangeNotifier {
  AttendanceModel? _todayAttendance;
  bool _isCheckedIn = false;
  bool _isCheckedOut = false;
  String _trackingMode = 'GEOFENCE';
  String _departmentName = '';
  String? _shiftEndTime;
  int _sessionsTodayCount = 0;
  double _totalHoursToday = 0.0;
  List<FieldVisitModel> _todayVisits = [];
  List<FieldShopModel> _fieldShops = [];
  List<DutyScheduleModel> _dutySchedules = [];
  DutyScheduleModel? _myActiveDutySchedule;
  List<DutyScheduleModel> _myUpcomingDutySchedules = [];

  List<AttendanceModel> _adminRecords = [];
  Map<String, dynamic> _adminSummary = {
    'total_employees': 0,
    'present_count': 0,
    'late_count': 0,
    'out_of_fence_count': 0,
    'absent_count': 0,
    'checked_in_count': 0,
  };

  bool _isLoading = false;
  String? _errorMessage;

  AttendanceModel? get todayAttendance => _todayAttendance;
  bool get isCheckedIn => _isCheckedIn;
  bool get isCheckedOut => _isCheckedOut;
  String get trackingMode => _trackingMode;
  bool get isFieldStaff => _trackingMode == 'FIELD_STAFF' || (_todayAttendance?.isFieldStaffMode ?? false);
  String get departmentName => _departmentName.isNotEmpty ? _departmentName : (_todayAttendance?.departmentName ?? '');
  String? get shiftEndTime => _shiftEndTime;
  int get sessionsTodayCount => _sessionsTodayCount;
  double get totalHoursToday => _totalHoursToday;
  List<FieldVisitModel> get todayVisits => _todayVisits;
  FieldVisitModel? get activeFieldVisit {
    for (int i = _todayVisits.length - 1; i >= 0; i--) {
      if (_todayVisits[i].isOpen) return _todayVisits[i];
    }
    return null;
  }
  List<FieldShopModel> get fieldShops => _fieldShops;
  List<DutyScheduleModel> get dutySchedules => _dutySchedules;
  DutyScheduleModel? get myActiveDutySchedule => _myActiveDutySchedule;
  List<DutyScheduleModel> get myUpcomingDutySchedules => _myUpcomingDutySchedules;

  List<AttendanceModel> get adminRecords => _adminRecords;
  Map<String, dynamic> get adminSummary => _adminSummary;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> fetchTodayStatus() async {
    try {
      final res = await ApiClient.get('/accounts/attendance/today/');
      _isCheckedIn = res['checked_in'] == true;
      _isCheckedOut = res['checked_out'] == true;
      _trackingMode = (res['tracking_mode']?.toString() ?? 'GEOFENCE').toUpperCase();
      _departmentName = res['department_name']?.toString() ?? '';
      _shiftEndTime = res['shift_end_time']?.toString();
      _sessionsTodayCount = (res['sessions_today_count'] as num?)?.toInt() ?? 0;
      _totalHoursToday = (res['total_hours_today'] as num?)?.toDouble() ?? 0.0;
      if (res['attendance'] != null) {
        _todayAttendance = AttendanceModel.fromJson(res['attendance'] as Map<String, dynamic>);
        _todayVisits = _todayAttendance!.fieldVisits;
      } else {
        _todayAttendance = null;
        _todayVisits = [];
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<List<FieldShopModel>> fetchFieldShops({
    String search = '',
    String status = 'ALL',
    String employeeId = 'ALL',
    String? startDate,
    String? endDate,
    bool forAutocomplete = false,
  }) async {
    try {
      final params = <String>[];
      final q = search.trim();
      if (q.isNotEmpty) params.add('search=${Uri.encodeQueryComponent(q)}');
      if (status.isNotEmpty && status != 'ALL') {
        params.add('status=${Uri.encodeQueryComponent(status)}');
      }
      if (forAutocomplete) {
        params.add('scope=all');
      } else {
        if (employeeId.isNotEmpty && employeeId != 'ALL') {
          params.add('employee_id=${Uri.encodeQueryComponent(employeeId)}');
        }
        if (startDate != null && startDate.isNotEmpty) {
          params.add('start_date=${Uri.encodeQueryComponent(startDate)}');
        }
        if (endDate != null && endDate.isNotEmpty) {
          params.add('end_date=${Uri.encodeQueryComponent(endDate)}');
        }
      }
      final query = params.isNotEmpty ? '?${params.join('&')}' : '';
      final res = await ApiClient.get('/accounts/attendance/field-shops/$query');
      final list = res is List ? res : (res['results'] ?? []);
      final parsed = list
          .map<FieldShopModel>((e) => FieldShopModel.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!forAutocomplete) {
        _fieldShops = parsed;
        notifyListeners();
      }
      return parsed;
    } catch (_) {
      return _fieldShops;
    }
  }

  Future<bool> createFieldShop({
    required String shopName,
    String contactPerson = '',
    String clientPhone = '',
    String address = '',
    String notes = '',
  }) async {
    _errorMessage = null;
    try {
      final res = await ApiClient.post('/accounts/attendance/field-shops/', {
        'shop_name': shopName.trim(),
        'contact_person': contactPerson.trim(),
        'client_phone': clientPhone.trim(),
        'address': address.trim(),
        'notes': notes.trim(),
      });
      final created = FieldShopModel.fromJson(res as Map<String, dynamic>);
      _fieldShops = [created, ..._fieldShops];
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateFieldShop({
    required String shopId,
    required String shopName,
    String contactPerson = '',
    String clientPhone = '',
    String address = '',
    String notes = '',
  }) async {
    _errorMessage = null;
    try {
      final res = await ApiClient.patch('/accounts/attendance/field-shops/$shopId/', {
        'shop_name': shopName.trim(),
        'contact_person': contactPerson.trim(),
        'client_phone': clientPhone.trim(),
        'address': address.trim(),
        'notes': notes.trim(),
      });
      final updated = FieldShopModel.fromJson(res as Map<String, dynamic>);
      final idx = _fieldShops.indexWhere((s) => s.id == shopId);
      if (idx != -1) {
        final prevHistory = _fieldShops[idx].visitHistory;
        _fieldShops[idx] = FieldShopModel(
          id: updated.id,
          shopName: updated.shopName,
          contactPerson: updated.contactPerson,
          clientPhone: updated.clientPhone,
          address: updated.address,
          notes: updated.notes,
          latitude: updated.latitude,
          longitude: updated.longitude,
          visitCount: updated.visitCount,
          lastVisitedAt: updated.lastVisitedAt,
          createdByName: updated.createdByName,
          convertedLeadId: updated.convertedLeadId,
          convertedCustomerId: updated.convertedCustomerId,
          crmStatus: updated.crmStatus,
          visitHistory: updated.visitHistory.isNotEmpty ? updated.visitHistory : prevHistory,
        );
      }
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteFieldShop(String shopId) async {
    _errorMessage = null;
    try {
      await ApiClient.delete('/accounts/attendance/field-shops/$shopId/');
      _fieldShops.removeWhere((s) => s.id == shopId);
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> convertFieldShop({
    required String shopId,
    required String target, // 'lead' or 'customer'
    required String shopName,
    String contactPerson = '',
    required String clientPhone,
    String address = '',
    String email = '',
    String notes = '',
    String? branchId,
  }) async {
    _errorMessage = null;
    try {
      final res = await ApiClient.post('/accounts/attendance/field-shops/$shopId/convert/', {
        'target': target,
        'shop_name': shopName.trim(),
        'contact_person': contactPerson.trim(),
        'client_phone': clientPhone.trim(),
        'address': address.trim(),
        'email': email.trim(),
        'notes': notes.trim(),
        if (branchId != null && branchId.isNotEmpty) 'branch_id': branchId,
      });
      if (res is Map && res['shop'] is Map) {
        final updated = FieldShopModel.fromJson(res['shop'] as Map<String, dynamic>);
        final idx = _fieldShops.indexWhere((s) => s.id == shopId);
        if (idx != -1) {
          final prevHistory = _fieldShops[idx].visitHistory;
          _fieldShops[idx] = FieldShopModel(
            id: updated.id,
            shopName: updated.shopName,
            contactPerson: updated.contactPerson,
            clientPhone: updated.clientPhone,
            address: updated.address,
            notes: updated.notes,
            latitude: updated.latitude,
            longitude: updated.longitude,
            visitCount: updated.visitCount,
            lastVisitedAt: updated.lastVisitedAt,
            createdByName: updated.createdByName,
            convertedLeadId: updated.convertedLeadId,
            convertedCustomerId: updated.convertedCustomerId,
            crmStatus: updated.crmStatus,
            visitHistory: updated.visitHistory.isNotEmpty ? updated.visitHistory : prevHistory,
          );
        }
      }
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> checkIn({
    double? latitude,
    double? longitude,
    String address = '',
    String shopName = '',
    String fieldShopId = '',
    String contactPerson = '',
    String clientPhone = '',
    String notes = '',
    double? accuracy,
    bool isMocked = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await ApiClient.post('/accounts/attendance/check-in/', {
        'latitude': latitude,
        'longitude': longitude,
        'address': address,
        'shop_name': shopName,
        if (fieldShopId.isNotEmpty) 'field_shop_id': fieldShopId,
        'contact_person': contactPerson,
        'client_phone': clientPhone,
        'notes': notes,
        if (accuracy != null) 'accuracy': accuracy,
        'is_mocked': isMocked,
      });
      _todayAttendance = AttendanceModel.fromJson(res as Map<String, dynamic>);
      _isCheckedIn = true;
      _isCheckedOut = false;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> checkOut({
    double? latitude,
    double? longitude,
    String address = '',
    String shopName = '',
    String contactPerson = '',
    String clientPhone = '',
    String notes = '',
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await ApiClient.post('/accounts/attendance/check-out/', {
        'latitude': latitude,
        'longitude': longitude,
        'address': address,
        'shop_name': shopName,
        'contact_person': contactPerson,
        'client_phone': clientPhone,
        'notes': notes,
      });
      _todayAttendance = AttendanceModel.fromJson(res as Map<String, dynamic>);
      _isCheckedOut = true;
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<String> reverseGeocode(double lat, double lng) async {
    try {
      final res = await ApiClient.get('/accounts/attendance/reverse-geocode/?lat=$lat&lng=$lng');
      if (res is Map && res['address'] != null) {
        return res['address'].toString().trim();
      }
    } catch (_) {}
    return '';
  }

  Future<bool> recordFieldVisit({
    required String placeName,
    String fieldShopId = '',
    String contactPerson = '',
    String clientPhone = '',
    double? latitude,
    double? longitude,
    String address = '',
    String remarks = '',
    double? accuracy,
    bool isMocked = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await ApiClient.post('/accounts/attendance/field-visits/', {
        'place_name': placeName.trim(),
        if (fieldShopId.isNotEmpty) 'field_shop_id': fieldShopId,
        'contact_person': contactPerson.trim(),
        'client_phone': clientPhone.trim(),
        'latitude': latitude,
        'longitude': longitude,
        'address': address.trim(),
        'remarks': remarks.trim(),
        if (accuracy != null) 'accuracy': accuracy,
        'is_mocked': isMocked,
      });
      final visit = FieldVisitModel.fromJson(res as Map<String, dynamic>);
      _todayVisits.add(visit);
      _isLoading = false;
      notifyListeners();
      // Refresh client visits & today status so dashboard counts update immediately
      await Future.wait([fetchFieldShops(), fetchTodayStatus()]);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> checkOutFieldVisit({
    double? latitude,
    double? longitude,
    String address = '',
    String remarks = '',
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await ApiClient.post('/accounts/attendance/field-visits/out/', {
        'latitude': latitude,
        'longitude': longitude,
        'address': address.trim(),
        'remarks': remarks.trim(),
      });
      final updated = FieldVisitModel.fromJson(res as Map<String, dynamic>);
      final idx = _todayVisits.indexWhere((v) => v.id == updated.id);
      if (idx != -1) {
        _todayVisits[idx] = updated;
      }
      _isLoading = false;
      notifyListeners();
      await Future.wait([fetchFieldShops(), fetchTodayStatus()]);
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> fetchAdminRecords({
    String? date,
    String? branchId,
    String? departmentId,
    String? status,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final params = <String>[];
      if (date != null && date.isNotEmpty) params.add('date=$date');
      if (branchId != null && branchId.isNotEmpty && branchId != 'ALL') params.add('branch_id=$branchId');
      if (departmentId != null && departmentId.isNotEmpty && departmentId != 'ALL') params.add('department_id=$departmentId');
      if (status != null && status.isNotEmpty && status != 'ALL') params.add('status=$status');

      final query = params.isNotEmpty ? '?${params.join('&')}' : '';
      final res = await ApiClient.get('/accounts/attendance/records/$query');

      if (res['summary'] is Map) {
        _adminSummary = Map<String, dynamic>.from(res['summary'] as Map);
      }
      if (res['records'] is List) {
        _adminRecords = (res['records'] as List)
            .map((r) => AttendanceModel.fromJson(r as Map<String, dynamic>))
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

  Future<List<AttendanceModel>> fetchEmployeeRecords({
    required String userId,
    String? date,
    String? dateFrom,
    String? dateTo,
  }) async {
    try {
      final params = <String>['user_id=${Uri.encodeQueryComponent(userId)}'];
      if (dateFrom != null && dateFrom.isNotEmpty) {
        params.add('date_from=${Uri.encodeQueryComponent(dateFrom)}');
      }
      if (dateTo != null && dateTo.isNotEmpty) {
        params.add('date_to=${Uri.encodeQueryComponent(dateTo)}');
      }
      if ((dateFrom == null || dateFrom.isEmpty) &&
          (dateTo == null || dateTo.isEmpty) &&
          date != null &&
          date.isNotEmpty) {
        params.add('date=${Uri.encodeQueryComponent(date)}');
      }
      final res = await ApiClient.get('/accounts/attendance/records/?${params.join('&')}');
      if (res is Map && res['records'] is List) {
        final list = (res['records'] as List)
            .map((r) => AttendanceModel.fromJson(r as Map<String, dynamic>))
            .toList();
        list.sort((a, b) {
          final ta = a.checkInTime ?? DateTime.tryParse(a.date) ?? DateTime(2000);
          final tb = b.checkInTime ?? DateTime.tryParse(b.date) ?? DateTime(2000);
          return ta.compareTo(tb);
        });
        return list;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<void> fetchDutySchedules({
    String state = 'ALL',
    String employeeId = 'ALL',
    String branchId = 'ALL',
    String dutyMode = 'ALL',
  }) async {
    _errorMessage = null;
    try {
      final params = <String>[];
      if (state.isNotEmpty && state != 'ALL') params.add('state=$state');
      if (employeeId.isNotEmpty && employeeId != 'ALL') params.add('employee_id=$employeeId');
      if (branchId.isNotEmpty && branchId != 'ALL') params.add('branch_id=$branchId');
      if (dutyMode.isNotEmpty && dutyMode != 'ALL') params.add('duty_mode=$dutyMode');
      final query = params.isNotEmpty ? '?${params.join('&')}' : '';
      final res = await ApiClient.get('/accounts/duty-schedules/$query');
      if (res is List) {
        _dutySchedules = res
            .map((e) => DutyScheduleModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      notifyListeners();
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
    }
  }

  Future<void> fetchMyDutySchedules() async {
    try {
      final res = await ApiClient.get('/accounts/duty-schedules/my-active/');
      if (res is Map) {
        _myActiveDutySchedule = res['active'] is Map
            ? DutyScheduleModel.fromJson(Map<String, dynamic>.from(res['active'] as Map))
            : null;
        final rawUp = res['upcoming'] as List? ?? [];
        _myUpcomingDutySchedules = rawUp
            .map((e) => DutyScheduleModel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<bool> createDutySchedule({
    required List<String> employeeIds,
    required String dutyMode,
    required String startDate,
    required String endDate,
    List<String> extraPermissions = const [],
    String notes = '',
  }) async {
    _errorMessage = null;
    try {
      await ApiClient.post('/accounts/duty-schedules/', {
        'employee_ids': employeeIds,
        'duty_mode': dutyMode,
        'start_date': startDate,
        'end_date': endDate,
        'extra_permissions': extraPermissions,
        'notes': notes.trim(),
      });
      await fetchDutySchedules();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateDutySchedule({
    required String scheduleId,
    required String dutyMode,
    required String startDate,
    required String endDate,
    List<String> extraPermissions = const [],
    String notes = '',
  }) async {
    _errorMessage = null;
    try {
      await ApiClient.patch('/accounts/duty-schedules/$scheduleId/', {
        'duty_mode': dutyMode,
        'start_date': startDate,
        'end_date': endDate,
        'extra_permissions': extraPermissions,
        'notes': notes.trim(),
      });
      await fetchDutySchedules();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> cancelDutySchedule(String scheduleId) async {
    _errorMessage = null;
    try {
      await ApiClient.post('/accounts/duty-schedules/$scheduleId/cancel/', {});
      await fetchDutySchedules();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }
}
