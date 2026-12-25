import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../premium/domain/membership.dart';
import '../data/report_api.dart';

/// Picks a plan or one-time extras to give; nothing is paid for here.
class GrantSheet extends StatefulWidget {
  const GrantSheet({super.key});

  @override
  State<GrantSheet> createState() => _GrantSheetState();
}

class _GrantSheetState extends State<GrantSheet> {
  MembershipPlan? _plan;
  int? _days;
  final _extras = {'swipes': 0, 'specials': 0, 'boosts': 0};

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final paid = _plan != null && _plan != MembershipPlan.free;
    Widget chips<T>(List<T> values, T selected, String Function(T) label,
            ValueChanged<T> onTap) =>
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final value in values)
            ChoiceChip(
                label: Text(label(value)),
                selected: value == selected,
                onSelected: (_) => setState(() => onTap(value))),
        ]);
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l.grantTitle, style: theme.titleLarge),
                  const SizedBox(height: 16),
                  Text(l.grantPlan, style: theme.titleSmall),
                  const SizedBox(height: 8),
                  chips<MembershipPlan?>([null, ...MembershipPlan.values],
                      _plan, l.grantPlanName, (value) => _plan = value),
                  if (paid) ...[
                    const SizedBox(height: 16),
                    Text(l.grantHowLong, style: theme.titleSmall),
                    const SizedBox(height: 8),
                    chips<int?>(const [30, 365, null], _days, l.grantDays,
                        (value) => _days = value),
                  ],
                  for (final key in _extras.keys) ...[
                    const SizedBox(height: 16),
                    Text(l.grantExtra(key), style: theme.titleSmall),
                    const SizedBox(height: 8),
                    chips<int>(
                        const [0, 5, 50, 1000],
                        _extras[key]!,
                        (n) => n == 0 ? l.grantNone : '+$n',
                        (value) => _extras[key] = value),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                      onPressed:
                          _plan == null && _extras.values.every((n) => n == 0)
                              ? null
                              : () => Navigator.pop<Grant>(context, (
                                    plan: _plan,
                                    days: paid ? _days : null,
                                    swipes: _extras['swipes']!,
                                    specials: _extras['specials']!,
                                    boosts: _extras['boosts']!
                                  )),
                      child: Text(l.grantApply)),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(l.safetyCancel)),
                ])));
  }
}
