import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../onboarding/presentation/widgets/opening_theme.dart';
import '../../premium/application/membership_controller.dart';
import '../../premium/domain/membership.dart';
import '../../profile/application/personal_profile_provider.dart';
import '../../profile/domain/profile_setup_catalog.dart';
import '../../profile/domain/profile_setup_draft.dart';
import '../application/discovery_controller.dart';
import '../application/discovery_filter_controller.dart';
import '../application/trip_controller.dart';
import '../data/trip_repository.dart';
import '../domain/cities.dart';
import '../domain/common_ground.dart';
import '../domain/discovery_filter.dart';

/// Narrows discovery. Every filter is visible to everyone; those of a higher
/// plan carry its name and lead to the plans.
class DiscoveryFilterPage extends ConsumerStatefulWidget {
  const DiscoveryFilterPage({super.key});

  @override
  ConsumerState<DiscoveryFilterPage> createState() =>
      _DiscoveryFilterPageState();
}

class _DiscoveryFilterPageState extends ConsumerState<DiscoveryFilterPage> {
  /// Null until something is touched; then the page's own unsaved choice.
  DiscoveryFilter? _draft;

  void _close() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final plan =
        ref.watch(membershipProvider).valueOrNull?.plan ?? MembershipPlan.free;
    final saved = ref.watch(discoveryFilterProvider).valueOrNull ??
        const DiscoveryFilter();
    final filter = (_draft ?? saved).within(plan);
    final mine = ref.watch(personalProfileProvider);
    final home = cityId(mine.valueOrNull?.city);
    final trip = ref.watch(tripProvider);
    final homeless = home == null && !mine.isLoading && trip == null;
    void set(DiscoveryFilter next) => setState(() => _draft = next);
    Set<String> toggled(Set<String> all, String id) =>
        all.contains(id) ? ({...all}..remove(id)) : {...all, id};

