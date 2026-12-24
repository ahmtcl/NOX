enum MembershipPlan { free, basic, deluxe }

/// What the server says the member may do. Paid plans have no swipe numbers.
class Membership {
  const Membership(
      {this.plan = MembershipPlan.free,
      this.swipeLimit,
      this.swipesLeft,
      this.refreshAt,
      this.specialLimit = 0,
      this.specialLeft = 0,
      this.extraSwipes = 0,
      this.extraSpecials = 0,
      this.boosts = 0,
      this.boostUntil});

  /// [now] turns the remaining times into this phone's own clock.
  factory Membership.fromServer(Map<String, dynamic> data, {DateTime? now}) {
    int count(String key) => (data[key] as num? ?? 0).toInt();
    DateTime? after(String key) => switch (data[key]) {
          final num ms =>
            (now ?? DateTime.now()).add(Duration(milliseconds: ms.toInt())),
          _ => null
        };
    return Membership(
        plan: MembershipPlan.values.byName(data['plan'] as String),
        swipeLimit: (data['swipeLimit'] as num?)?.toInt(),
        swipesLeft: (data['swipesLeft'] as num?)?.toInt(),
        refreshAt: after('refreshInMs'),
        specialLimit: count('specialLimit'),
        specialLeft: count('specialLeft'),
        extraSwipes: count('extraSwipes'),
        extraSpecials: count('extraSpecials'),
        boosts: count('boosts'),
        boostUntil: after('boostInMs'));
  }

  /// How long a free member waits after the last swipe.
  static const pause = Duration(hours: 12);
  static const freeSwipes = 20;

  final MembershipPlan plan;
  final int? swipeLimit, swipesLeft;
  final DateTime? refreshAt;
  final int specialLimit, specialLeft;

  /// Bought one-time packs. They are used after the plan's own allowance.
  final int extraSwipes, extraSpecials;

  /// Boosts ready to use, with the monthly one of Deluxe.
  final int boosts;
  final DateTime? boostUntil;

  bool get paid => plan != MembershipPlan.free;

  /// Special Interests that can be sent now.
  int get specials => specialLeft + extraSpecials;

  /// How long the running boost still lasts.
  Duration? boostLeft([DateTime? now]) {
    final left = boostUntil?.difference(now ?? DateTime.now());
    return left == null || left <= Duration.zero ? null : left;
  }

  bool _resting(DateTime? now) =>
      refreshAt?.isAfter(now ?? DateTime.now()) ?? false;

  /// Whether the member is waiting for new swipes.
  bool locked([DateTime? now]) => !paid && extraSwipes == 0 && _resting(now);

  int? _own([DateTime? now]) =>
      swipesLeft == 0 && !_resting(now) ? swipeLimit : swipesLeft;

  /// Swipes to show; a finished pause already counts as refilled.
  int? left([DateTime? now]) =>
      switch (_own(now)) { final own? => own + extraSwipes, null => null };

  Membership afterSwipe() {
    final own = _own();
    if (paid || own == null) return this;
    if (own == 0) return _with(extraSwipes: _less(extraSwipes));
    return _with(
        swipesLeft: own - 1,
        refreshAt: () => own == 1 ? DateTime.now().add(pause) : null);
  }

  Membership waiting(Duration time) => _with(
      swipesLeft: 0, extraSwipes: 0, refreshAt: () => DateTime.now().add(time));

  Membership afterSpecial() => specialLeft > 0
      ? _with(specialLeft: specialLeft - 1)
      : _with(extraSpecials: _less(extraSpecials));

  static int _less(int n) => n > 0 ? n - 1 : 0;

  Membership _with(
          {int? swipesLeft,
          DateTime? Function()? refreshAt,
          int? specialLeft,
          int? extraSwipes,
          int? extraSpecials}) =>
      Membership(
          plan: plan,
          swipeLimit: swipeLimit ?? (swipesLeft == null ? null : freeSwipes),
          swipesLeft: swipesLeft ?? this.swipesLeft,
          refreshAt: refreshAt == null ? this.refreshAt : refreshAt(),
          specialLimit: specialLimit,
          specialLeft: specialLeft ?? this.specialLeft,
          extraSwipes: extraSwipes ?? this.extraSwipes,
          extraSpecials: extraSpecials ?? this.extraSpecials,
          boosts: boosts,
          boostUntil: boostUntil);
}
