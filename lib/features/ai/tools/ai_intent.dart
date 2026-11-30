/// Recognises plain data questions ("how many users by role?", "list
/// vendors") so the app can fetch the answer before the model runs. Small
/// on-device models sometimes refuse instead of calling a tool; handing them
/// the facts up front makes these questions reliable.
class AiIntent {
  const AiIntent({required this.area, this.groupBy, this.team = false});

  final String area;
  final String? groupBy;

  /// "Users/people/team in project X": answered from the project team.
  final bool team;

  static const _areas = <(String, String)>[
    ('purchase_orders', r'\bpurchase orders?\b|\bpos?\b'),
    ('rate_comparatives', r'\brate comparatives?\b|\brcs?\b'),
    ('requisitions', r'\brequisitions?\b|\brrs?\b|\bpurchase requests?\b'),
    ('daily_reports', r'\bdprs?\b|\bdaily (progress )?reports?\b'),
    ('material_issues', r'\bmaterial issues?\b|\bimrs?\b'),
    ('deliveries', r'\bdeliver(y|ies)\b|\bdmrs?\b'),
    ('site_transfers', r'\b(inter[- ]?site )?transfers?\b'),
    ('scrap', r'\bscrap\b'),
    ('stock', r'\bstocks?\b|\binventory\b'),
    ('site_staff', r'\bsite staff\b|\bstaff\b|\bworkers?\b|\blabou?rs?\b'),
    ('contractors', r'\b(sub)?contractors?\b'),
    ('vendors', r'\bvendors?\b|\bsuppliers?\b'),
    ('tasks', r'\btasks?\b'),
    ('project_templates', r'\btemplates?\b'),
    ('projects', r'\bprojects?\b'),
    ('users', r'\busers?\b|\bpeople\b|\bemployees?\b|\bmembers?\b|\bteam\b|\blogins?\b'),
    ('roles', r'\broles?\b'),
    ('sites', r'\bsites?\b'),
    ('items', r'\bitems?\b|\bmaterials?\b'),
    ('categories', r'\bcategor(y|ies)\b'),
    ('brands', r'\bbrands?\b'),
    ('notifications', r'\bnotifications?\b'),
    ('audit_logs', r'\baudit\b'),
  ];

  static const _groupFields = {
    'role': 'role',
    'roles': 'role',
    'status': 'status',
    'statuses': 'status',
    'site': 'site',
    'sites': 'site',
    'project': 'project',
    'projects': 'project',
    'vendor': 'vendor',
    'vendors': 'vendor',
    'category': 'category',
    'categories': 'category',
    'priority': 'priority',
  };

  static final _group = RegExp(
    r'\b(?:by|per|each|every|for each|according to|across)\s+(\w+)|\b(\w+)[- ]wise\b',
  );

  static final _dataWords = RegExp(
    r'\b(how many|count|counts|total|number of|list|show|give|tell|which|who|all|any|details?|summary|status|pending|latest|recent|what about|are there|do we have|find|get|check|these|those)\b',
  );

  static final _generalQuestion = RegExp(
    r'^\s*(explain|define|what is an?|what does|what are the benefits|how (do|to|can) i)\b',
  );

  /// The data lookup to run before the model answers, or null.
  static AiIntent? detect(String text) {
    var t = text.toLowerCase().replaceAll(RegExp(r'[^\w\s-]'), ' ');
    if (_generalQuestion.hasMatch(t) || !_dataWords.hasMatch(t)) return null;

    String? groupBy;
    for (final m in _group.allMatches(t)) {
      final word = m.group(1) ?? m.group(2);
      final field = _groupFields[word];
      if (field != null) {
        groupBy = field;
        t = t.replaceRange(m.start, m.end, ' ');
        break;
      }
    }

    final people = RegExp(r'\b(users?|people|members?|team|staff|employees?)\b').hasMatch(t);
    if (people && groupBy == null && RegExp(r'\bprojects?\b').hasMatch(t)) {
      return const AiIntent(area: 'projects', team: true);
    }

    for (final (area, pattern) in _areas) {
      if (RegExp(pattern).hasMatch(t)) {
        return AiIntent(area: area, groupBy: groupBy);
      }
    }
    return null;
  }
}
