import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../firebase/firebase_emulator_configuration.dart';
import '../widgets/broken_view.dart';

typedef SendReport = Future<void> Function(String what, StackTrace? stack,
    {required bool fatal});

/// Tells us about errors nobody expected. Reports never carry what a member
/// wrote or who they are: an error's own text can quote a message, an address
/// or a photo link, so only [describe] decides what leaves the phone.
class CrashReports extends ProviderObserver {
  CrashReports(this._send);
  final SendReport _send;
  final _sent = <String>{};

  /// Only the app people install reports; a development build stays silent.
  static bool get enabled =>
      kReleaseMode && !FirebaseEmulatorConfiguration.enabled;

  /// Call after Firebase has started.
  static Future<CrashReports?> start() async {
    if (!enabled) return null;
    ErrorWidget.builder = (_) => const BrokenView();
    if (Firebase.apps.isEmpty) return null;
    final crashlytics = FirebaseCrashlytics.instance;
    final reports = CrashReports((what, stack, {required fatal}) =>
        crashlytics.recordError(what, stack, fatal: fatal, printDetails: false))
      ..listen();
    try {
      await crashlytics.setCrashlyticsCollectionEnabled(true);
    } catch (_) {
      // The app matters more than its reports.
    }
    return reports;
  }

  void listen() {
    final show = FlutterError.onError;
    FlutterError.onError = (details) {
      show?.call(details);
      if (!details.silent) report(details.exception, details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      report(error, stack);
      return true;
    };
  }

  /// A page that shows "could not be loaded" may hide a mistake of ours.
  @override
  void providerDidFail(ProviderBase<Object?> provider, Object error,
      StackTrace stackTrace, ProviderContainer container) {
    if (error is Error || error is FirebaseException) {
      report(error, stackTrace, fatal: false);
    }
  }

  void report(Object error, StackTrace? stack, {bool fatal = true}) {
    if (expected(error)) return;
    final what = describe(error);
    // A broken screen fails again on every frame; once is enough.
    final place = '$stack'.split('\n').take(3).join('\n');
    if (_sent.length >= 50 || !_sent.add('$what\n$place')) return;
    unawaited(_send(what, stack, fatal: fatal).catchError((Object _) {}));
  }

  /// Being offline is not a defect.
  static bool expected(Object error) => switch (error) {
        SocketException() ||
        HttpException() ||
        HandshakeException() ||
        TimeoutException() ||
        NetworkImageLoadException() =>
          true,
        FirebaseException(:final code) => const {
            'unavailable',
            'deadline-exceeded',
            'network-request-failed',
            'retry-limit-exceeded',
            'cancelled',
            'canceled',
          }.contains(code.replaceAll('\u0131', 'i')),
        _ => false,
      };

  static String describe(Object error) => switch (error) {
        FirebaseException(:final plugin, :final code) => '$plugin/$code',
        PlatformException(:final code) => 'PlatformException($code)',
        // Written by Flutter or by us, without anything a member typed.
        FlutterError() => _line(error.message),
        TypeError() || StateError() || UnimplementedError() => _line('$error'),
        // Everything else may quote the value that caused it.
        _ => '${error.runtimeType}',
      };

  static String _line(String text) {
    final line = text.trimLeft().split('\n').first;
    return line.length <= 200 ? line : line.substring(0, 200);
  }
}
