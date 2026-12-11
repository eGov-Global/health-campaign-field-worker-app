import 'dart:async';

import 'package:digit_analytics/digit_analytics.dart';
import 'package:flutter/material.dart';

import '../../blocs/flow_crud_bloc.dart';
import '../../utils/interpolation.dart';
import '../../utils/utils.dart';
import '../action_config.dart';
import 'action_executor.dart';

/// Queues one analytics event. Matches [AnalyticsService.logEvent].
typedef AnalyticsEventLogger = Future<void> Function(
  String name,
  Map<String, dynamic> params,
);

/// Records an analytics event declared in a flow config.
///
/// ```json
/// {
///   "actionType": "LOG_ANALYTICS_EVENT",
///   "properties": {
///     "name": "bednet_delivery_submitted",
///     "params": [
///       { "key": "delivery_comment",
///         "value": "{{formData.DeliveryDetails.deliveryComment}}" },
///       { "key": "flow", "value": "DELIVERY" }
///     ]
///   }
/// }
/// ```
///
/// - `name`: lowercase snake_case, starts with a letter, at most 40
///   characters. Firebase's reserved names and prefixes, and the names the
///   app already logs, are refused.
/// - `params`: optional `{key, value}` list. A value is a literal or a single
///   `{{template}}`, resolved when the action runs. A param is dropped when
///   its value is empty or unresolved, or when its key or template looks like
///   personal data.
/// - `page_name` (the current flow page) is added to every event.
///
/// The event is queued on the device and uploaded by the app's analytics
/// sync, which also adds `occurred_at`; nothing is recorded while analytics
/// is disabled. This action never fails or stops the chain: an invalid event
/// is skipped with a debug warning and [contextData] is returned unchanged.
class AnalyticsEventExecutor extends ActionExecutor {
  AnalyticsEventExecutor({AnalyticsEventLogger? logEvent})
      : _logEvent = logEvent ?? AnalyticsService.instance.logEvent;

  final AnalyticsEventLogger _logEvent;

  static const String actionType = 'LOG_ANALYTICS_EVENT';

  /// Firebase's limit for event names and parameter names.
  static const int maxNameLength = 40;

  /// Firebase allows 25 params; `page_name` and `occurred_at` are added by
  /// the app.
  static const int maxConfigParams = 23;

  /// Firebase's limit for string parameter values.
  static const int maxValueLength = 100;

  static const String pageNameParam = 'page_name';

  /// Added by the app's analytics sync when the event is uploaded.
  static const String occurredAtParam = 'occurred_at';

  static const List<String> reservedPrefixes = ['firebase_', 'google_', 'ga_'];

  /// Firebase's reserved event names, plus the events the app logs itself.
  static const Set<String> reservedEventNames = {
    // Firebase reserved names (FirebaseAnalytics.Event).
    'ad_activeview',
    'ad_click',
    'ad_exposure',
    'ad_query',
    'ad_reward',
    'adunit_exposure',
    'app_background',
    'app_clear_data',
    'app_exception',
    'app_remove',
    'app_store_refund',
    'app_store_subscription_cancel',
    'app_store_subscription_convert',
    'app_store_subscription_renew',
    'app_uninstall',
    'app_update',
    'app_upgrade',
    'dynamic_link_app_open',
    'dynamic_link_app_update',
    'dynamic_link_first_open',
    'error',
    'first_open',
    'first_visit',
    'in_app_purchase',
    'notification_dismiss',
    'notification_foreground',
    'notification_open',
    'notification_receive',
    'os_update',
    'session_start',
    'session_start_with_rollout',
    'user_engagement',
    // Logged by the app (auth bloc, navigator observer, FlowCrudBloc).
    'login',
    'logout',
    'screen_view',
    'registration_complete',
  };

  /// Whole words in a param key or template path that mark the param as
  /// personal data, e.g. `name` in `{{item.name.givenName}}`.
  static const Set<String> _personalWords = {
    'name',
    'names',
    'username',
    'phone',
    'mobile',
    'contact',
    'email',
    'address',
    'birth',
    'dob',
    'uuid',
    'identifier',
    'identifiers',
    'latitude',
    'longitude',
    'lat',
    'lng',
  };

