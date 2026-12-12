import 'quotation_model.dart';
import 'invoice_model.dart';
import 'receipt_voucher_model.dart';

class CustomerCallEntry {
  final String id;
  final String outcome;
  final int durationSeconds;
  final String notes;
  final String employeeName;
  final String createdAt;

  CustomerCallEntry({
    required this.id,
    required this.outcome,
    required this.durationSeconds,
    required this.notes,
    required this.employeeName,
    required this.createdAt,
  });

  factory CustomerCallEntry.fromJson(Map<String, dynamic> json) {
    return CustomerCallEntry(
      id: json['id']?.toString() ?? '',
      outcome: json['outcome']?.toString() ?? '',
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      notes: json['notes']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

class CustomerCallbackEntry {
  final String id;
  final String status;
  final String notes;
  final String scheduledAt;
  final String employeeName;

  CustomerCallbackEntry({
    required this.id,
    required this.status,
    required this.notes,
    required this.scheduledAt,
    required this.employeeName,
  });

  factory CustomerCallbackEntry.fromJson(Map<String, dynamic> json) {
    return CustomerCallbackEntry(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      scheduledAt: json['scheduled_at']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
    );
  }
}

class CustomerDealingsSummary {
  final int quotationsCount;
  final int invoicesCount;
  final int receiptsCount;
  final int callsCount;
  final int callbacksCount;
  final double totalQuoted;
  final double totalInvoiced;
  final double totalPaid;
  final double balanceDue;

  CustomerDealingsSummary({
    required this.quotationsCount,
    required this.invoicesCount,
    required this.receiptsCount,
    required this.callsCount,
    required this.callbacksCount,
    required this.totalQuoted,
    required this.totalInvoiced,
    required this.totalPaid,
    required this.balanceDue,
  });

  factory CustomerDealingsSummary.fromJson(Map<String, dynamic> json) {
    return CustomerDealingsSummary(
      quotationsCount: (json['quotations_count'] as num?)?.toInt() ?? 0,
      invoicesCount: (json['invoices_count'] as num?)?.toInt() ?? 0,
      receiptsCount: (json['receipts_count'] as num?)?.toInt() ?? 0,
      callsCount: (json['calls_count'] as num?)?.toInt() ?? 0,
      callbacksCount: (json['callbacks_count'] as num?)?.toInt() ?? 0,
      totalQuoted: (json['total_quoted'] as num?)?.toDouble() ?? 0.0,
      totalInvoiced: (json['total_invoiced'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (json['total_paid'] as num?)?.toDouble() ?? 0.0,
      balanceDue: (json['balance_due'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class CustomerDealingsModel {
  final CustomerDealingsSummary summary;
  final List<QuotationModel> quotations;
  final List<InvoiceModel> invoices;
  final List<ReceiptVoucherModel> receipts;
  final List<CustomerCallEntry> calls;
  final List<CustomerCallbackEntry> callbacks;

  CustomerDealingsModel({
    required this.summary,
    required this.quotations,
    required this.invoices,
    required this.receipts,
    required this.calls,
    required this.callbacks,
  });

  factory CustomerDealingsModel.fromJson(Map<String, dynamic> json) {
    return CustomerDealingsModel(
      summary: CustomerDealingsSummary.fromJson(
        (json['summary'] as Map<String, dynamic>?) ?? {},
      ),
      quotations: (json['quotations'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(QuotationModel.fromJson)
          .toList(),
      invoices: (json['invoices'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(InvoiceModel.fromJson)
          .toList(),
      receipts: (json['receipts'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ReceiptVoucherModel.fromJson)
          .toList(),
      calls: (json['calls'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CustomerCallEntry.fromJson)
          .toList(),
      callbacks: (json['callbacks'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CustomerCallbackEntry.fromJson)
          .toList(),
    );
  }
}

class CustomerModel {
  final String id;
  final String? sourceLeadId;
  final String? branchId;
  final String branchName;
  final String? accountManagerId;
  final String accountManagerName;
  final String name;
  final String businessName;
  final String phone;
  final String normalizedPhone;
  final String secondaryPhone;
  final String email;
  final String address;
  final String city;
  final String state;
  final String gstinTrn;
  final String clientCode;
  final String notes;
  final bool isActive;
  final String convertedAt;
  final int quotationsCount;
  final int invoicesCount;
  final double totalInvoiced;
  final double totalPaid;
  final double balanceDue;
  final CustomerDealingsModel? dealings;

  CustomerModel({
    required this.id,
    this.sourceLeadId,
    this.branchId,
    required this.branchName,
    this.accountManagerId,
    required this.accountManagerName,
    required this.name,
    required this.businessName,
    required this.phone,
    required this.normalizedPhone,
    required this.secondaryPhone,
    required this.email,
    required this.address,
    required this.city,
    required this.state,
    required this.gstinTrn,
    required this.clientCode,
    required this.notes,
    required this.isActive,
    required this.convertedAt,
    required this.quotationsCount,
    required this.invoicesCount,
    required this.totalInvoiced,
    required this.totalPaid,
    required this.balanceDue,
    this.dealings,
  });

  String get displayName =>
      businessName.isNotEmpty ? '$businessName ($name)' : name;

  factory CustomerModel.fromJson(Map<String, dynamic> json) {
    return CustomerModel(
      id: json['id']?.toString() ?? '',
      sourceLeadId: json['source_lead']?.toString(),
      branchId: json['branch']?.toString(),
      branchName: json['branch_name']?.toString() ?? '',
      accountManagerId: json['account_manager']?.toString(),
      accountManagerName: json['account_manager_name']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      businessName: json['business_name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      normalizedPhone: json['normalized_phone']?.toString() ?? '',
      secondaryPhone: json['secondary_phone']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      gstinTrn: json['gstin_trn']?.toString() ?? '',
      clientCode: json['client_code']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      isActive: json['is_active'] != false,
      convertedAt: json['converted_at']?.toString() ?? '',
      quotationsCount: (json['quotations_count'] as num?)?.toInt() ?? 0,
      invoicesCount: (json['invoices_count'] as num?)?.toInt() ?? 0,
      totalInvoiced: (json['total_invoiced'] as num?)?.toDouble() ?? 0.0,
      totalPaid: (json['total_paid'] as num?)?.toDouble() ?? 0.0,
      balanceDue: (json['balance_due'] as num?)?.toDouble() ?? 0.0,
      dealings: json['dealings'] is Map<String, dynamic>
          ? CustomerDealingsModel.fromJson(json['dealings'] as Map<String, dynamic>)
          : null,
    );
  }
}
