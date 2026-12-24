enum MembershipPlan { free, basic, deluxe }

/// What the server says the member may do. Paid plans have no swipe numbers.
class Membership {
  const Membership(
      {this.plan = MembershipPlan.free,
      this.swipeLimit,
      this.swipesLeft,
      this.refreshAt,
      this.specialLimit = 0,
      this.specialLeft = 0});

  /// [now] turns the remaining time into this phone's own clock.
  factory Membership.fromServer(Map<String, dynamic> data, {DateTime? now}) {
    final wait = data['refreshInMs'] as num?;
    return Membership(
        plan: MembershipPlan.values.byName(data['plan'] as String),
        swipeLimit: (data['swipeLimit'] as num?)?.toInt(),
        swipesLeft: (data['swipesLeft'] as num?)?.toInt(),
        refreshAt: wait == null
            ? null
            : (now ?? DateTime.now()).add(Duration(milliseconds: wait.toInt())),
        specialLimit: (data['specialLimit'] as num? ?? 0).toInt(),
        specialLeft: (data['specialLeft'] as num? ?? 0).toInt());
  }

  /// How long a free member waits after the last swipe.
  static const pause = Duration(hours: 12);
  static const freeSwipes = 20;

  final MembershipPlan plan;
  final int? swipeLimit, swipesLeft;
  final DateTime? refreshAt;
  final int specialLimit, specialLeft;

  bool get paid => plan != MembershipPlan.free;

  /// Whether the member is waiting for new swipes.
  bool locked([DateTime? now]) =>
      !paid && (refreshAt?.isAfter(now ?? DateTime.now()) ?? false);

  /// Swipes to show; a finished pause already counts as refilled.
  int? left([DateTime? now]) =>
      swipesLeft == 0 && !locked(now) ? swipeLimit : swipesLeft;

  Membership afterSwipe() {
    final before = left();
    if (paid || before == null) return this;
    final rest = before > 0 ? before - 1 : 0;
    return _with(rest, rest == 0 ? DateTime.now().add(pause) : null);
  }

  Membership waiting(Duration time) => _with(0, DateTime.now().add(time));

  Membership _with(int left, DateTime? refreshAt) => Membership(
      plan: plan,
      swipeLimit: swipeLimit ?? freeSwipes,
      swipesLeft: left,
      refreshAt: refreshAt,
      specialLimit: specialLimit,
      specialLeft: specialLeft);

  Membership afterSpecial() => Membership(
      plan: plan,
      swipeLimit: swipeLimit,
      swipesLeft: swipesLeft,
      refreshAt: refreshAt,
      specialLimit: specialLimit,
      specialLeft: specialLeft > 0 ? specialLeft - 1 : 0);
}
