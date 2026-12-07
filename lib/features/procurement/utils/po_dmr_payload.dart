import '../../../core/network/api_helpers.dart';

/// Builds `POST /dmr-requisition-orders` body from an approved purchase order (web parity).
Map<String, dynamic> buildDmrPurchaseOrderPayloadFromPo(Map<String, dynamic> po) {
  final poId = idOf(po);
  final vendorsTotal = asMapList(
    po['vendors_total'] is List ? po['vendors_total'] as List : const [],
  );
  final preferred = vendorsTotal.cast<Map<String, dynamic>?>().firstWhere(
        (v) => v?['preferred'] == true,
        orElse: () => vendorsTotal.isNotEmpty ? vendorsTotal.first : null,
      );

  final rr = po['requisition_request_id'];
  final rrMap = rr is Map ? Map<String, dynamic>.from(rr) : null;
  final rrNumber = asNum(
        firstNonNull(po, ['requisition_request_number']) ??
            rrMap?['requisition_request_number'],
      )?.toInt() ??
      0;

  final siteId = mongoId(po['site']) ?? mongoId(firstNonNull(po, ['site_id']));

  final payload = <String, dynamic>{
    'ro_number': _poNumber(po),
    'prType': po['prType']?.toString() ?? 'Project BOQ',
    'open_order': po['open_order']?.toString() ?? 'no',
    'order_type': po['order_type']?.toString() ?? 'Purchase Order',
    if (mongoId(rr) != null) 'requisition_request_id': mongoId(rr),
    'requisition_request_number': rrNumber < 1 ? 1 : rrNumber,
    if (po['poStartDate'] != null) 'poStartDate': po['poStartDate'],
    if (po['due_date'] != null) 'due_date': po['due_date'],
    if (siteId != null) 'site': siteId,
    'local_purchase': po['local_purchase']?.toString() ?? 'no',
    if (poId != null) 'requisition_order_id': poId,
    'items': [for (final line in lineItemsOf(po)) _mapDmrItem(line)],
    'status': 'pending',
    'remarks': po['remarks']?.toString() ?? '',
    'closing_category': '',
    'closing_remark': '',
    'dmr_entries': <dynamic>[],
    'vendors_total': [for (final v in vendorsTotal) _mapVendorTotal(v)],
    'debit_notes': <dynamic>[],
    'variance_approval': '',
  };

  final vendorDetail = _vendorDetailFromPo(po, preferred);
  if (vendorDetail != null) {
    payload['vendor_detail'] = vendorDetail;
  }

  return payload;
}

String _poNumber(Map<String, dynamic> po) {
  for (final key in ['po_number', 'ro_number', 'purchase_order_number']) {
    final text = po[key]?.toString().trim() ?? '';
    if (text.isNotEmpty) return text;
  }
  return '';
}

Map<String, dynamic> _mapDmrItem(Map<String, dynamic> item) {
  final itemRef = item['item_id'];
  final itemMap = itemRef is Map ? Map<String, dynamic>.from(itemRef) : null;
  final itemId = mongoId(itemRef ?? item['item']);
  final uomRaw = item['uom'];
  var uomLabel = labelOf(uomRaw, fallback: '');
  if (uomLabel == '—') {
    uomLabel = uomRaw is String ? uomRaw : '';
  }
  final uomId = mongoId(uomRaw);

  return {
    if (itemId != null) 'item_id': itemId,
    'item_name': itemMap?['item_name']?.toString() ?? item['item_name']?.toString() ?? '',
    'hsn_code': itemMap?['HSNcode']?.toString() ?? item['hsn_code']?.toString() ?? '',
    'uom': uomLabel,
    if (uomId != null) 'uom_id': uomId,
    'po_qty': asNum(item['qty']) ?? 0,
    'remark': item['remark']?.toString() ?? '',
    'gst': asNum(item['gst']) ?? 0,
    'rate': asNum(item['rate']) ?? 0,
    'amount': asNum(item['amount']) ?? 0,
  };
}

Map<String, dynamic> _mapVendorTotal(Map<String, dynamic> v) {
  return {
    'vendor_id': mongoId(v['vendor_id']),
    'subtotal': asNum(v['subtotal']) ?? 0,
    'total_tax': asNum(v['total_tax']) ?? 0,
    'freight_charges': asNum(v['freight_charges']) ?? 0,
    'other_charges': asNum(v['other_charges']) ?? 0,
    'other_tax': asNum(v['other_tax']) ?? 0,
    'freight_tax': asNum(v['freight_tax']) ?? 0,
    'total_amount': asNum(v['total_amount']) ?? 0,
    'preferred': v['preferred'] == true,
    'vendor_quotation': v['vendor_quotation']?.toString() ?? '',
  };
}

Map<String, dynamic>? _vendorDetailFromPo(
  Map<String, dynamic> po,
  Map<String, dynamic>? preferred,
) {
  final vd = po['vendor_detail'];
  if (vd is Map && (vd['vendor_name']?.toString().trim().isNotEmpty == true)) {
    return Map<String, dynamic>.from(vd);
  }
  final vendorRef = preferred?['vendor_id'];
  if (vendorRef is! Map) return null;
  final v = Map<String, dynamic>.from(vendorRef);
  if ((v['vendor_name']?.toString().trim() ?? '').isEmpty) return null;
  return {
    'vendor_name': v['vendor_name']?.toString() ?? '',
    'code': asNum(v['code']) ?? 0,
    'Uniquecode': v['Uniquecode']?.toString() ?? '',
    'dialcode': asNum(v['dialcode']) ?? 0,
    'category': v['category'] ?? [],
    'SubCategory': v['SubCategory'] ?? [],
    'address': v['address'] is Map ? v['address'] : {},
    'contact_person': v['contact_person']?.toString() ?? '',
    'phone_number': v['phone_number'] ?? [],
    'en': v['en']?.toString() ?? '',
    'pan_number': v['pan_number']?.toString() ?? '',
    'MSME_number': v['MSME_number']?.toString() ?? '',
    'scope': v['scope']?.toString() ?? '',
    'vendor_type': v['vendor_type']?.toString() ?? '',
    'gst_number': v['gst_number']?.toString() ?? '',
    'email': v['email'] ?? [],
    'payment_terms': v['payment_terms']?.toString() ?? '',
    'terms_condition': v['terms_condition']?.toString() ?? '',
  };
}