  /// Identifiers of a person or household, matched anywhere in a param key
  /// or template path once case and separators are removed.
  static const Set<String> _personalPhrases = {
    'clientreferenceid',
    'individualid',
    'beneficiaryid',
  };

  static final RegExp _namePattern = RegExp(r'^[a-z][a-z0-9_]*$');

  @override
  bool canHandle(String actionType) =>
      actionType == AnalyticsEventExecutor.actionType;

  @override
  Future<Map<String, dynamic>> execute(
    ActionConfig action,
    BuildContext context,
    Map<String, dynamic> contextData,
  ) async {
    try {
      final name = action.properties['name'];
      final nameError = eventNameError(name);
      if (nameError != null) {
        _warn('event skipped: $nameError');
        return contextData;
      }

      final screenKey = _screenKey(context, contextData);
      final params = buildParams(
        action.properties['params'],
        _resolver(context, contextData, screenKey),
        pageName: screenKey,
        warn: _warn,
      );

      unawaited(
        _logEvent(name as String, params).catchError((Object error) {
          _warn('could not queue "$name": $error');
        }),
      );
    } catch (error) {
      _warn('event skipped after an error: $error');
    }
    return contextData;
  }

  /// Why [name] can't be used as an event name, or null if it can.
  @visibleForTesting
  static String? eventNameError(Object? name) {
    final error = _identifierError(name, 'name');
    if (error != null) return error;
    name as String;
    if (reservedEventNames.contains(name)) {
      return '"$name" is reserved or already logged by the app';
    }
    if (name.endsWith('_complete')) {
      return '"$name": names ending in "_complete" are logged automatically '
          'when records are saved';
    }
    return null;
  }

  /// Why [key] can't be used as a param key, or null if it can.
  @visibleForTesting
  static String? paramKeyError(Object? key) {
    final error = _identifierError(key, 'key');
    if (error != null) return error;
    if (key == pageNameParam || key == occurredAtParam) {
      return '"$key" is added automatically';
    }
    return null;
  }

  static String? _identifierError(Object? value, String label) {
    if (value is! String || value.isEmpty) return '$label is missing';
    if (value.length > maxNameLength) {
      return '"$value" is longer than $maxNameLength characters';
    }
    if (!_namePattern.hasMatch(value)) {
      return '"$value" must be lowercase snake_case starting with a letter';
    }
    for (final prefix in reservedPrefixes) {
      if (value.startsWith(prefix)) {
        return '"$value": the prefix "$prefix" is reserved';
      }
    }
    return null;
  }

  /// Whether the param [key] or its template [rawValue] points at personal
  /// data. Literal values are written by the config author and not checked.
  @visibleForTesting
  static bool looksPersonal(String key, Object? rawValue) {
    final texts = [
      key,
      if (rawValue is String && rawValue.contains('{{')) rawValue,
    ];
    for (final text in texts) {
      if (_words(text).any(_personalWords.contains)) return true;
      final squashed = text.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
      if (_personalPhrases.any(squashed.contains)) return true;
    }
    return false;
  }

  /// Splits snake_case, camelCase and template paths into lowercase words.
  static Iterable<String> _words(String text) => text
      .replaceAllMapped(
        RegExp('([a-z0-9])([A-Z])'),
        (match) => '${match[1]} ${match[2]}',
      )
      .toLowerCase()
      .split(RegExp('[^a-z0-9]+'))
      .where((word) => word.isNotEmpty);

  /// Converts a resolved value into a Firebase param value (String or num),
  /// or null when the param should be dropped.
  @visibleForTesting
  static Object? toParamValue(Object? value) {
    if (value == null) return null;
    if (value is num) return value.isFinite ? value : null;
    if (value is bool) return value.toString();
    if (value is DateTime) return value.toIso8601String();
    if (value is String) {
      final text = value.trim();
      if (text.isEmpty || text == 'null' || _isTemplate(text)) return null;
      return text.length > maxValueLength
          ? text.substring(0, maxValueLength)
          : text;
    }
    if (value is Iterable) {
      final parts = <String>[];
      for (final item in value) {
        if (item is! String && item is! num && item is! bool) return null;
        final part = toParamValue(item);
        if (part != null) parts.add(part.toString());
      }
      return parts.isEmpty ? null : toParamValue(parts.join(','));
    }
    // Maps, entities and other objects are never sent.
    return null;
  }

