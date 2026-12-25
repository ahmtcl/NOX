import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/nox_ui.dart';
import '../application/report_controller.dart';
import '../data/report_api.dart';
import 'reports_page.dart';
import 'review_widgets.dart';

/// Finds any member, so an administrator can act without a report.
class MembersPage extends ConsumerStatefulWidget {
  const MembersPage({super.key});

  @override
  ConsumerState<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends ConsumerState<MembersPage> {
  final _query = TextEditingController();
  Future<List<FoundMember>>? _found;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final query = _query.text.trim();
    if (query.length < 2) return;
    FocusScope.of(context).unfocus();
    // An answer may arrive before the list below listens to it.
    final found = ref.read(reportApiProvider).find(query)..ignore();
    setState(() {
      _found = found;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
        appBar: AppBar(title: Text(l.membersTitle)),
        body: NoxBackdrop(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          child: TextField(
                              controller: _query,
                              autocorrect: false,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) => _search(),
                              decoration: InputDecoration(
                                  labelText: l.membersSearch,
                                  suffixIcon: IconButton(
                                      tooltip: l.membersFind,
                                      onPressed: _search,
                                      icon: const Icon(Icons.search))))),
                      Expanded(
                          child: _found == null
                              ? const SizedBox()
                              : FutureBuilder(
                                  future: _found,
                                  builder: (context, found) {
                                    if (found.connectionState !=
                                        ConnectionState.done) {
                                      return const Center(
                                          child: CircularProgressIndicator());
                                    }
                                    final error = found.error;
                                    if (error != null) {
                                      return ReviewStatus.failed(
                                          denied: error is ReportFailure &&
                                              error.code == 'accessDenied',
                                          title: l.membersFailed,
                                          deniedBody: l.reportDenied,
                                          onRetry: _search);
                                    }
                                    final members = found.requireData;
                                    if (members.isEmpty) {
                                      return ReviewStatus(NoxStatus(
                                          icon: Icons.search_off_rounded,
                                          title: l.membersNone));
                                    }
                                    return ListView(
                                        padding: const EdgeInsets.fromLTRB(
                                            20, 4, 20, 24),
                                        children: [
                                          for (final m in members)
                                            MemberTile(
                                                name: l.memberTitle(
                                                    m.name, m.age),
                                                lines: [
                                                  if (m.city != null) m.city!,
                                                  if (m.restricted)
                                                    l.memberRestricted
                                                ],
                                                onTap: () => context.push(
                                                    '/settings/reports/${Uri.encodeComponent(m.uid)}')),
                                        ]);
                                  })),
                    ])))));
  }
}