    Widget chips(Iterable<String> ids, String Function(String) label,
            Set<String> chosen, ValueChanged<Set<String>> onChanged) =>
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final id in ids)
            _Chip(
                label: label(id),
                selected: chosen.contains(id),
                onTap: () => onChanged(toggled(chosen, id)))
        ]);
    Widget choice<T>(
            List<(T, String)> options, T chosen, ValueChanged<T> onChanged) =>
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final (value, label) in options)
            _Chip(
                label: label,
                selected: value == chosen,
                onTap: () => onChanged(value))
        ]);
    Iterable<String> answers(ProfileQuestion question) => profileQuestions
        .firstWhere((q) => q.question == question)
        .choices
        .map((choice) => choice.id);

    Widget section(String title, MembershipPlan needs, Widget child,
            {String? note}) =>
        _Section(
            title: title,
            note: note,
            needs: needs,
            open: plan.index >= needs.index,
            child: child);

    final open = filter.maxAge == DiscoveryFilter.oldest;
    return OpeningTheme(
        child: Scaffold(
            appBar: AppBar(title: const Text('Filtreler'), actions: [
              if (filter.count > 0)
                TextButton(
                    onPressed: () => set(const DiscoveryFilter()),
                    child: const Text('Temizle')),
              const SizedBox(width: 8),
            ]),
            bottomNavigationBar: SafeArea(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: FilledButton(
                        onPressed: () {
                          ref
                              .read(discoveryFilterProvider.notifier)
                              .apply(filter);
                          _close();
                        },
                        child: Text(filter.count == 0
                            ? (trip == null ? 'Herkesi Göster' : 'Tamam')
                            : '${filter.count} Filtreyi Uygula')))),
            body: SafeArea(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  section(
                                      'Yakınlık',
                                      MembershipPlan.free,
                                      homeless
                                          ? Align(
                                              alignment: Alignment.centerLeft,
                                              child: OutlinedButton(
                                                  onPressed: () => context
                                                      .push('/profile/edit'),
                                                  child: const Text(
                                                      'Şehrini Ekle')))
                                          : _Distance(
                                              // Elsewhere the server looks
                                              // nearby unless told otherwise.
                                              km: filter.distanceKm ??
                                                  (trip == null
                                                      ? null
                                                      : tripDistanceKm),
                                              onChanged: (km) => set(
                                                  filter.copyWith(
                                                      distanceKm: () =>
                                                          km ??
                                                          (trip == null
                                                              ? null
                                                              : _Distance
                                                                  ._end)))),
                                      note: homeless
                                          ? 'Yakınlık için profiline Türkiye’den bir şehir yazmalısın.'
                                          : '${turkishCities[trip?.city ?? home] ?? 'Şehrin'} ile kişinin şehri arasındaki mesafe. Konumunu istemeyiz.'),
                                  section(
                                      'Başka şehirde keşfet',
                                      MembershipPlan.deluxe,
                                      _TripChoice(trip: trip, home: home),
                                      note:
                                          'Gitmeden oradaki insanlarla tanış. Kartında kendi şehrin yazar, yanında da nereye gideceğin.'),
                                  section(
                                      'Yaş aralığı: ${filter.minAge} – ${filter.maxAge}${open ? '+' : ''}',
                                      MembershipPlan.basic,
                                      RangeSlider(
                                          min: DiscoveryFilter.youngest
                                              .toDouble(),
                                          max:
                                              DiscoveryFilter.oldest.toDouble(),
                                          divisions: DiscoveryFilter.oldest -
                                              DiscoveryFilter.youngest,
                                          labels: RangeLabels(
                                              '${filter.minAge}',
                                              '${filter.maxAge}'),
                                          values: RangeValues(
                                              filter.minAge.toDouble(),
                                              filter.maxAge.toDouble()),
                                          onChanged: (v) => set(filter.copyWith(
                                              minAge: v.start.round(),
                                              maxAge: v.end.round())))),
                                  section(
                                      'Şehirler',
                                      MembershipPlan.basic,
                                      Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            for (final id in filter.cities)
                                              _Chip(
                                                  label:
                                                      turkishCities[id] ?? id,
                                                  selected: true,
                                                  onTap: () => set(
                                                      filter.copyWith(
                                                          cities: toggled(
                                                              filter.cities,
                                                              id)))),
                                            ActionChip(
                                                avatar: const Icon(
                                                    Icons.add_rounded,
                                                    size: 18,
                                                    color: NoxPalette.text),
                                                label: const Text('Şehir seç'),
                                                onPressed: () async {
                                                  final cities =
                                                      await showModalBottomSheet<
                                                              Set<String>>(
                                                          context: context,
                                                          isScrollControlled:
                                                              true,
                                                          useSafeArea: true,
                                                          builder: (_) =>
                                                              _CityPicker(
                                                                  chosen: filter
                                                                      .cities));
                                                  if (cities != null &&
                                                      mounted) {
                                                    set(filter.copyWith(
                                                        cities: cities));
                                                  }
                                                }),
                                          ]),
                                      note: trip == null
                                          ? null
                                          : 'Başka şehirde keşfederken kullanılmaz.'),
                                  section(
                                      'İlgi alanları',
                                      MembershipPlan.basic,
                                      chips(
                                          interestCategories.keys,
                                          (name) => name,
                                          filter.interests,
                                          (v) => set(
                                              filter.copyWith(interests: v))),
                                      note: 'Seçtiklerinden en az biri uyar.'),
                                  section(
                                      'Hareketlilik ve profil',
                                      MembershipPlan.deluxe,
                                      Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            _Chip(
                                                label: 'Son 3 günde aktif',
                                                selected: filter.activeRecently,
                                                onTap: () => set(
                                                    filter.copyWith(
                                                        activeRecently: !filter
                                                            .activeRecently))),
                                            _Chip(
                                                label: 'Fotoğrafı var',
                                                selected: filter.withPhoto,
                                                onTap: () => set(
                                                    filter.copyWith(
                                                        withPhoto: !filter
                                                            .withPhoto))),
                                          ])),
                                  section(
                                      'Ortak noktalar',
                                      MembershipPlan.deluxe,
                                      choice<int?>(
                                          const [
                                            (null, 'Fark etmez'),
                                            (3, 'En az 3'),
                                            (5, 'En az 5'),
                                            (8, 'En az 8')
                                          ],
                                          filter.minCommon,
                                          (n) => set(filter.copyWith(
                                              minCommon: () => n)))),
                                  section(
                                      'Sohbet tarzı',
                                      MembershipPlan.deluxe,
                                      chips(
                                          answers(ProfileQuestion.conversation),
                                          l.profileOption,
                                          filter.conversationStyles,
                                          (v) => set(filter.copyWith(
                                              conversationStyles: v)))),
                                  section(
                                      'Hayattan ne istiyor?',
                                      MembershipPlan.deluxe,
                                      chips(
                                          answers(ProfileQuestion.lifeGoals),
                                          l.profileOption,
                                          filter.lifeGoals,
                                          (v) => set(
                                              filter.copyWith(lifeGoals: v)))),
                                ])))))));
  }
}

