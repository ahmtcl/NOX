import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/nox_theme.dart';

/// Page body on the night ground, inside the safe area.
class NoxBackdrop extends StatelessWidget {
  const NoxBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
      color: NoxPalette.ground,
      child: SafeArea(child: SizedBox.expand(child: child)));
}

class NoxCard extends StatelessWidget {
  const NoxCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(20),
      this.margin = EdgeInsets.zero});
  final Widget child;
  final EdgeInsets padding, margin;

  @override
  Widget build(BuildContext context) => Padding(
      padding: margin,
      child: Material(
          color: NoxPalette.card,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(NoxRadius.card),
          child: Padding(padding: padding, child: child)));
}

/// A page title. It is large to begin with, so it stops growing before a long
/// word would have to break.
class NoxTitle extends StatelessWidget {
  const NoxTitle(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Text(text,
          style: style ?? Theme.of(context).textTheme.headlineLarge));
}

/// A coloured area. Everything inside takes the tone's ink.
class NoxSlab extends StatelessWidget {
  const NoxSlab(
      {super.key,
      required this.tone,
      required this.child,
      this.padding = const EdgeInsets.all(20),
      this.radius = const BorderRadius.all(Radius.circular(NoxRadius.card)),
      this.onTap});
  final NoxTone tone;
  final Widget child;
  final EdgeInsets padding;
  final BorderRadius radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = NoxTheme.on(tone);
    return Theme(
        data: theme,
        child: Material(
            color: tone.slab,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            textStyle: theme.textTheme.bodyMedium,
            child: InkWell(
                onTap: onTap, child: Padding(padding: padding, child: child))));
  }
}

/// Full-width slabs lying on top of each other, each one's rounded top edge
/// covering the one before.
class NoxStack extends StatelessWidget {
  const NoxStack({super.key, required this.slabs});
  final List<(NoxTone, Widget)> slabs;
  static const _radius = BorderRadius.vertical(top: Radius.circular(34));

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (index, (tone, child)) in slabs.indexed)
          ColoredBox(
              color: index == 0 ? NoxPalette.ground : slabs[index - 1].$1.slab,
              child: NoxSlab(
                  tone: tone,
                  radius: _radius,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: child)),
        if (slabs.isNotEmpty)
          ColoredBox(
              color: slabs.last.$1.slab,
              child: Container(
                  height: 34,
                  decoration: const BoxDecoration(
                      color: NoxPalette.ground, borderRadius: _radius))),
      ]);
}

/// Rows of one card separated by hairlines, as in the profile menu.
class NoxMenu extends StatelessWidget {
  const NoxMenu({super.key, required this.items});
  final List<(IconData, String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => NoxCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (final (index, (icon, title, onTap)) in items.indexed) ...[
          if (index > 0) const Divider(indent: 58),
          ListTile(
              minTileHeight: 62,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(icon, size: 24, color: NoxPalette.text),
              title:
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
              trailing: const Icon(Icons.arrow_forward_rounded,
                  size: 20, color: NoxPalette.muted),
              onTap: onTap),
        ]
      ]));
}

class NoxTag extends StatelessWidget {
  const NoxTag(this.label, {super.key, this.shared = false});
  final String label;

  /// Marks an answer both people gave.
  final bool shared;

  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: ShapeDecoration(
          color: shared ? NoxPalette.lime : NoxPalette.raised,
          shape: const StadiumBorder()),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(label,
              style: NoxType.style(600,
                  size: 14,
                  color: shared ? NoxPalette.ground : NoxPalette.text))));
}

class NoxTags extends StatelessWidget {
  const NoxTags(this.labels, {super.key, this.shared = const {}});
  final Iterable<String> labels;
  final Set<String> shared;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final label in labels)
          NoxTag(label, shared: shared.contains(label))
      ]);
}

/// A coloured circle around an icon; the shared accent for states and headers.
class NoxIconDisc extends StatelessWidget {
  const NoxIconDisc(this.icon,
      {super.key, this.size = 72, this.tone = NoxTone.lilac});
  final IconData icon;
  final double size;
  final NoxTone tone;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: tone.slab, shape: BoxShape.circle),
          child: Icon(icon, size: size * .45, color: tone.ink)));
}

/// Empty, error and finished states all share this layout.
class NoxStatus extends StatelessWidget {
  const NoxStatus(
      {super.key,
      required this.icon,
      required this.title,
      this.body,
      this.actionLabel,
      this.onAction,
      this.primary = false});
  final IconData icon;
  final String title;
  final String? body, actionLabel;
  final VoidCallback? onAction;

  /// Filled for the next step, quiet for a retry.
  final bool primary;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NoxIconDisc(icon),
            const SizedBox(height: 22),
            SizedBox(
                width: double.infinity,
                child: Text(title,
                    style: Theme.of(context).textTheme.headlineMedium)),
            if (body != null) ...[
              const SizedBox(height: 12),
              Text(body!,
                  style: const TextStyle(
                      color: NoxPalette.muted, fontSize: 16, height: 1.4)),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 24),
              primary
                  ? FilledButton(onPressed: onAction, child: Text(actionLabel!))
                  : OutlinedButton(
                      onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]));
}

/// Where a pair is on the way to the reveal.
class NoxSteps extends StatelessWidget {
  const NoxSteps(
      {super.key,
      required this.done,
      required this.total,
      this.color = NoxPalette.lime});
  final int done, total;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
          child: Row(children: [
        for (var i = 0; i < total; i++)
          Expanded(
              child: Container(
                  height: 8,
                  margin: EdgeInsets.only(right: i == total - 1 ? 0 : 5),
                  decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: i < done ? color : color.withValues(alpha: .24)))),
      ]));
}

/// A way back that also works when the page was opened without one below it.
class NoxBack extends StatelessWidget {
  const NoxBack({super.key});

  @override
  Widget build(BuildContext context) => BackButton(
      onPressed: () =>
          context.canPop() ? context.pop() : context.go('/matches'));
}
