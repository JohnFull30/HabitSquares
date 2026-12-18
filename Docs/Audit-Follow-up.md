# Audit follow-up — December 18, 2026

Implemented locally:

- Preserve original recurrence rules, end dates and due components on unrelated reminder edits. Added Never recurrence and regression tests.
- Check entitlements independently of product loading, wait before showing habit limits, and remove routine purchase and habit-name logging.
- Publish widget index, per-habit data and aggregate as one atomic JSON document, with legacy cache reading. Added membership replacement coverage.
- Use 30/60-day widget history, schedule a midnight entry clearing stale status, and refresh app state on day/time changes.
- Register widget URLs and resolve selected habits safely. Add date/status accessibility descriptions and named required toggles.
- Add an in-app privacy policy, accurate backup/sync wording, targeted ignore rules, development instructions and simulator CI.

Validation on December 18: removed an 8.3 GB regenerable RoutePlanner DerivedData cache to resolve the full disk. Simulator build passed. All 32 unit tests passed after granting Reminders access on the dedicated test simulator. Six UI checks passed in the full run; the list-creation flow initially failed without Reminders permission and passed on a focused rerun after permission was granted. All seven UI checks have therefore passed across these runs. Corrected the new schedule test to compare EventKit-normalized stored components before and after editing. Swift syntax, plist/project checks and `git diff --check` passed. GitHub CI and real-device/release validation remain pending.

Remaining:

1. Complete real-device recurrence/account reconciliation checks. Local simulator build and automated tests now pass.
2. Decide mixed-schedule and early/late completion semantics before changing historical behavior.
3. Test widgets while app stays closed across midnight, DST, time-zone changes and restart. New EventKit data still depends on app execution; refresh timing is controlled by iOS.
4. Validate migration/backup restoration and design a data-preserving persistent-store recovery flow. Existing load-error handling remains insufficient.
5. Decide final Pro offer. Existing three-free-habits / Founder Lifetime offer remains. The proposed $9.99 advanced-feature offer needs product configuration and new feature work.
6. Test production purchases, restoration, pending/refunds/offline behavior. Publish matching privacy-policy metadata and complete device accessibility review.
7. Review existing uncommitted work together with these changes before committing. Decide private repository ownership/visibility and configure GitHub branch protections. No remote settings were changed.
8. Verify App Store Connect submission state; historical TestFlight notes do not establish current approval.

No backend is required for the current local architecture. CI runner/toolchain compatibility must be verified by an actual GitHub run. Cross-device app synchronization is separate future work.
