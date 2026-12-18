# HabitSquares

SwiftUI iOS habit tracking with Core Data, Apple Reminders, WidgetKit, and StoreKit 2. Authoritative checkout: `/Users/John/Developer/Habit Tracker`. Open `habitSqaures.xcodeproj`, shared scheme **Habit Tracker**.

Requires an Xcode SDK and simulator supporting iOS 26.1 or newer. No third-party dependencies or runtime environment variables are required. Choose a simulator from `xcrun simctl list devices available`, then run:

```sh
xcodebuild -project habitSqaures.xcodeproj -scheme 'Habit Tracker' -destination 'platform=iOS Simulator,id=SIMULATOR_UUID' -only-testing:habitSqauresTests test CODE_SIGNING_ALLOWED=NO
```

Real EventKit accounts, StoreKit purchases, migration and WidgetKit scheduling require device validation. See [audit follow-up](Docs/Audit-Follow-up.md). Keep signing credentials outside the repository.
