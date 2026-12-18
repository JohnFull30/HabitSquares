# HabitSquares — TestFlight status

November 9, 2026. The owner chose **Start the free habit-tracking beta first**. Version **1.0 (1)** was uploaded to the personal John Fuller team and Apple completed processing. App Store Connect now reports **Testing**, assigned to **HabitSquares Internal**. External build **1.0 (2)** has also been uploaded and is **Waiting for Review** for the owner's requested external tester. No public App Store submission or publication was performed.

## Initial internal candidate (build 1)

- App Store Connect app: **HabitSquares: Habit Builder**, Apple ID **6832772417**; verified in the **John Fuller** personal account.
- Bundle: **PullerLabs.Habit-Tracker**. Widget: **PullerLabs.Habit-Tracker.Habit-Tracker-Widget**.
- Signing team: **John Fuller / CRF77UR32V**. App Group: **group.pullerlabs.habitsquares**.
- Version **1.0**, build **1**, now **Testing** in App Store Connect. Upload completed at 8:22 PM Eastern on November 9; the UI displays an 8:23 PM upload time. The build expires in 90 days.
- Release archive and App Store Connect **export** succeeded. Xcode automatic provisioning resolved the missing App Store distribution profiles. App and widget distribution signatures verify locally, include `beta-reports-active`, and have `get-task-allow=false`.
- Both privacy manifests are bundled. Source functionality is unchanged from the tested Phase 2 fixes. The only additional project change declares `ITSAppUsesNonExemptEncryption=false` in the active app Info.plist: source/dependency inspection found only Apple-platform encryption, no custom or non-exempt encryption implementation. [Apple's declaration guidance](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption).
- Earlier Phase 2 validation passed all 17 regression methods and the UI suite. The final metadata-only change was checked through a fresh signed Release archive and distribution export; functional tests were not repeated for this Boolean plist declaration.

## Physical-device preservation check

With the owner's explicit approval, the running app was gracefully closed, its complete app container and App Group were backed up outside the repository, and the development-signed Release app was installed **in place** on John's iPhone 17 Pro. No uninstall or reset command was issued. The app launched successfully and remained running. It was closed briefly to obtain a consistent post-launch copy for comparison, then reopened.

A recovered standalone SQLite backup passed `PRAGMA integrity_check`. Logical before/after comparison of every original row showed:

| Data | Before | After | Missing rows | Changed rows |
|---|---:|---:|---:|---:|
| Habits | 3 | 3 | 0 | 0 |
| Habit completions | 1,148 | 1,148 | 0 | 0 |
| Reminder links | 2 | 2 | 0 | 0 |

The persistent-store UUID is unchanged. The original model, store initializer/location, bundle IDs, team, App Group and StoreKit product IDs are unchanged. This verifies upgrade/launch data preservation; it does not replace hands-on recurrence, permission, midnight/widget, purchase or keyboard/sheet testing.

Private backup location (not committed):
`/Users/John/Library/Application Support/HabitSquares Release Backups/pre-testflight-20261109-201314/`

The backup includes original/quiescent app containers, original App Group data, `VerifiedHabitModel.sqlite`, checksums and a post-upgrade comparison. Do not delete or overwrite it during beta preparation.

## Saved artifacts

Archive, available to Xcode Organizer:
`/Users/John/Library/Developer/Xcode/Archives/2026-11-09/HabitSquares-TestFlight-1.0-1.xcarchive`

Distribution IPA and export evidence:
`/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-1-20261109/habitSqaures.ipa`

Locally exported IPA SHA-256 (the upload reused the same archive with internal-only distribution enabled):
`cdb4b42041bbf00b283c035adde0a44a0363378c577182c8019574fd09a2b7a9`

Build/export/device logs are under `/tmp/habitsquares-testflight-ready/` and may be cleaned by macOS. No private data backup, signing private key, credential or IPA is stored in Git.

## TestFlight access and remaining scope

- Build **1.0 (1)** is **Testing**, assigned to **HabitSquares Internal**. The group was created with automatic distribution **disabled**, so future builds require deliberate assignment.
- The internal group contains only the owner's existing App Store Connect account. The separately requested external tester is handled in the external group described below. Open the TestFlight invitation on the iPhone using the same Apple Account, then accept and install HabitSquares. Keep the existing app installed; do not delete or reset it.
- Upload options set `testFlightInternalTestingOnly=true`. This build cannot be used for external TestFlight testing or public App Store distribution. A later build is needed for those purposes. No App Store version was submitted for public review and no public release was triggered.
- Pro/tips setup is deferred at the owner's request. The App Store Connect purchase catalog remains empty and unchanged; local .storekit products do not populate it. The beta retains the existing free limit of three habits. Existing habits are retained; purchase testing is not available yet.
- Apple server-side package analysis, upload and processing succeeded for the installed Xcode 27.2 toolchain. No additional encryption questionnaire blocked internal testing.
- Hands-on testing of recurring reminders, revoked permissions, midnight/widget scheduling and original keyboard/sheet rectangle diagnostics remains part of the beta. Data-protection regression tests and the in-place device launch/history check passed.

[Internal testing group](https://appstoreconnect.apple.com/teams/c99052d5-6cb9-4270-b7d5-92fb219e07a0/apps/6832772417/testflight/groups/69db7478-cc5c-4d1e-9fd6-96f366061712)

[Build 1](https://appstoreconnect.apple.com/teams/c99052d5-6cb9-4270-b7d5-92fb219e07a0/apps/6832772417/testflight/ios/38b41620-c4bd-4d4f-b9f3-9dccc1999256)

Upload log: `/tmp/habitsquares-testflight-ready/upload.log`. Persistent upload receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-1-20261109/Upload-Receipt.txt`.

## External tester and build 2

At the owner's request, one external tester was added to **HabitSquares External** by email. No App Store Connect user account, administrative role or public invitation link was created for that person. Contact addresses and the review phone number are stored only in App Store Connect, not in this repository.

Build 1 was intentionally restricted to internal TestFlight testing. A fresh Release archive of the same functional source was built as **1.0 (2)** with external eligibility enabled, uploaded successfully, and processed by Apple. The app and widget shipping build numbers in the project now both read **2** for Debug and Release. Bundle IDs, developer team, App Group, Core Data model and persistent store initialization are unchanged. No new personal-device installation or data modification was needed for this metadata-only build increment.

The external group has build **1.0 (2)** assigned. Its observed status is **Waiting for Review** after successful submission to **Beta App Review**. Automatic tester notification is enabled. The tester cannot install until Apple approves; Apple will then send the TestFlight invitation automatically. The internal group remains on build 1 and continues testing independently.

Beta description, review instructions and What to Test were saved. Review information explicitly says the app requires no sign-in account, describes Apple Reminders permission and a recurring reminder due today, and identifies the three-habit free beta and unconfigured Pro/tip purchase testing. The owner supplied a review phone and approved separate review-contact and tester-feedback addresses, which were saved remotely without recording them in Git.

Validation: the Release archive for build 2 succeeded; app and embedded widget Info.plists both have version 1.0/build 2 and retain the original bundle IDs. Apple package analysis, upload and processing succeeded. Project plist syntax and whitespace checks pass. Existing Phase 2 functional tests were not repeated because this upload changes only the build number and TestFlight distribution eligibility.

[External testing group](https://appstoreconnect.apple.com/teams/c99052d5-6cb9-4270-b7d5-92fb219e07a0/apps/6832772417/testflight/groups/f2ae265b-7690-470b-95e5-49bf80205709)

[Build 2](https://appstoreconnect.apple.com/teams/c99052d5-6cb9-4270-b7d5-92fb219e07a0/apps/6832772417/testflight/ios/c90ca2f7-e967-4b76-a008-ef1fa2181361)

Archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-09/HabitSquares-External-1.0-2.xcarchive`.

Upload log: `/tmp/habitsquares-testflight-ready/upload-external-2.log`. No public App Store review or release was submitted. No agreement, tax/banking information or purchase products were changed.

## Streak crash fix — build 3

November 10, 2026. Version **1.0 (3)** was archived and uploaded successfully at 9:06 AM Eastern. Apple's upload receipt reports **Uploaded package is processing** and **Upload succeeded**. Processing completion and tester-group assignment have not been verified: the in-app browser was signed out and Safari automation failed with a screen-capture error. The internal group has automatic distribution disabled, so build 3 still needs deliberate assignment after processing. External Beta App Review was not submitted for this build.

The symbolicated build-1 crash on iOS 27.2 beta shows a null call from `Date.>=` in `HabitCompletionEngine.updateToday`. Live and historical sync now compare scalar timestamps for half-open date windows, avoiding the newly back-deployed Date operators. Added a regression for completion dates immediately before midnight, exactly at midnight, immediately before the next day, and exactly at the next day. All **18 unit tests passed** on the iPhone 17 Pro iOS 27.0 simulator. Generic iOS Release build and signed Release archive passed. App and widget both contain version 1.0/build 3; archive signatures verify; the app binary has no undefined imports for Date >= / <=. The persistent model and store setup are unchanged.

Archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-10/HabitSquares-1.0-3.xcarchive`.
Persistent upload receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-3-20261110/Upload-Receipt.txt`.
Temporary logs: `/tmp/habitsquares-archive-3.log`, `/tmp/habitsquares-upload-3.log`.

## Widget completion sync — build 4

November 10, 2026. The owner reported that the small widget for their selected habit never showed green after completing its linked Apple Reminders. Foreground activation previously only republished cached Core Data; it now starts live/history synchronization. Completion sync now includes all reminders completed today, regardless of due date, so advancing recurring due dates cannot exclude completion evidence. Completed and incomplete occurrences with the same identity/due date remain separate during merging. The reminder-list fetch retains its original due-today default. Existing historical/manual/seed row preservation rules remain unchanged.

All **19 unit tests passed**, including a fixture that merges completed and pending occurrences with tomorrow's due date, updates today's completion, publishes the widget cache, and verifies today's green-day flag and completed count. Signed Release archive and signature verification passed; app and widget both use build **4**. Physical-device widget rendering remains to be verified by the owner.

Version **1.0 (4)** uploaded successfully at 7:03 PM Eastern. Apple reports **Uploaded package is processing**, **Upload succeeded**, and **EXPORT SUCCEEDED**. Tester-group assignment and processing completion were not verified: Safari automation could not reliably interact with its menus or capture screenshots. No external beta review submission or public release was performed.

Archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-10/HabitSquares-1.0-4.xcarchive`.
Upload receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-4-20261110/Upload-Receipt.txt`.

## Build-4 investigation and pull-to-refresh — build 5

November 10, 2026. Owner screenshots confirm build 4 is installed and the in-app habit card is empty, so the symptom is not limited to WidgetKit. Read-only inspection of a copied Library from the paired iPhone found one habit, one required reminder link, and one incomplete live completion dated November 10; there are no saved completed/history rows. All three link identity fields contain the same value. This establishes missing stored completion evidence but does not establish why EventKit completed occurrences fail to match. No title-based or guessed identity repair was performed. Diagnostic copy: `/Users/John/Library/Application Support/HabitSquares Release Backups/diagnostic-build4-20261110/Library`. No device install, uninstall, reset, or store edits were performed for this investigation.

The home heatmap now reloads on context saves and retains scalar completion values rather than managed-object references in its display snapshot. At the owner's request, the habit-list ScrollView now supports pull-to-refresh, awaits history and today sync through widget cache publication, and displays a failure alert. Manual refresh retries history even when the daily backfill preference already reports success. All 19 regression tests passed after adding the refresh workflow. The final scalar display adjustment was validated through the signed Release archive; physical-device rendering still needs checking.

The habit detail screen includes a temporary **Completion Sync / Check & Sync** diagnostic. It uses a fresh EventKit store, retries positive-only history import and today's sync, publishes the widget, and reports required link count, completed reminders returned by Apple, completed today, matches for this habit, and saved completed-day count. Fetch/permission errors are visible. Existing manual/seed/history preservation rules remain intact. The unresolved matching failure is not claimed fixed; the owner needs to supply this report after running it on the affected device.

Final archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-10/HabitSquares-1.0-5-final.xcarchive`. Archive and signature verification passed. An earlier build-5 export was interrupted during analysis before binary upload to include the scalar display snapshot improvement.

Final version **1.0 (5)** uploaded successfully at 10:15 PM Eastern; Apple reports **Uploaded package is processing**, **Upload succeeded**, and **EXPORT SUCCEEDED**. Persistent receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-5-20261110/Upload-Receipt.txt`. Processing completion and testing-group assignment were not verified/performed. No public review or release was submitted.

## Exact-identifier recovery — build 6

November 10, 2026. The owner's build-5 diagnostic screenshot reports **784** completed reminders returned over the requested year, **2** completed today, **0** matching this habit, and **0** saved completed days. This confirms the matching failure rather than a permission/fetch/display-only issue. It does not establish which identifiers Apple assigned to the completed occurrences.

Added a local alias-learning step before live/history/diagnostic sync. It resolves existing stored IDs using EventKit's exact local/external identifier lookup APIs, then stores any additional returned IDs in empty or duplicated existing identity fields. It never drops a distinct saved identity, uses title matching for identity, changes the model, or writes to EventKit. This addresses a link made before an external identifier becomes available. Whether that specific condition explains the owner's device still requires on-device verification; recurring occurrences with no shared exact identity are not guessed or imported by title. Diagnostic output now includes distinct known-ID count and same-title completion count (the latter is never automatically counted).

All **21 regression tests passed**. New cases cover the initially unmatched completion becoming matched through a learned alias, historical backfill using that alias, retaining the original local ID, refusing an unrelated completion, and refusing to drop three existing distinct identities for a fourth. Signed Release archive and signature verification passed. The EventKit lookup itself has not been verified against the owner's completed occurrences.

Archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-10/HabitSquares-1.0-6.xcarchive`.

Version **1.0 (6)** uploaded successfully at 10:27 PM Eastern; Apple reports **Uploaded package is processing**, **Upload succeeded**, and **EXPORT SUCCEEDED**. Receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-6-20261110/Upload-Receipt.txt`. Processing completion and tester-group assignment were not verified/performed. No public review or release was submitted.

## Physical-device record inspection after build 6

November 10, 2026. The owner's diagnostic now reports 785 completed reminders, 3 completed today, 3 same-title completions, 0 exact matches, and 1 known ID. After a graceful app termination, a fresh complete app-container and App Group backup was copied to `/Users/John/Library/Application Support/HabitSquares Release Backups/pre-xcode-link-debug-20261110/`. Backup SQLite integrity passed.

A development-signed Debug build was installed in place (no uninstall). Temporary DEBUG-only launch instrumentation fetched EventKit records with normal sync paused, wrote a private local diagnostic file, and did not write to EventKit or Core Data. Direct inspection establishes: the three completed occurrences are scheduled for November 9, 10 and 11, and the linked incomplete occurrence is scheduled for November 12. Each has a distinct local ID; each external ID equals that occurrence's local ID, so external-ID learning cannot join these records. All four share the exact creation timestamp, calendar, and app-created note; the completed records no longer have recurrence rules while the next incomplete record does. The saved link matches only the November 12 occurrence. This is direct device evidence, not a simulated identifier assumption.

The owner explicitly chose scheduled-day credit: an occurrence due November 11 completed on November 10 must mark November 11. Current code instead groups by completionDate. Any final fix must therefore address both occurrence-to-series association and scheduled-day assignment, including rendering positive early completions beyond today. The composite metadata is evidence for designing a guarded series association; no title-only recovery was applied.

The temporary instrumentation was removed from repository source after building. Before/after logical comparisons found the habit, reminder link, and completion rows unchanged. The installed development build was reopened in normal mode; the phone currently runs this development-signed build rather than the TestFlight binary. The actual recurrence-association and scheduled-day fixes are not yet implemented or validated, and no new TestFlight upload was made during this investigation. Private diagnostic file: `link-inspection.json` in the backup directory; do not commit raw reminder data or identifiers.

## Verified scheduled-occurrence fix — build 7

November 10, 2026. Implemented the physical-device findings rather than relying on cross-occurrence IDs. Production sync fetches a coherent reminder snapshot and first uses exact stored identities. For app-created families only, it can also match the exact creation timestamp, calendar, title and HabitSquares-created note, anchored by an exact-linked live recurring reminder. It rejects multiple live anchors or multiple linked owners. It never infers a family from title alone and does not write to Apple Reminders. This is a guarded metadata association, not a public EventKit series identifier; families whose metadata is changed or ambiguous remain unresolved rather than guessed.

Completions now use due/scheduled dates, falling back to completion date only when no schedule exists. Positive early completions can be stored for future days. Existing past/manual/seed rows and duplicate rows are retained; today's managed live row can update from complete evidence. The app's displayed range and widget cache include positive early completions within the visible future week. The widget's existing past-day ordering stays intact. The diagnostic button uses the same new production matcher/importer.

**Validation:** all **24 regression tests passed**. Tests reproduce the observed four distinct IDs: three completed occurrences plus a live anchor; verify three scheduled-day rows including an early future completion, idempotence and widget publication; reject different creation metadata, competing live anchors and competing linked owners; and preserve past/manual rows and missing-evidence cases. Signed Debug device build and signed Release archive passed.

A fresh complete app-container/App Group export was taken after graceful termination before in-place development installation: `/Users/John/Library/Application Support/HabitSquares Release Backups/pre-scheduled-fix-20261110/`. SQLite integrity passed. After launching the fixed build on the owner's iPhone, a copy of the actual device database contains **November 9, 10 and 11**, all complete with **1/1 required**, with historical/live/scheduled provenance respectively. The original today completion UUID is preserved. The link row is unchanged; habit business attributes are unchanged (Core Data's internal optimistic-lock version changed with relationship updates).

The owner explicitly answered **“Yes—all three are green”** when asked to inspect the November 9/10/11 squares in the installed development build. A temporary DEBUG-only probe then read the widget's real App Group using the same production WidgetSharedStore APIs: both the aggregate snapshot and selected-habit payload contain exactly those three complete date keys. Actual Home Screen WidgetKit rendering was not visually inspected. The devicectl App Group directory export returned only Library subdirectories and did not expose the actual populated App Group seen by the running app; do not treat that export as proof of widget-cache preservation. The separate in-app readback is the cache verification evidence.

Temporary widget-probe source was removed before the release archive; the installed Debug build retains only a read-only probe that writes a local diagnostic cache on launch. No inspection-only code is included in build 7's Release archive. No app uninstall/reset, Core Data schema change, or EventKit mutation occurred. Physical-device development installation preserves the existing app container; TestFlight installation of the distributed build remains to be verified separately.

Release archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-10/HabitSquares-1.0-7.xcarchive`.

Version **1.0 (7)** uploaded successfully at 10:49 PM Eastern; Apple reports **Uploaded package is processing**, **Upload succeeded**, and **EXPORT SUCCEEDED**. Receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-7-20261110/Upload-Receipt.txt`. Tester assignment and completed Apple processing were not verified/performed. The phone already has the working development build; a later TestFlight update should use build 7 rather than the older failing build 6.

## November 13: delayed imports and late-workout credit

The owner reported that November 12/13 remained gray after pull-to-refresh. Read-only inspection of the current iPhone store found complete rows for November 9/10/11, an incomplete app-managed live row for November 12, and no November 13 row. Live EventKit inspection showed the November 12 occurrence was completed November 13 at 6:53 PM Eastern; no completed occurrence was scheduled November 13, and the live next occurrence was November 14. Exact-linked live anchor, creation timestamp, calendar, note and title still matched the observed family. The earlier identifier recovery did not need further relaxation; a synthetic completed-anchor experiment was removed without changing the production matcher.

A regression reproduced that yesterday's incomplete app-generated row was frozen even after matching positive evidence arrived. Positive evidence can now promote app-managed past rows when the requirement count is unchanged, preserving IDs and provenance. Manual/seed/unknown rows, duplicates, changed requirement counts and missing evidence remain protected. A first device test changed November 12 to complete; the owner confirmed seeing green but clarified that November 12 was a missed day and the late workout should count November 13 instead.

**Clarified credit policy:** early work keeps its scheduled day (the owner's prior explicit November 11 preference); overdue work counts on its actual completion day. Thus credit uses the later of scheduled and actual local calendar days. A positive late occurrence also explains removal of its old due-day credit from an app-managed row, only when all requirements are covered by moved/remaining known positive evidence and requirement counts match. This is explicit reconciliation of a known moved credit, not deletion based on absent reminder data. Manual/seed/unknown rows are never cleared by this correction. Original rows are retained.

All **27 regression tests passed** after this clarification, including early scheduled credit, delayed import, overdue actual-day credit with due-day reconciliation, idempotence, preserving row IDs and manual history, and the prior recurrence/widget cases. The revised development build is installed in place on the paired iPhone. At the last attempted launch the phone was locked; a user-facing request asks the owner to open the app and confirm November 13 green / November 12 gray. Do not claim the final date-credit behavior verified on-device until that happens. No new TestFlight upload has been made in this investigation.

Private diagnostic and database backups: `/Users/John/Library/Application Support/HabitSquares Release Backups/nov13-sync-investigation/`. Current user data and preferences were copied after graceful termination; SQLite integrity passed. A whole-Library copy was incomplete because iOS denied access to a protected SplashBoard snapshot, so the relevant Application Support store and Preferences were copied separately. Temporary read-only EventKit instrumentation was removed from repository source before building the final development version.

The final signed generic-iOS Release build also passed. A subsequent device process check found no running app, consistent with the locked launch failure; the final on-device sync and visual confirmation remain pending the owner opening HabitSquares. No TestFlight build number was incremented or package uploaded for these November 13 changes.

## November 13: owner-confirmed fix, build 8 preparation

The owner opened the corrected development build and explicitly confirmed: **“Yes—13 is green, 12 is gray.”** This verifies the clarified late-workout rule on the affected iPhone, beyond the 27 passing regression tests and signed Release build. The early-completion rule remains scheduled-day credit, as previously requested. The actual behavior is: overdue work credits its actual completion day; early/on-time work credits its scheduled day. The known old due-day credit is reconciled only for app-managed rows supported by the moved occurrence evidence.

Preparing version **1.0 (8)** from that verified source. App and widget build numbers were incremented together; no functional changes were made after the final device confirmation. The corrected development version is already installed on the phone. Temporary EventKit inspection code is absent from repository source and the production build. Upload/processing status will be recorded separately once observed.

Version **1.0 (8)** uploaded successfully at 7:37 PM Eastern on November 13. Apple reports **Uploaded package is processing**, **Upload succeeded**, and **EXPORT SUCCEEDED**. App and widget shipping Info.plists both contain version 1.0/build 8; archive signatures verify. Archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-13/HabitSquares-1.0-8.xcarchive`. Receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-8-20261113/Upload-Receipt.txt`. Completed processing, tester assignment, and installation through TestFlight are not verified/performed. The verified development build remains installed and working. No public review or release was submitted.

## Create Apple Reminders lists — build 9

November 13, 2026. At the owner's request, new standard Apple Reminders lists can now be created inside HabitSquares. **Add Reminders → List → New List…** opens a name/account form. The same action appears in the New/Edit Reminder form's Where section. A newly created list is immediately selected; parent reminder title/schedule/required drafts are retained. Empty editable lists are now loaded from EventKit calendars rather than inferred from existing recurring reminders, so new lists remain visible even before their first reminder is saved.

List creation checks full Reminders permission, trims/rejects blank names, resolves a current eligible account, and commits an EKCalendar for the reminder entity. Account selection defaults to the selected list's account or the system Reminders default. Delegated/subscription/birthday sources are excluded; provider restrictions and save errors leave the draft open with a message. This creates an actual Apple Reminders list, independently of whether the user later saves or cancels a reminder. Existing lists/reminders are not rewritten by selecting or creating a list.

Validation: **29 unit/integration tests passed, zero skipped**, including a simulator EventKit test that creates a list, reads it while empty, verifies it appears among selectable editable lists, saves/reads a reminder in that list, and removes its own fixture list. A separate **end-to-end UI test passed** for creating a list from the browser, creating a second list from a reminder draft, preserving the draft text, saving the reminder into the second list, and retaining the selected list on return. The first UI run reached the final save but had an ambiguous test locator for two stacked Save buttons; the locator was scoped to the New Reminder navigation bar and the complete test passed. UI fixtures are restricted to the disposable simulator; personal-device list creation was not performed. Signed Debug and Release builds passed.

Build 8 had already uploaded before this request. The owner authorized adding the feature to the same app-version update if possible; build **1.0 (9)** keeps marketing version 1.0 and includes both the verified completion fix and new-list creation. Shipping app/widget build numbers are incremented together. New-list functionality has simulator UI and EventKit validation, while the included completion behavior has the prior physical-device owner confirmation. Upload status is recorded separately after success.

Build **1.0 (9)** archive and signature verification succeeded; both shipping bundles report version 1.0/build 9. Archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-13/HabitSquares-1.0-9.xcarchive`. **Not uploaded:** export/upload failed with exit 70, “Failed to Use Accounts — App Store Connect access for CRF77UR32V is required.” Xcode Apple Accounts UI shows the John Fuller developer team and certificate/profile access, but opening that account did not restore uploader access; a retry failed with the same reason. No account was signed out, removed, or modified. The owner was asked to refresh/sign in to the account with App Store Connect access. Retrying the existing archive is sufficient after authentication is repaired; no rebuild is required unless source changes. Persistent failure evidence: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-9-20261113/Upload-Blocked.txt`. Upload options are beside it. No tester assignment, beta review submission, or public release was performed for build 9. The list feature remains absent from already-uploaded build 8; build 8 cannot be amended with this source change.

The owner reported refreshing sign-in and authorized retry. At 8:27 PM Eastern, retrying the unchanged build-9 archive still failed at IDEDistributionUploadAccountStep (exit 70), before package upload. Logs explicitly say no account with App Store Connect access was found for CRF77UR32V. Xcode Apple Accounts UI shows johnathanfuller0@yahoo.com, John Fuller/Admin developer team, and certificate/profile access. The archive's development signing identity uses that same account, and both GUI and CLI use Xcode 27.2/27B52 in /Applications/Xcode.app. This does not establish whether the underlying cause is App Store Connect account authorization or Xcode's upload-session state. A subsequent native UI observation failed with ScreenCaptureKit error -3812, preventing further Organizer checks. No account removal, password access, permission grant, or credential creation was performed. The owner was asked whether HabitSquares is visible in App Store Connect using the same Apple Account; do not repeat a generic sign-in-refresh request without new evidence. Persistent retry log: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-9-20261113/Upload-After-Sign-In-Refresh.txt`. Build 9 remains ready and not uploaded.

## Build 9 upload recovered through Organizer

The owner confirmed HabitSquares is visible in App Store Connect under the same Apple Account. Using the signed-in Xcode GUI, Organizer → Habit Tracker → archive **1.0 (9)** → Distribute App → App Store Connect succeeded. The observed final sheet explicitly states **“App upload complete:”** and **“habitSqaures 1.0 (9) uploaded.”** This is the successful upload evidence; earlier CLI attempts remain failed and must not be treated as receipts. The account could upload through the GUI, so the evidence points to a command-line account/session lookup problem rather than absent app access. No account removal, credential creation, permission expansion or agreement acceptance was needed.

Persistent observed upload receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-9-20261113/Upload-Receipt.txt`. **Build 9 is now uploaded**, including list creation plus the verified late-completion fix. Apple processing completion, tester assignment and installation through TestFlight have not been inspected. The internal testing group's automatic distribution was previously disabled; assignment may still be required after processing. No public review or release was submitted.

## New List action at the top — build 10

November 13, 2026. At the owner's request, **New List…** now comes first in the Add Reminders list menu, before All Lists and the existing lists. Fixed menu ordering keeps it at the top. The same action appears before the List picker in the New/Edit Reminder form's Where section. The empty-list message reflects the new placement. This removes the need to scroll past existing lists to create one.

Validation: Debug build passed, and the existing end-to-end list-creation UI test passed again (**1 passed, 0 failed, 0 skipped**). It covers browser list creation, creating another list from a reminder draft, preserving draft text and saving into that selected list. The signed Release archive passed; app and widget both report version **1.0 (10)** and deep strict signature verification passed. No personal-device data reset or list creation was performed.

Xcode Organizer's final sheet at 2026-11-13 09:08 PM EST explicitly reported **“App upload complete:”** and **“habitSqaures 1.0 (10) uploaded.”** Archive: `/Users/John/Library/Developer/Xcode/Archives/2026-11-13/HabitSquares-1.0-10.xcarchive`. Receipt: `/Users/John/Library/Developer/Xcode/Exports/HabitSquares-1.0-10-20261113/Upload-Receipt.txt`. Apple processing completion, testing group assignment and installation through TestFlight remain unverified. No public review or release was submitted. Build 10 contains the earlier completion fix and new-list feature plus this placement adjustment; uploaded build 9 is immutable.
