import 'package:flutter/material.dart';
import '../core/network/api_client.dart';

class EmployeeProvider extends ChangeNotifier {
  List<dynamic> _employees = [];
  List<dynamic> _teams = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<dynamic> get employees => _employees;
  List<dynamic> get teams => _teams;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> fetchEmployees({String? teamId, String? branchId, String? search, String? status}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final params = <String>[];
      if (teamId != null && teamId.isNotEmpty && teamId != 'ALL') params.add('team=$teamId');
      if (branchId != null && branchId.isNotEmpty && branchId != 'ALL') params.add('branch=$branchId');
      if (status != null && status.isNotEmpty && status != 'ALL') params.add('status=${status.toLowerCase()}');
      if (search != null && search.isNotEmpty) params.add('search=${Uri.encodeComponent(search)}');
      final query = params.isNotEmpty ? '?${params.join('&')}' : '';

      final res = await ApiClient.get('/accounts/employees/$query');
      if (res is List) {
        _employees = res;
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

  Future<bool> updateEmployeeBranch(String employeeId, String? branchId) async {
    try {
      final res = await ApiClient.patch('/accounts/employees/$employeeId/', {
        'branch_id': branchId,
      });
      final idx = _employees.indexWhere((e) => e['id'] == employeeId);
      if (idx != -1) {
        _employees[idx] = res;
        notifyListeners();
      }
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> fetchTeams() async {
    try {
      final res = await ApiClient.get('/accounts/teams/');
      if (res is List) {
        _teams = res;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> createEmployeeWithResult(Map<String, dynamic> data) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await ApiClient.post('/accounts/employees/', data);
      if (res is Map<String, dynamic>) {
        _employees.insert(0, res);
        _isLoading = false;
        notifyListeners();
        return res;
      }
      _isLoading = false;
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return null;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  Future<bool> createEmployee(Map<String, dynamic> data) async {
    final res = await createEmployeeWithResult(data);
    return res != null;
  }

  Future<Map<String, dynamic>> resetEmployeePassword(
    String employeeId, {
    String? email,
    String? password,
  }) async {
    try {
      final res = await ApiClient.post(
        '/accounts/employees/$employeeId/reset-password/',
        {
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
          if (password != null && password.trim().isNotEmpty) 'password': password.trim(),
        },
      );
      if (res is Map<String, dynamic>) {
        final idx = _employees.indexWhere((e) => e['id'] == employeeId);
        if (idx != -1 && res['email'] != null) {
          _employees[idx] = {..._employees[idx], 'email': res['email']};
          notifyListeners();
        }
        return res;
      }
      return {'error': 'Unexpected server response'};
    } on ApiException catch (e) {
      return {'error': e.message};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  Future<bool> updateEmployee(String employeeId, Map<String, dynamic> data) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await ApiClient.patch('/accounts/employees/$employeeId/', data);
      final idx = _employees.indexWhere((e) => e['id'] == employeeId);
      if (idx != -1) {
        _employees[idx] = res;
      }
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

  Future<bool> toggleEmployeeStatus(String employeeId, bool isActive) async {
    try {
      final res = await ApiClient.patch('/accounts/employees/$employeeId/', {
        'is_active': isActive,
      });
      final idx = _employees.indexWhere((e) => e['id'] == employeeId);
      if (idx != -1) {
        _employees[idx] = res;
        notifyListeners();
      }
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }
}
