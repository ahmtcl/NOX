import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/firebase/functions_error.dart';
import '../../premium/domain/membership.dart';
import '../../safety/domain/safety_models.dart';
import '../../standing/data/standing_repository.dart';
import '../../voice/data/voice_api.dart';

/// [code] is `accessDenied`, `changed`, `restricted`, `administrator` or
/// `unavailable`.
class ReportFailure implements Exception {
  const ReportFailure(this.code);
  final String code;
}

class ReportedMember {
  const ReportedMember(
      {required this.uid,
      required this.reasons,
      required this.people,
      this.urgent = false,
      this.name,
      this.age});
  final String uid;
  final String? name;
  final int? age;

  /// How many different members reported this one.
  final int people;
  final bool urgent;
  final List<ReportReason> reasons;
}

class RestrictedMember {
  const RestrictedMember(this.uid, this.standing, {this.name, this.age});
  final String uid;
  final String? name;
  final int? age;
  final Standing standing;
}

typedef MemberReport = ({
  String id,
  int by,
  ReportReason reason,
  String? details,
  DateTime at
});
typedef ReportedMessage = ({
  bool byReported,
  String text,
  ({VoiceRef ref, int seconds})? voice
});
typedef Reporter = ({String? name, List<ReportedMessage> messages});
typedef PastDecision = ({
  String action,
  ReportReason? reason,
  int? days,
  DateTime at
});

class FoundMember {
  const FoundMember(this.uid,
      {this.name, this.age, this.city, this.restricted = false});
  final String uid;
  final String? name, city;
  final int? age;
  final bool restricted;
}

/// [sha] names the exact picture; [removed] ones are hidden already.
typedef MemberPhoto = ({Uint8List bytes, String sha, bool removed});

/// [days] null has no end. A null [plan] leaves the plan as it is.
typedef Grant = ({
  MembershipPlan? plan,
  int? days,
  int swipes,
  int specials,
  int boosts
});

/// One member as an administrator sees them, with or without reports.
class ReportCase {
  const ReportCase(
      {required this.uid,
      required this.reports,
      required this.reporters,
      this.exists = true,
      this.waiting = 0,
      this.name,
      this.age,
      this.email,
      this.plan = MembershipPlan.free,
      this.planUntil,
      this.extras = (swipes: 0, specials: 0, boosts: 0),
      this.texts = const [],
      this.photos = const [],
      this.history = const [],
      this.restriction});
  final String uid;
  final String? name;
  final int? age;

  /// False once the account is gone; only closing the reports is left then.
  final bool exists;

  /// Everything that waits, which can be more than [reports].
  final int waiting;
  final List<String> texts;
  final List<MemberPhoto> photos;
  final String? email;
  final MembershipPlan plan;

  /// Null for a plan without an end.
  final DateTime? planUntil;
  final ({int swipes, int specials, int boosts}) extras;
  final List<MemberReport> reports;
  final List<Reporter> reporters;
  final List<PastDecision> history;
  final Standing? restriction;
}

enum ReportAction { dismiss, warn, suspend, close }

abstract interface class ReportApi {
  Future<({int total, List<ReportedMember> items})> waiting();
  Future<ReportCase> open(String uid);
  Future<void> decide(ReportCase shown, ReportAction action,
      {ReportReason? reason, int? days});
  Future<List<RestrictedMember>> restricted();
  Future<void> lift(String uid);
  Future<List<FoundMember>> find(String query);
  Future<void> removePhoto(String uid, String sha);
  Future<void> clearTexts(String uid);
  Future<void> grant(String uid, Grant grant);
  Future<void> erase(String uid);
}

