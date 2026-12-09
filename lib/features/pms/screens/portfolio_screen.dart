import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../services/pms_services.dart';
import '../utils/portfolio_format.dart';
import '../widgets/pms_widgets.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  bool _usePortfolioFallback(ApiException e) {
    if (e.statusCode == 404 || e.statusCode == 501) return true;
    if (e.statusCode == 400 &&
        e.message.toLowerCase().contains('validation failed')) {
      return true;
    }
    return false;
  }

  String _portfolioErrorMessage(ApiException e) {
    if (e.statusCode == 403) {
      return 'You do not have permission to view the portfolio.';
    }
    final detail = e.displayMessage;
    if (detail.toLowerCase() == 'validation failed') {
      return 'Could not load portfolio data. Pull to retry or check Project Management access.';
    }
    return detail;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pms = context.read<PmsServices>();
      Map<String, dynamic>? data;
      try {
        data = await pms.dashboard.portfolio();
      } on ApiException catch (e) {
        if (!_usePortfolioFallback(e)) rethrow;
        data = await buildPortfolioFallback(pms);
      }
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _portfolioErrorMessage(e);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/pms');
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = parsePortfolioTotals(_data);
    final sites = parsePortfolioSites(_data);
    final projects = parsePortfolioProjects(_data);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => _onBack(context),
        ),
        automaticallyImplyLeading: false,
        title: const Row(
          children: [
            Icon(Icons.business_rounded, size: 22),
            SizedBox(width: 8),
            Text('Portfolio'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? NoAccessNotice(message: _error!, onRetry: _load)
              : _data == null
                  ? const Center(
                      child: Text(
                        'Nothing to show.',
                        style: TextStyle(color: AppTheme.muted),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: AppTheme.formPadding,
                        children: [
                          const Text(
                            'All your sites and projects side by side',
                            style: TextStyle(color: AppTheme.muted, fontSize: 13),
                          ),
                          const SizedBox(height: 12),
                          _PortfolioKpiGrid(totals: totals),
                          const SizedBox(height: 16),
                          _PortfolioTableSection(
                            title: 'By site',
                            emptyMessage: 'No sites in your scope.',
                            columns: const [
                              'Site',
                              'Projects',
                              'Avg progress',
                              'Delayed tasks',
                              'Open snags',
                              'Constraints',
                              'DPR today',
                              'Labour today',
                              'Late projects',
                            ],
                            rows: sites.isEmpty
                                ? const []
                                : sites
                                    .map(
                                      (s) => [
                                        portfolioSiteName(s),
                                        '${s['projects'] ?? 0}',
                                        '${s['avg_progress'] ?? 0}%',
                                        '${s['delayed_tasks'] ?? 0}',
                                        '${s['open_snags'] ?? 0}',
                                        '${s['open_constraints'] ?? 0}',
                                        '${s['dpr_today'] ?? 0}',
                                        '${s['labour_today'] ?? 0}',
                                        '${s['late_projects'] ?? 0}',
                                      ],
                                    )
                                    .toList(),
                          ),
                          const SizedBox(height: 12),
                          _PortfolioTableSection(
                            title: 'By project',
                            emptyMessage: 'No projects in your scope.',
                            columns: const [
                              'Project',
                              'Site',
                              'Progress',
                              'Planned end',
                              'Forecast end',
                              'Against plan',
                              'Delayed tasks',
                              'Open snags',
                              'Constraints',
                            ],
                            rows: projects.isEmpty
                                ? const []
                                : projects
                                    .map(
                                      (p) => [
                                        _portfolioProjectLabel(p),
                                        portfolioProjectSiteName(p),
                                        '${p['progress'] ?? 0}%',
                                        formatDate(p['planned_end']),
                                        formatDate(p['estimated_end']),
                                        portfolioSlipText(p['slip_days']),
                                        '${p['delayed_tasks'] ?? 0}',
                                        '${p['open_snags'] ?? 0}',
                                        '${p['open_constraints'] ?? 0}',
                                      ],
                                    )
                                    .toList(),
                            onRowTap: projects.isEmpty
                                ? null
                                : (index) {
                                    final id = idOf(projects[index]);
                                    if (id != null) {
                                      context.go('/pms/projects/$id');
                                    }
                                  },
                            slipDangerColumn: 5,
                            projectRows: projects,
                          ),
                        ],
                      ),
                    ),
    );
  }
}

