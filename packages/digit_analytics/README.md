# digit_analytics

Vendor-agnostic, offline-first queue for analytics events in the HCM field
worker app.

Events are written to a local Isar collection (`AnalyticsEvent`) first and
flushed to an analytics backend (Firebase Analytics in the app) later, once
the device is online. The queue is kept separate from the business-entity
`OpLog`, so analytics never affects the "records pending sync" count or the
sync retry/backoff logic.

## Setup

1. Add `AnalyticsEventSchema` to the app's `Isar.open` schema list.
2. Configure the singleton at startup, in every isolate that logs or flushes
   events (Isar singletons are per isolate):

   ```dart
   AnalyticsSingleton().setData(isar: isar, enabled: enableAnalytics);
   ```

   While `enabled` is `false`, `logEvent` is a no-op.

## Logging events

```dart
AnalyticsService.instance.logEvent('screen_view', {'screen_name': name});
```

- `params` are sent to the backend as-is. Never put user-identifying data
  (uuid, name, phone, email, IDs) in them.
- `userId` is stored only in the local queue for on-device debugging and is
  never forwarded to the backend.
- `logEvent` never throws: analytics failures must not break app flows.

## Flushing

The app reads `AnalyticsQueueManager.getPendingEvents()`, sends each event
to its backend, then calls `markSynced` or `markFailed`. `purgeOldEvents`
removes synced events after 1 day and permanently failed events after
30 days, so the queue doesn't grow without bound.
