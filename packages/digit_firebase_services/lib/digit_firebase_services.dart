library digit_firebase_services;

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

export './crash_button.dart';

/// Combined init, matching the hosted digit_firebase_services 0.0.1 API that
/// the app's constants.dart calls. The local package only had the split
/// initializeFirebaseCore/initializeCrashlytics functions, so builds with
/// melos path-overrides failed with "Method not found: 'initialize'".
Future initialize({
  required FirebaseOptions options,
  ValueChanged<String>? onErrorMessage,
}) async {
  await Firebase.initializeApp(options: options);

  FlutterError.onError = (errorDetails) {
    onErrorMessage?.call(
      'Diagnostic node: '
      '${errorDetails.summary.name.toString()}',
    );
    FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    onErrorMessage?.call(error.toString());
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
}

Future initializeFirebaseCore({
  required FirebaseOptions options,
}) async {
  await Firebase.initializeApp(options: options);
}

/// Whether Firebase has been initialised in the current isolate. Analytics
/// calls made before this throw `[core/no-app]`.
bool isFirebaseInitialized() => Firebase.apps.isNotEmpty;

/// Turns Firebase Analytics collection on or off. The setting is persisted
/// by the native SDK and overrides the
/// `firebase_analytics_collection_enabled` manifest default.
Future initializeAnalytics({
  required bool enabled,
}) async {
  await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(enabled);
}

/// Thin wrapper over `FirebaseAnalytics.instance.logEvent`, kept here so
/// callers don't need a direct dependency on `firebase_analytics`.
/// [parameters] are coerced with [firebaseAnalyticsParameters] first.
Future logFirebaseAnalyticsEvent({
  required String name,
  required Map<String, dynamic> parameters,
}) async {
  await FirebaseAnalytics.instance.logEvent(
    name: name,
    parameters: firebaseAnalyticsParameters(parameters),
  );
}

/// Firebase Analytics limits: at most 25 parameters per event, and each
/// value must be a `String` (up to 100 characters) or a `num`.
const firebaseAnalyticsMaxParameters = 25;
const firebaseAnalyticsMaxValueLength = 100;

/// Coerces [parameters] into values Firebase Analytics accepts: `num` and
/// `String` values pass through (strings truncated to 100 characters),
/// iterables are joined with commas, other values use `toString()`, and
/// `null` values are dropped. Keeps at most 25 parameters.
Map<String, Object> firebaseAnalyticsParameters(
  Map<String, dynamic> parameters,
) {
  final result = <String, Object>{};
  for (final entry in parameters.entries) {
    if (result.length >= firebaseAnalyticsMaxParameters) break;

    final value = entry.value;
    if (value == null) continue;

    if (value is num) {
      result[entry.key] = value;
      continue;
    }

    final text = value is Iterable ? value.join(',') : value.toString();
    result[entry.key] = text.length > firebaseAnalyticsMaxValueLength
        ? text.substring(0, firebaseAnalyticsMaxValueLength)
        : text;
  }
  return result;
}

Future initializeCrashlytics({
  ValueChanged<String>? onErrorMessage,
}) async {
  FlutterError.onError = (errorDetails) {
    onErrorMessage?.call(
      'Diagnostic node: '
      '${errorDetails.summary.name.toString()}',
    );
    FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    onErrorMessage?.call(error.toString());
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
}
