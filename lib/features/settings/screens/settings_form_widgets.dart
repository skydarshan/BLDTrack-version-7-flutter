import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/global_fab_visibility.dart';
import '../../../core/utils/form_validators.dart';
import '../../pms/widgets/pickers.dart';

Map<String, String> emptyAddress() => {
      'street_address': '',
      'street_address2': '',
      'city': '',
      'state': '',
      'zip_code': '',
      'country': '',
    };

Map<String, String> addressFrom(dynamic raw) {
  final base = emptyAddress();
  if (raw is! Map) return base;
  for (final key in base.keys) {
    base[key] = raw[key]?.toString() ?? '';
  }
  return base;
}

/// Nested address text fields (street / city / state / zip / country).
class AddressFields extends StatelessWidget {
  const AddressFields({
    super.key,
    required this.values,
    required this.onChanged,
  });

  final Map<String, String> values;
  final void Function(String key, String value) onChanged;

  @override
  Widget build(BuildContext context) {
    Widget field(String key, String label, {int maxLines = 1}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextFormField(
          initialValue: values[key] ?? '',
          maxLines: maxLines,
          decoration: InputDecoration(labelText: label),
          onChanged: (v) => onChanged(key, v),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8, top: 4),
          child: Text(
            'Address',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        field('street_address', 'Street'),
        field('street_address2', 'Street 2'),
        field('city', 'City'),
        field('state', 'State'),
        field('zip_code', 'ZIP'),
        field('country', 'Country'),
      ],
    );
  }
}

/// Multi-select chips backed by [OptionItem] list.
class MultiSelectField extends StatelessWidget {
  const MultiSelectField({
    super.key,
    required this.label,
    required this.options,
    required this.selectedIds,
    required this.onChanged,
    this.required = false,
  });

  final String label;
  final List<OptionItem> options;
  final List<String> selectedIds;
  final ValueChanged<List<String>> onChanged;
  final bool required;

