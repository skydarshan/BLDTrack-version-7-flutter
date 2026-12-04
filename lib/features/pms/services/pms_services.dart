import '../../../core/network/api_client.dart';
import 'approvals_api.dart';
import 'constraints_api.dart';
import 'dashboard_api.dart';
import 'documents_api.dart';
import 'labour_api.dart';
import 'links_api.dart';
import 'masters_api.dart';
import 'project_templates_api.dart';
import 'dpr_api.dart';
import 'projects_api.dart';
import 'quality_api.dart';
import 'structure_api.dart';
import 'tasks_api.dart';
import 'uploads_api.dart';

/// Shared PMS API facade injected via Provider.
class PmsServices {
  PmsServices(ApiClient client)
      : dashboard = DashboardApi(client),
        projects = ProjectsApi(client),
        tasks = TasksApi(client),
        dpr = DprApi(client),
        templates = ProjectTemplatesApi(client),
        masters = MastersApi(client),
        structure = StructureApi(client),
        labour = LabourApi(client),
        documents = DocumentsApi(client),
        quality = QualityApi(client),
        approvals = ApprovalsApi(client),
        uploads = UploadsApi(client),
        constraints = ConstraintsApi(client),
        links = LinksApi(client);

  final DashboardApi dashboard;
  final ProjectsApi projects;
  final TasksApi tasks;
  final DprApi dpr;
  final ProjectTemplatesApi templates;
  final MastersApi masters;
  final StructureApi structure;
  final LabourApi labour;
  final DocumentsApi documents;
  final QualityApi quality;
  final ApprovalsApi approvals;
  final UploadsApi uploads;
  final ConstraintsApi constraints;
  final LinksApi links;
}