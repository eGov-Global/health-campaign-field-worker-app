import 'package:digit_analytics/digit_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AnalyticsService', () {
    test('logEvent is a no-op while analytics is not configured', () async {
      expect(AnalyticsSingleton().enabled, isFalse);
      expect(AnalyticsSingleton().queueManager, isNull);

      await expectLater(
        AnalyticsService.instance.logEvent('screen_view', const {
          'screen_name': 'HomeRoute',
        }),
        completes,
      );
    });
  });
}
