import '../../../core/network/api_helpers.dart';

int? poBillingPhone(dynamic raw) {
  if (raw is num) return raw.toInt();
  if (raw is List && raw.isNotEmpty) return poBillingPhone(raw.first);
  final digits = raw?.toString().replaceAll(RegExp(r'\D'), '') ?? '';
  if (digits.isEmpty) return null;
  return int.tryParse(digits);
}

Map<String, dynamic> poBillingSnapshotFromMap(Map<String, dynamic> source) {
  final addrRaw = source['address'];
  final addressMap =
      addrRaw is Map ? Map<String, dynamic>.from(addrRaw) : <String, dynamic>{};
  final phone = poBillingPhone(source['phone_number']);
  final dialRaw = source['dialcode'];
  final dialcode = dialRaw is num ? dialRaw.toInt() : 91;
  return {
    'companyName': source['companyName']?.toString() ?? '',
    'code': source['code']?.toString() ?? '',
    'address': {
      'street_address': addressMap['street_address']?.toString() ?? '',
      'street_address2': addressMap['street_address2']?.toString() ?? '',
      'city': addressMap['city']?.toString() ?? '',
      'state': addressMap['state']?.toString() ?? '',
      'zip_code': addressMap['zip_code']?.toString() ?? '',
      'country': addressMap['country']?.toString() ?? '',
    },
    'gst_number': source['gst_number']?.toString() ?? '',
    'pan_number': source['pan_number']?.toString() ?? '',
    'contact_person': source['contact_person']?.toString() ?? '',
    'dialcode': dialcode,
    if (phone != null) 'phone_number': phone,
  };
}

Map<String, dynamic>? poBillingAddressPayload({
  required String? billingId,
  required Map<String, dynamic> doc,
  required List<Map<String, dynamic>> companies,
}) {
  if (billingId == null) return null;
  for (final row in companies) {
    if (mongoId(row) == billingId) {
      return poBillingSnapshotFromMap(row);
    }
  }
  final embedded = doc['billing_address'];
  if (embedded is Map) {
    return poBillingSnapshotFromMap(Map<String, dynamic>.from(embedded));
  }
  final billingRef = doc['billing_address_id'];
  if (billingRef is Map) {
    return poBillingSnapshotFromMap(Map<String, dynamic>.from(billingRef));
  }
  return null;
}

/// Returns null when required header fields are missing (user must edit first).
Map<String, dynamic>? poSendForApprovalUpdateBody({
  required Map<String, dynamic> doc,
  required List<Map<String, dynamic>> companies,
  String? poNumberOverride,
  String? billingIdOverride,
  DateTime? startOverride,
  DateTime? dueOverride,
  String? termsOverride,
  String? revisionRemarksOverride,
}) {
  final poNumber = (poNumberOverride ?? doc['po_number']?.toString() ?? '').trim();
  final billingId = billingIdOverride ?? mongoId(doc['billing_address_id']);
  final start = startOverride ??
      DateTime.tryParse(doc['poStartDate']?.toString() ?? '');
  final due = dueOverride ?? DateTime.tryParse(doc['due_date']?.toString() ?? '');
  if (poNumber.isEmpty || billingId == null || start == null || due == null) {
    return null;
  }
  final billing = poBillingAddressPayload(
    billingId: billingId,
    doc: doc,
    companies: companies,
  );
  if (billing == null) return null;
  return {
    'po_number': poNumber,
    'billing_address_id': billingId,
    'billing_address': billing,
    'poStartDate': start.toIso8601String(),
    'due_date': due.toIso8601String(),
    'terms_condition': termsOverride ?? doc['terms_condition']?.toString() ?? '',
    'revision_remarks':
        revisionRemarksOverride ?? doc['revision_remarks']?.toString() ?? '',
    'status': 'approval_pending',
  };
}

String poNumberFromDoc(Map<String, dynamic>? doc) {
  if (doc == null) return '';
  for (final key in ['po_number', 'ro_number', 'purchase_order_number']) {
    final text = doc[key]?.toString().trim() ?? '';
    if (text.isNotEmpty) return text;
  }
  return '';
}

bool poHasHeaderFieldsForSend(Map<String, dynamic> doc) {
  final poNumber = poNumberFromDoc(doc);
  final billingId = mongoId(doc['billing_address_id']);
  final start = DateTime.tryParse(doc['poStartDate']?.toString() ?? '');
  final due = DateTime.tryParse(doc['due_date']?.toString() ?? '');
  return poNumber.isNotEmpty && billingId != null && start != null && due != null;
}