class CallableReportApi implements ReportApi {
  CallableReportApi(
      {Future<Object?> Function(String, Map<String, dynamic>)? invoke})
      : _invoke = invoke;
  final Future<Object?> Function(String, Map<String, dynamic>)? _invoke;

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      final raw = _invoke != null
          ? await _invoke(name, data)
          : (await FirebaseFunctions.instanceFor(region: 'europe-west1')
                  .httpsCallable(name,
                      // Erasing an account walks through all its chats.
                      options: HttpsCallableOptions(
                          timeout:
                              Duration(minutes: name == 'eraseMember' ? 5 : 1)))
                  .call<Object?>(data))
              .data;
      return Map<String, dynamic>.from(raw as Map);
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final reason = details is Map ? details['reason'] : null;
      throw ReportFailure(switch (e.plainCode) {
        'permission-denied' || 'unauthenticated' => 'accessDenied',
        'failed-precondition' => switch (reason) {
            'restricted' || 'administrator' => reason as String,
            _ => 'changed'
          },
        _ => 'unavailable',
      });
    }
  }

  static List<Map> _maps(Object? list) => (list as List).cast<Map>();
  static ReportReason _reason(Object? name) =>
      ReportReason.values.asNameMap()[name] ?? ReportReason.other;
  static DateTime _time(Object? ms) =>
      DateTime.fromMillisecondsSinceEpoch((ms as num).toInt());
  static Standing _standing(Map data) => Standing(
      StandingStatus.values.byName(data['status'] as String),
      _reason(data['reason']),
      until: data['until'] == null ? null : _time(data['until']));

  @override
  Future<({int total, List<ReportedMember> items})> waiting() async {
    final data = await _call('getReports', const {});
    return (
      total: data['total'] as int,
      items: [
        for (final item in _maps(data['items']))
          ReportedMember(
              uid: item['uid'] as String,
              name: item['name'] as String?,
              age: item['age'] as int?,
              people: item['people'] as int,
              urgent: item['urgent'] == true,
              reasons: (item['reasons'] as List).map(_reason).toList())
      ]
    );
  }

  @override
  Future<ReportCase> open(String uid) async {
    final data = await _call('getReport', {'uid': uid});
    final restriction = data['restriction'] as Map?;
    final extras = data['extras'] as Map;
    return ReportCase(
        uid: uid,
        name: data['name'] as String?,
        age: data['age'] as int?,
        email: data['email'] as String?,
        plan: MembershipPlan.values.byName(data['plan'] as String),
        planUntil: data['planUntil'] == null ? null : _time(data['planUntil']),
        extras: (
          swipes: extras['swipes'] as int,
          specials: extras['specials'] as int,
          boosts: extras['boosts'] as int
        ),
        exists: data['exists'] == true,
        waiting: data['waiting'] as int,
        texts: (data['texts'] as List).cast<String>(),
        photos: [
          for (final photo in data['photos'] as List)
            (
              bytes: base64Decode((photo as Map)['bytes'] as String),
              sha: photo['sha'] as String,
              removed: photo['removed'] == true
            )
        ],
        restriction: restriction == null ? null : _standing(restriction),
        reports: [
          for (final r in _maps(data['reports']))
            (
              id: r['id'] as String,
              by: r['by'] as int,
              reason: _reason(r['reason']),
              details: r['details'] as String?,
              at: _time(r['at'])
            )
        ],
        reporters: [
          for (final r in _maps(data['reporters']))
            (
              name: r['name'] as String?,
              messages: [
                for (final m in _maps(r['messages']))
                  (
                    byReported: m['byReported'] == true,
                    text: m['text'] as String,
                    voice: switch (m['voice']) {
                      final Map voice => (
                          ref: (
                            session: voice['session'] as String,
                            id: voice['id'] as String
                          ),
                          seconds: voice['seconds'] as int
                        ),
                      _ => null
                    }
                  )
              ]
            )
        ],
        history: [
          for (final h in _maps(data['history']))
            (
              action: h['action'] as String,
              reason: h['reason'] == null ? null : _reason(h['reason']),
              days: h['days'] as int?,
              at: _time(h['at'])
            )
        ]);
  }

  @override
  Future<void> decide(ReportCase shown, ReportAction action,
          {ReportReason? reason, int? days}) =>
      _call('decideReport', {
        'uid': shown.uid,
        'action': action.name,
        // Only what was on the screen; anything newer stays open.
        'reports': [for (final report in shown.reports) report.id],
        if (reason != null) 'reason': reason.name,
        if (days != null) 'days': days,
      });

  @override
  Future<List<RestrictedMember>> restricted() async => [
        for (final item
            in _maps((await _call('getRestricted', const {}))['items']))
          RestrictedMember(item['uid'] as String, _standing(item),
              name: item['name'] as String?, age: item['age'] as int?)
      ];

  @override
  Future<void> lift(String uid) => _call('liftRestriction', {'uid': uid});

  @override
  Future<List<FoundMember>> find(String query) async => [
        for (final item
            in _maps((await _call('findMembers', {'query': query}))['items']))
          FoundMember(item['uid'] as String,
              name: item['name'] as String?,
              age: item['age'] as int?,
              city: item['city'] as String?,
              restricted: item['restricted'] == true)
      ];

  @override
  Future<void> removePhoto(String uid, String sha) =>
      _call('removePhoto', {'uid': uid, 'sha': sha});

  @override
  Future<void> clearTexts(String uid) => _call('clearTexts', {'uid': uid});

  @override
  Future<void> grant(String uid, Grant grant) => _call('grantMember', {
        'uid': uid,
        if (grant.plan != null) 'plan': grant.plan!.name,
        if (grant.days != null) 'days': grant.days,
        if (grant.swipes > 0) 'swipes': grant.swipes,
        if (grant.specials > 0) 'specials': grant.specials,
        if (grant.boosts > 0) 'boosts': grant.boosts,
      });

  @override
  Future<void> erase(String uid) => _call('eraseMember', {'uid': uid});
}
