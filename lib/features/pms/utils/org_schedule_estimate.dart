Map<String, dynamic>? orgScheduleEstimateConfig(Map<String, dynamic>? organization) {
  final pm = organization?['project_management_config'];
  if (pm is! Map) return null;
  final cfg = pm['schedule_estimate'];
  return cfg is Map ? Map<String, dynamic>.from(cfg) : null;
}

bool orgScheduleEstimateEnabled(Map<String, dynamic>? organization) {
  final cfg = orgScheduleEstimateConfig(organization);
  return cfg?['enabled'] == true;
}

bool orgScheduleAllowAcceptIntoPlan(Map<String, dynamic>? organization) {
  final cfg = orgScheduleEstimateConfig(organization);
  return cfg?['allow_accept_into_plan'] == true;
}