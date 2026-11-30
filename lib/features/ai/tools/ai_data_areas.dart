import '../../../core/network/api_helpers.dart';
import '../../app/app_services.dart';
import 'ai_compact.dart';

typedef AiFetch = Future<PaginatedResult> Function(Map<String, dynamic> params);
typedef AiCounts = Future<Map<String, dynamic>> Function(Map<String, dynamic> params);
typedef AiSummary = Map<String, dynamic> Function(Map<String, dynamic> row);

/// One kind of record the assistant can search, count and group.
class AiDataArea {
  const AiDataArea({
    required this.key,
    required this.about,
    required this.fetch,
    this.module,
    this.submodule,
    this.counts,
    this.summary,
    this.siteParam,
    this.projectParam,
  });

  final String key;
  final String about;
  final AiFetch fetch;
  final String? module;
  final String? submodule;
  final AiCounts? counts;
  final AiSummary? summary;

  /// Query key the backend accepts to filter this list by site.
  final String? siteParam;

  /// Query key the backend accepts to filter this list by project id.
  final String? projectParam;

  Map<String, dynamic> summarise(Map<String, dynamic> row) =>
      (summary ?? AiCompact.record)(row);
}

List<AiDataArea> aiDataAreas(AppServices api) {
  final s = api.settings;
  return [
    // People & organisation
    AiDataArea(
      key: 'users',
      about: 'people who can log in (name, email, role, sites)',
      fetch: s.users.list,
      summary: _user,
    ),
    AiDataArea(key: 'roles', about: 'user roles', fetch: s.roles.list),
    AiDataArea(
      key: 'site_staff',
      about: 'site staff/workers without login',
      fetch: s.siteStaff.list,
    ),
    AiDataArea(key: 'contractors', about: 'contractors and subcontractors', fetch: s.contractors.list),
    AiDataArea(key: 'sites', about: 'sites/locations where projects run', fetch: s.sites.list),
    AiDataArea(key: 'locations', about: 'locations master', fetch: s.locations.list),
    AiDataArea(key: 'companies', about: 'companies master', fetch: s.companies.list),
    // Project management
    AiDataArea(
      key: 'projects',
      about: 'projects with status, progress, manager, lead',
      fetch: api.pms.projects.list,
      counts: api.pms.projects.statusCounts,
      module: 'project_management',
      submodule: 'projects',
      siteParam: 'site',
    ),
    AiDataArea(
      key: 'tasks',
      about: 'project tasks with status, due date, coordinator, members',
      fetch: api.pms.tasks.list,
      counts: api.pms.tasks.statusCounts,
      module: 'project_management',
      submodule: 'tasks',
      projectParam: 'project',
    ),
    AiDataArea(
      key: 'daily_reports',
      about: 'daily progress reports (DPR)',
      fetch: api.pms.dpr.list,
      module: 'project_management',
      submodule: 'dpr',
    ),
    AiDataArea(
      key: 'labour_attendance',
      about: 'site labour attendance sheets',
      fetch: api.pms.labour.listAttendance,
      module: 'project_management',
      submodule: 'attendance',
      siteParam: 'site',
    ),
    AiDataArea(
      key: 'labour_trades',
      about: 'labour trade master list',
      fetch: api.pms.labour.listTrades,
      module: 'project_management',
      submodule: 'attendance',
    ),
    AiDataArea(
      key: 'documents',
      about: 'document repository records',
      fetch: api.pms.documents.list,
      module: 'project_management',
      submodule: 'documents',
    ),
    AiDataArea(
      key: 'quality_snags',
      about: 'quality snags (needs project filter in chat)',
      fetch: (params) async {
        final project = params['project']?.toString();
        if (project == null || project.isEmpty) {
          return const PaginatedResult(items: []);
        }
        return api.pms.quality.snags(project, params);
      },
      module: 'project_management',
      submodule: 'quality',
      projectParam: 'project',
    ),
    AiDataArea(
      key: 'project_templates',
      about: 'project templates',
      fetch: api.pms.templates.list,
      module: 'project_management',
      submodule: 'templates',
    ),
    AiDataArea(key: 'activities', about: 'activity master', fetch: s.activities.list),
    AiDataArea(key: 'sub_activities', about: 'sub-activity master', fetch: s.subActivities.list),
    // Procurement
    AiDataArea(
      key: 'requisitions',
      about: 'requisition requests (RR)',
      fetch: api.rr.list,
      counts: api.rr.statusCounts,
      module: 'procurement',
      submodule: 'requisition',
      siteParam: 'site',
    ),
    AiDataArea(
      key: 'rate_comparatives',
      about: 'rate comparatives (RC)',
      fetch: api.rc.list,
      counts: api.rc.inboxCounts,
      module: 'procurement',
      submodule: 'rate_comparison',
      siteParam: 'site',
    ),
    AiDataArea(
      key: 'purchase_orders',
      about: 'purchase orders (PO) with vendor, amount',
      fetch: api.po.list,
      counts: api.po.statusCounts,
      summary: _purchaseOrder,
      module: 'procurement',
      submodule: 'purchase_order',
      siteParam: 'site',
    ),
    AiDataArea(
      key: 'deliveries',
      about: 'material delivery orders (DMR)',
      fetch: api.dmr.listOrders,
      counts: (p) async {
        final raw = await api.dmr.orderStatusCounts(p);
        final nested = raw['statusCounts'];
        return nested is Map ? Map<String, dynamic>.from(nested) : raw;
      },
      module: 'procurement',
      submodule: 'dmr',
      siteParam: 'site',
    ),
    AiDataArea(
      key: 'delivery_entries',
      about: 'DMR entries (invoices/challans received)',
      fetch: api.dmr.listEntries,
      module: 'procurement',
      submodule: 'dmr',
      siteParam: 'site',
    ),
    AiDataArea(
      key: 'imprest_entries',
      about: 'imprest (petty cash) purchase entries',
      fetch: api.dmr.listImprest,
      module: 'procurement',
      submodule: 'dmr',
    ),
    AiDataArea(key: 'vendors', about: 'vendors/suppliers', fetch: s.vendors.list),
    AiDataArea(key: 'items', about: 'item/material master', fetch: s.items.list),
    AiDataArea(key: 'categories', about: 'item categories', fetch: s.categories.list),
    AiDataArea(key: 'sub_categories', about: 'item sub-categories', fetch: s.subCategories.list),
    AiDataArea(key: 'brands', about: 'brands', fetch: s.brands.list),
    AiDataArea(key: 'uoms', about: 'units of measure', fetch: s.uoms.list),
    AiDataArea(key: 'gst_rates', about: 'GST rates', fetch: s.gsts.list),
    // Inventory
    AiDataArea(
      key: 'stock',
      about: 'inventory stock per item: received, issued, balance',
      fetch: api.inventory.statistics,
      module: 'inventory',
      submodule: 'inventory',
    ),
    AiDataArea(
      key: 'material_issues',
      about: 'material issue records (IMR)',
      fetch: api.inventory.listImr,
      module: 'inventory',
      submodule: 'material_issue',
      siteParam: 'site_id',
    ),
    AiDataArea(
      key: 'site_transfers',
      about: 'inter-site material transfers',
      fetch: api.inventory.listTransfers,
      module: 'inventory',
      submodule: 'inter_site_transfer',
      siteParam: 'origin_site',
    ),
    AiDataArea(
      key: 'scrap',
      about: 'scrap disposal records',
      fetch: api.inventory.listScrap,
      module: 'inventory',
      submodule: 'scrape_disposal',
      siteParam: 'site_id',
    ),
    // Platform
    AiDataArea(
      key: 'notifications',
      about: 'the user\'s notifications',
      fetch: (p) async {
        final res = await api.notifications.list(p);
        return PaginatedResult(items: res.items, pagination: res.pagination);
      },
      summary: (row) => AiCompact.record(
        row,
        only: const {'title', 'message', 'body', 'type', 'is_read', 'read', 'createdAt'},
      ),
    ),
    AiDataArea(key: 'audit_logs', about: 'who changed what (audit trail)', fetch: s.auditLogs.list),
    AiDataArea(key: 'payments', about: 'subscription payments', fetch: api.billing.payments),
  ];
}

