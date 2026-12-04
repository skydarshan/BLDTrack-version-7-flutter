/// Product toggles for PM surfaces that mirror the web dashboard.
///
/// **Actions required** = web `/dashboard/approvals` (`/pms/actions`).
/// **Progress hub** = mobile summary of structure / progress model (`/pms/progress`).
/// **Progress model** = 3D / grid tab inside project detail (web project tab).
class MobileFeatureFlags {
  MobileFeatureFlags._();

  static const bool approvalsInboxEnabled = true;
  static const bool progressHubEnabled = true;
  static const bool progressModelEnabled = true;
}