  Future<void> _open(BuildContext context) async {
    final selected = Set<String>.from(selectedIds);
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (context, setLocal) {
            final filtered = options
                .where(
                  (o) => o.label.toLowerCase().contains(query.toLowerCase()),
                )
                .toList();
            return FittedListSheet(
              title: label,
              topInset: topInset,
              headerTrailing: TextButton(
                onPressed: () => Navigator.pop(ctx, selected.toList()),
                child: const Text('Done'),
              ),
              search: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search…',
                ),
                onChanged: (v) => setLocal(() => query = v),
              ),
              emptyMessage: 'No matches',
              itemCount: filtered.length,
              itemBuilder: (_, i) {
                final o = filtered[i];
                final checked = selected.contains(o.value);
                return CheckboxListTile(
                  value: checked,
                  title: Text(o.label),
                  onChanged: (v) {
                    setLocal(() {
                      if (v == true) {
                        selected.add(o.value);
                      } else {
                        selected.remove(o.value);
                      }
                    });
                  },
                );
              },
            );
          },
        );
      },
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final labels = <String>[];
    for (final id in selectedIds) {
      final match = options.where((o) => o.value == id);
      labels.add(match.isEmpty ? id : match.first.label);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickerField(
          label: label,
          required: required,
          valueLabel: labels.isEmpty ? '' : '${labels.length} selected',
          onTap: () => _open(context),
        ),
        if (labels.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < selectedIds.length; i++)
                InputChip(
                  label: Text(labels[i]),
                  onDeleted: () {
                    final next = List<String>.from(selectedIds)..removeAt(i);
                    onChanged(next);
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

List<String> idsFromRefs(dynamic raw) {
  if (raw is! List) return const [];
  return raw
      .map((e) {
        if (e is Map) return (e['_id'] ?? e['id'])?.toString();
        return e?.toString();
      })
      .whereType<String>()
      .where((e) => e.isNotEmpty)
      .toList();
}

String refId(dynamic raw) {
  if (raw == null) return '';
  if (raw is Map) return (raw['_id'] ?? raw['id'])?.toString() ?? '';
  return raw.toString();
}

String formatModuleLabel(String module) {
  switch (module) {
    case 'dpr':
      return 'DPR';
    case 'projectstructure':
      return 'Project Structure';
    case 'projectmodel':
      return 'Progress Model';
    case 'taskprogress':
      return 'Task Progress';
    case 'projecttemplate':
      return 'Project Templates';
    case 'projectconstraint':
      return 'Constraints';
  }
  return module
      .split(RegExp(r'[-_]'))
      .where((p) => p.isNotEmpty)
      .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
      .join(' ');
}

/// Defers controller disposal until a modal sheet route has fully closed.
void deferDisposeSheetControllers(
  ModalRoute<dynamic>? sheetRoute,
  void Function() dispose,
) {
  final close = sheetRoute?.completed ?? Future<void>.value();
  close.whenComplete(() {
    WidgetsBinding.instance.addPostFrameCallback((_) => dispose());
  });
}

/// Password field with show/hide eye and optional live strength indicator.
class PasswordTextField extends StatefulWidget {
  const PasswordTextField({
    super.key,
    required this.controller,
    this.labelText,
    this.errorText,
    this.hintText,
    this.validateStrength = false,
    this.enabled = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? labelText;
  final String? errorText;
  final String? hintText;
  final bool validateStrength;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  State<PasswordTextField> createState() => _PasswordTextFieldState();
}

class _PasswordTextFieldState extends State<PasswordTextField> {
  bool _obscure = true;

  void _toggleObscure() {
    final selection = widget.controller.selection;
    final text = widget.controller.text;
    setState(() => _obscure = !_obscure);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (text != widget.controller.text) return;
      widget.controller.value = widget.controller.value.copyWith(
        selection: selection,
        composing: TextRange.empty,
      );
    });
  }

  void _onTextChanged(String value) {
    setState(() {});
    widget.onChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    Widget? strengthIcon;
    if (widget.validateStrength && text.isNotEmpty) {
      final err = FormValidators.strongPassword(text);
      strengthIcon = Icon(
        err == null ? Icons.check_circle_outline : Icons.cancel_outlined,
        color: err == null ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
        size: 22,
      );
    }

    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _obscure,
      obscuringCharacter: '•',
      autocorrect: false,
      enableSuggestions: false,
      // visiblePassword forces plain text on Android; use text when masked.
      keyboardType:
          _obscure ? TextInputType.text : TextInputType.visiblePassword,
      onChanged: _onTextChanged,
      decoration: InputDecoration(
        labelText: widget.labelText,
        errorText: widget.errorText,
        hintText: widget.hintText,
        prefixIcon: strengthIcon != null
            ? Padding(
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: strengthIcon,
              )
            : null,
        prefixIconConstraints: strengthIcon != null
            ? const BoxConstraints(minWidth: 40, minHeight: 40)
            : null,
        suffixIcon: IconButton(
          onPressed: widget.enabled ? _toggleObscure : null,
          tooltip: _obscure ? 'Show password' : 'Hide password',
          style: IconButton.styleFrom(
            foregroundColor: AppTheme.muted,
            minimumSize: const Size(48, 48),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(
            _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 22,
          ),
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 48,
          minHeight: 48,
        ),
      ),
    );
  }
}

Future<T?> showSettingsBottomSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext ctx) builder,
}) async {
  final fab = context.read<GlobalFabVisibility>();
  fab.suppress();
  try {
    return await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        bottom: false,
        child: builder(ctx),
      ),
    );
  } finally {
    fab.unsuppress();
  }
}

/// Masters list search — single left search icon; clear (×) on the right when typing.
class SettingsSearchField extends StatefulWidget {
  const SettingsSearchField({
    super.key,
    required this.controller,
    required this.onSearch,
    this.hintText = 'Search…',
    this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onSearch;
  final String hintText;
  final ValueChanged<String>? onChanged;

  @override
  State<SettingsSearchField> createState() => _SettingsSearchFieldState();
}

class _SettingsSearchFieldState extends State<SettingsSearchField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() => setState(() {});

  void _clear() {
    widget.controller.clear();
    widget.onChanged?.call('');
    widget.onSearch();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.trim().isNotEmpty;
    return TextField(
      controller: widget.controller,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => widget.onSearch(),
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        hintText: widget.hintText,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: hasText
            ? IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close),
                onPressed: _clear,
              )
            : null,
      ),
    );
  }
}

Widget settingsPaginationRow({
  required int page,
  required int totalPages,
  required VoidCallback? onPrev,
  required VoidCallback? onNext,
}) {
  if (totalPages <= 1) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 16),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton(onPressed: onPrev, child: const Text('Prev')),
        Text('$page / $totalPages', style: const TextStyle(color: AppTheme.muted)),
        TextButton(onPressed: onNext, child: const Text('Next')),
      ],
    ),
  );
}
