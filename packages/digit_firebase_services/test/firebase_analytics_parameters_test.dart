import 'package:digit_firebase_services/digit_firebase_services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('firebaseAnalyticsParameters', () {
    test('passes strings and numbers through unchanged', () {
      expect(
        firebaseAnalyticsParameters({
          'screen_name': 'HomeRoute',
          'count': 3,
          'ratio': 0.5,
        }),
        {'screen_name': 'HomeRoute', 'count': 3, 'ratio': 0.5},
      );
    });

    test('joins lists with commas', () {
      expect(
        firebaseAnalyticsParameters({
          'entity_types': ['HouseholdModel', 'IndividualModel'],
        }),
        {'entity_types': 'HouseholdModel,IndividualModel'},
      );
    });

    test('stringifies booleans and drops nulls', () {
      expect(
        firebaseAnalyticsParameters({'is_edit': true, 'missing': null}),
        {'is_edit': 'true'},
      );
    });

    test('truncates values to the Firebase length limit', () {
      final result = firebaseAnalyticsParameters({'long': 'a' * 150});

      expect(
        (result['long'] as String).length,
        firebaseAnalyticsMaxValueLength,
      );
    });

    test('keeps at most the Firebase parameter limit', () {
      final params = {for (var i = 0; i < 30; i++) 'p$i': i};

      expect(
        firebaseAnalyticsParameters(params).length,
        firebaseAnalyticsMaxParameters,
      );
    });
  });
}