/// One slider from the member's own city to the whole country, with the chosen
/// distance written large above it.
class _Distance extends StatelessWidget {
  const _Distance({required this.km, required this.onChanged});

  /// Null is no limit, the slider's far end.
  final int? km;
  final ValueChanged<int?> onChanged;

  static const _end = 1000, _step = 10;

  static String _name(int? km) => switch (km) {
        null || >= _end => 'Tüm Türkiye',
        0 => 'Aynı şehir',
        _ => '$km km'
      };

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // The slider itself reads this value aloud.
        ExcludeSemantics(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(_name(km),
                    maxLines: 1,
                    style: NoxType.display(40, color: NoxPalette.lime)))),
        Slider(
            max: _end.toDouble(),
            divisions: _end ~/ _step,
            value: (km ?? _end).clamp(0, _end).toDouble(),
            semanticFormatterCallback: (value) =>
                _name(value >= _end ? null : value.round()),
            onChanged: (value) =>
                onChanged(value >= _end ? null : value.round())),
        const ExcludeSemantics(
            child: Wrap(alignment: WrapAlignment.spaceBetween, children: [
          Text('Aynı şehir', style: TextStyle(color: NoxPalette.muted)),
          Text('Tüm Türkiye', style: TextStyle(color: NoxPalette.muted)),
        ])),
      ]);
}

/// Moves discovery to another city at once, without the page's own button.
class _TripChoice extends ConsumerStatefulWidget {
  const _TripChoice({required this.trip, required this.home});
  final Trip? trip;
  final String? home;

  @override
  ConsumerState<_TripChoice> createState() => _TripChoiceState();
}

class _TripChoiceState extends ConsumerState<_TripChoice> {
  var _busy = false;
  String? _problem;

  Future<void> _set(String? city) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await ref.read(tripRepositoryProvider).set(city);
      ref.invalidate(discoveryControllerProvider);
    } catch (error) {
      _problem = switch (error is TripFailure ? error.code : '') {
        'premiumRequired' => 'Bunun için Deluxe planı gerekiyor.',
        'sameCity' => 'Burası zaten senin şehrin.',
        'incomplete' => 'Önce profilini tamamlamalısın.',
        _ => 'Şehir değiştirilemedi. Biraz sonra yeniden dene.'
      };
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pick() async {
    final chosen = await showModalBottomSheet<Set<String>>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _CityPicker.one(
            chosen: {if (widget.trip != null) widget.trip!.city},
            except: widget.home));
    if (chosen != null && mounted) await _set(chosen.single);
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final days = trip == null
        ? 0
        : (trip.until.difference(DateTime.now()).inHours / 24).ceil();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (trip != null) ...[
        FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(turkishCities[trip.city]!,
                maxLines: 1,
                style: NoxType.display(40, color: NoxPalette.lime))),
        Text(
            days <= 1
                ? 'Bugün kendiliğinden kapanır.'
                : '$days gün sonra kendiliğinden kapanır.',
            style: const TextStyle(color: NoxPalette.muted, height: 1.4)),
        const SizedBox(height: 12),
      ],
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(
            onPressed: _busy ? null : _pick,
            child: Text(trip == null ? 'Şehir Seç' : 'Şehri Değiştir')),
        if (trip != null)
          TextButton(
              onPressed: _busy ? null : () => _set(null),
              child: const Text('Kendi Şehrime Dön')),
      ]),
      if (_problem != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
                liveRegion: true,
                child: Text(_problem!,
                    style: const TextStyle(
                        color: NoxPalette.danger, height: 1.4)))),
    ]);
  }
}

