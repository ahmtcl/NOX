import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import 'packs.dart';

/// The NOX name in the discovery header. While the member's own boost runs it
/// becomes a lit badge whose letters jump in turn; a tap shows the time left.
class BoostMark extends StatefulWidget {
  const BoostMark({super.key, required this.until, required this.color});
  final DateTime? until;
  final Color color;

  @override
  State<BoostMark> createState() => _BoostMarkState();
}

class _BoostMarkState extends State<BoostMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _jump;
  Timer? _again, _end;
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _jump = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1300));
    _follow();
  }

  @override
  void didUpdateWidget(BoostMark old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _follow();
  }

  void _follow() {
    _again?.cancel();
    _end?.cancel();
    final left = widget.until?.difference(DateTime.now()) ?? Duration.zero;
    _on = left > Duration.zero;
    if (!_on) return;
    _jump.forward(from: 0);
    _again = Timer.periodic(
        const Duration(milliseconds: 2200), (_) => _jump.forward(from: 0));
    _end = Timer(left, () => setState(_follow));
  }

  @override
  void dispose() {
    _again?.cancel();
    _end?.cancel();
    _jump.dispose();
    super.dispose();
  }

  /// 0 at rest, 1 at the top; each part starts a little after the last.
  double _lift(int part) {
    final t = ((_jump.value - part * .14) / .5).clamp(0.0, 1.0);
    return math.sin(t * math.pi);
  }

  @override
  Widget build(BuildContext context) {
    TextStyle style(Color color) =>
        NoxType.style(900, width: 125, size: 22, color: color);
    if (!_on) return Text('NOX', style: style(widget.color));
    final dark =
        ThemeData.estimateBrightnessForColor(widget.color) == Brightness.dark;
    final ink = dark ? Colors.white : NoxPalette.ground;
    final glow = dark ? NoxPalette.lime : NoxTone.tomato.slab;
    final still = MediaQuery.disableAnimationsOf(context);
    Widget part(int i, Widget Function(double lift) child) => AnimatedBuilder(
        animation: _jump,
        builder: (_, __) {
          final lift = still ? 0.0 : _lift(i);
          return Transform.translate(
              offset: Offset(0, -6 * lift),
              child:
                  Transform.scale(scale: 1 + .18 * lift, child: child(lift)));
        });
    return Semantics(
        button: true,
        label: AppLocalizations.of(context).discoveryBoostOn,
        excludeSemantics: true,
        onTap: () => showBoostSheet(context),
        child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showBoostSheet(context),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: DecoratedBox(
                        decoration: ShapeDecoration(
                            color: widget.color, shape: const StadiumBorder()),
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 7, 14, 7),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              part(
                                  0,
                                  (_) => Icon(Icons.bolt_rounded,
                                      size: 22, color: glow)),
                              const SizedBox(width: 2),
                              for (final (i, letter)
                                  in const ['N', 'O', 'X'].indexed)
                                part(
                                    i + 1,
                                    (lift) => Text(letter,
                                        style: style(
                                            Color.lerp(ink, glow, lift)!))),
                            ])))))));
  }
}