bool _portfolioRowSlipLate(List<Map<String, dynamic>>? rows, int index) {
  if (rows == null || index < 0 || index >= rows.length) return false;
  final slip = rows[index]['slip_days'];
  if (slip is num) return slip > 0;
  return (int.tryParse('$slip') ?? 0) > 0;
}

String _portfolioProjectLabel(Map<String, dynamic> p) {
  final name = p['project_name']?.toString() ?? 'Project';
  final code = p['code']?.toString().trim();
  if (code != null && code.isNotEmpty) return '$name · $code';
  return name;
}

class _PortfolioKpiGrid extends StatelessWidget {
  const _PortfolioKpiGrid({required this.totals});

  final Map<String, dynamic> totals;

  @override
  Widget build(BuildContext context) {
    const labels = [
      ('Sites', 'sites'),
      ('Projects', 'projects'),
      ('Delayed tasks', 'delayed_tasks'),
      ('Open snags', 'open_snags'),
      ('Open constraints', 'open_constraints'),
      ('DPRs today', 'dpr_today'),
      ('Labour today', 'labour_today'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossCount = constraints.maxWidth >= 600 ? 4 : 2;
        return GridView.count(
          crossAxisCount: crossCount,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: crossCount >= 4 ? 1.6 : 1.45,
          children: [
            for (final entry in labels)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        entry.$1,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${totals[entry.$2] ?? 0}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PortfolioTableSection extends StatelessWidget {
  const _PortfolioTableSection({
    required this.title,
    required this.columns,
    required this.rows,
    required this.emptyMessage,
    this.onRowTap,
    this.slipDangerColumn,
    this.projectRows,
  });

  final String title;
  final List<String> columns;
  final List<List<String>> rows;
  final String emptyMessage;
  final void Function(int index)? onRowTap;
  final int? slipDangerColumn;
  final List<Map<String, dynamic>>? projectRows;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: const Color(0xFFF9FAFB),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 8),
            child: DataTable(
              headingRowHeight: 44,
              dataRowMinHeight: 44,
              dataRowMaxHeight: 56,
              horizontalMargin: 14,
              columnSpacing: 20,
              showCheckboxColumn: false,
              columns: [
                for (final c in columns)
                  DataColumn(label: Text(c, style: const TextStyle(fontSize: 12))),
              ],
              rows: rows.isEmpty
                  ? [
                      DataRow(
                        cells: [
                          DataCell(
                            SizedBox(
                              width: 320,
                              child: Text(
                                emptyMessage,
                                style: const TextStyle(color: AppTheme.muted),
                              ),
                            ),
                          ),
                          for (var i = 1; i < columns.length; i++)
                            const DataCell(SizedBox.shrink()),
                        ],
                      ),
                    ]
                  : [
                      for (var i = 0; i < rows.length; i++)
                        DataRow(
                          onSelectChanged: onRowTap == null
                              ? null
                              : (_) => onRowTap!(i),
                          cells: [
                            for (var c = 0; c < columns.length; c++)
                              DataCell(
                                Text(
                                  rows[i][c],
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: slipDangerColumn == c &&
                                            _portfolioRowSlipLate(projectRows, i)
                                        ? AppTheme.danger
                                        : null,
                                    fontWeight: slipDangerColumn == c &&
                                            _portfolioRowSlipLate(projectRows, i)
                                        ? FontWeight.w600
                                        : null,
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}