Map<String, dynamic> _user(Map<String, dynamic> row) => {
      'name': AiCompact.label(row['name']),
      'email': AiCompact.label(row['email']),
      'phone': AiCompact.label(row['phone']),
      'role': AiCompact.label(row['role']),
      'sites': AiCompact.label(row['sites']),
      'active': row['isActive'],
    }..removeWhere((_, v) => v == null);

Map<String, dynamic> _purchaseOrder(Map<String, dynamic> row) {
  num amount = 0;
  final vendors = row['vendors_total'];
  if (vendors is List) {
    for (final v in vendors) {
      if (v is Map && v['total_amount'] is num) amount += v['total_amount'] as num;
    }
  }
  final site = siteNameOf(row);
  final vendor = vendorNamesOf(row);
  final number = AiCompact.label(row['po_number']) ?? AiCompact.label(row['ro_number']);
  return {
    'po_number': number ?? 'not issued yet',
    'status': row['status'],
    'title': AiCompact.label(row['title']),
    'site': site.isEmpty ? null : site,
    'vendor': vendor.isEmpty ? null : vendor,
    'date': AiCompact.record({'d': row['poStartDate'] ?? row['createdAt']})['d'],
    'amount': amount > 0 ? amount : null,
    'requisition_no': row['requisition_request_number'],
  }..removeWhere((_, v) => v == null);
}