class _Chip extends StatelessWidget {
  const _Chip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
      label: Text(label),
      labelStyle: NoxType.style(600,
          size: 15, color: selected ? NoxPalette.ground : NoxPalette.text),
      selected: selected,
      onSelected: (_) => onTap());
}

class _Section extends StatelessWidget {
  const _Section(
      {required this.title,
      required this.needs,
      required this.open,
      required this.child,
      this.note});
  final String title;
  final String? note;
  final MembershipPlan needs;
  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final name = needs == MembershipPlan.basic ? 'Basic' : 'Deluxe';
    final tone = needs == MembershipPlan.basic ? NoxTone.lilac : NoxTone.lime;
    final heading = Row(children: [
      Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
      if (!open) ...[
        const SizedBox(width: 8),
        DecoratedBox(
            decoration:
                ShapeDecoration(color: tone.slab, shape: const StadiumBorder()),
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.lock_rounded, size: 14, color: tone.ink),
                  const SizedBox(width: 5),
                  Text(name,
                      style: NoxType.style(800, size: 13, color: tone.ink)),
                ]))),
      ]
    ]);
    if (!open) {
      return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Semantics(
              button: true,
              hint: '$name planında açılır',
              child: Material(
                  color: NoxPalette.card,
                  borderRadius: BorderRadius.circular(NoxRadius.card),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                      onTap: () => context.go('/premium'),
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
                          child: heading)))));
    }
    return NoxCard(
        margin: const EdgeInsets.only(bottom: 10),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          heading,
          if (note != null)
            Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(note!,
                    style:
                        const TextStyle(color: NoxPalette.muted, height: 1.4))),
          const SizedBox(height: 12),
          child,
        ]));
  }
}

class _CityPicker extends StatefulWidget {
  const _CityPicker({required this.chosen})
      : except = null,
        single = false;

  /// Answers with one city as soon as it is tapped.
  const _CityPicker.one({required this.chosen, this.except}) : single = true;
  final Set<String> chosen;
  final String? except;
  final bool single;

  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  late final _chosen = {...widget.chosen};
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final ids = (_search.trim().isEmpty
        ? turkishCities.keys.toList()
        : [for (final name in citiesMatching(_search)) cityId(name)!])
      ..remove(widget.except);
    return Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(children: [
          TextField(
              onChanged: (text) => setState(() => _search = text),
              decoration: const InputDecoration(
                  labelText: 'Şehir ara', prefixIcon: Icon(Icons.search))),
          const SizedBox(height: 8),
          Expanded(
              child: ListView.builder(
                  itemCount: ids.length,
                  itemBuilder: (_, i) => widget.single
                      ? ListTile(
                          title: Text(turkishCities[ids[i]]!),
                          selected: _chosen.contains(ids[i]),
                          onTap: () => Navigator.pop(context, {ids[i]}))
                      : CheckboxListTile(
                          title: Text(turkishCities[ids[i]]!),
                          value: _chosen.contains(ids[i]),
                          onChanged: (on) => setState(() => on == true
                              ? _chosen.add(ids[i])
                              : _chosen.remove(ids[i]))))),
          if (!widget.single) ...[
            const SizedBox(height: 8),
            SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: () => Navigator.pop(context, _chosen),
                    child: Text(_chosen.isEmpty
                        ? 'Tamam'
                        : '${_chosen.length} Şehri Seç'))),
          ],
        ]));
  }
}