  /// Builds the event params from the config's `params` list. [resolve]
  /// turns a raw config value into its runtime value.
  @visibleForTesting
  static Map<String, Object> buildParams(
    Object? entries,
    Object? Function(Object? rawValue) resolve, {
    String? pageName,
    void Function(String message)? warn,
  }) {
    final params = <String, Object>{};
    if (entries is List) {
      for (final entry in entries) {
        if (entry is! Map) {
          warn?.call('param skipped: each param must be a {key, value} pair');
          continue;
        }
        final key = entry['key'];
        final rawValue = entry['value'];
        final keyError = paramKeyError(key);
        if (keyError != null) {
          warn?.call('param skipped: $keyError');
          continue;
        }
        key as String;
        if (params.containsKey(key)) {
          warn?.call('param "$key" skipped: the key is used twice');
          continue;
        }
        if (looksPersonal(key, rawValue)) {
          warn?.call('param "$key" skipped: it may hold personal data');
          continue;
        }
        final value = toParamValue(resolve(rawValue));
        if (value == null) continue;
        if (params.length >= maxConfigParams) {
          warn?.call('param "$key" skipped: at most $maxConfigParams params');
          continue;
        }
        params[key] = value;
      }
    } else if (entries != null) {
      warn?.call('params skipped: params must be a list of {key, value} pairs');
    }

    final page = toParamValue(pageName);
    if (page != null) params[pageNameParam] = page;
    return params;
  }

  static bool _isTemplate(String text) =>
      text.contains('{{') && text.contains('}}');

  static String? _screenKey(
    BuildContext context,
    Map<String, dynamic> contextData,
  ) {
    String? screenKey;
    try {
      screenKey = getEffectiveScreenKey(context, contextData);
    } catch (_) {
      // A deactivated context has no route; fall back to contextData.
    }
    screenKey ??= contextData['_compositeKey']?.toString();
    return screenKey?.split('::').first;
  }

  /// Resolves `{{...}}` values against the chain's contextData and the
  /// current page's state (widgetData, formData, first stateWrapper item).
  static Object? Function(Object?) _resolver(
    BuildContext context,
    Map<String, dynamic> contextData,
    String? screenKey,
  ) {
    FlowCrudState? state;
    try {
      final compositeKey =
          getEffectiveCompositeKey(context, contextData) ?? screenKey;
      if (compositeKey != null) state = FlowCrudStateRegistry().get(compositeKey);
    } catch (_) {
      state = null;
    }

    final stateWrapper = state?.stateWrapper;
    final firstItem = (stateWrapper != null && stateWrapper.isNotEmpty)
        ? stateWrapper.first
        : null;
    final widgetData = state?.widgetData;

    // A 'formData' key makes resolveValueRaw read the item., widgetData. and
    // formData. prefixes from their own maps.
    final source = <String, dynamic>{
      ...contextData,
      'formData': contextData['formData'] ?? state?.formData ?? const {},
      if (!contextData.containsKey('item') && firstItem != null)
        'item': firstItem,
      if (!contextData.containsKey('widgetData') && widgetData != null)
        'widgetData': widgetData,
    };
    final sources = <Object>[source, if (firstItem != null) firstItem];

    return (rawValue) {
      if (rawValue is! String || !rawValue.contains('{{')) return rawValue;
      for (final data in sources) {
        final value = resolveValueRaw(
          rawValue,
          data,
          widgetData: widgetData,
          screenKey: screenKey,
        );
        final unresolved = value == null ||
            (value is String && (value.isEmpty || _isTemplate(value)));
        if (!unresolved) return value;
      }
      return null;
    };
  }

  static void _warn(String message) {
    debugPrint('$actionType: $message');
  }
}
