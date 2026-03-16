# SPEC

## 1. Summary

- Problem:
  macOS users can view contacts in Apple Contacts, but there is no simple native workflow for exporting a single contact as a `.vcf` while selectively omitting private fields. The app should let a user browse their existing contacts, inspect one contact in a familiar read-only layout, choose exactly which fields to include, and export a minimized vCard.
- Users:
  Individual Mac users who manage personal or professional contacts and need privacy-aware sharing; small teams or operators who frequently send contact cards but must avoid oversharing.
- Goals:
  Ship a lightweight macOS Tahoe 26 app that feels system-native, reads contacts from Apple Contacts, supports fast search and alphabetical browsing, exposes per-field export selection, and writes a standards-compliant `.vcf` containing only the selected data.
- Non-goals:
  Editing contacts; syncing to remote services; batch export; custom contact storage; iPhone/iPad support; branding-heavy custom UI; CRM integrations; analytics.

## 2. Scope

- In scope:
  Single-window macOS app built for Tahoe 26 only.
  Read-only access to the system Contacts database through Contacts.framework.
  Sidebar contact browser with localized alphabetical sorting and in-app search.
  Detail view for one selected contact with grouped sections that mirror the system Contacts mental model.
  Per-field and per-section inclusion toggles for export.
  Single-contact export to `.vcf` through the standard macOS save panel.
  Permission handling for not determined, limited, denied, and authorized contact access states.
  Native Tahoe visual behavior using standard SwiftUI navigation, list, form, search, and toolbar components that inherit Liquid Glass automatically.
- Out of scope:
  Contact creation, editing, deletion, merge, duplicate detection, tagging, or group management.
  Multi-contact export or bulk operations.
  Editing field values before export.
  vCard text preview before export.
  Template-based exports, custom file formats, QR codes, or share-sheet workflows.
  Cloud sync, local caching of full contacts, background tasks, or telemetry.
- Phasing:
  Phase 1: single-contact browse, inspect, select fields, export vCard.
  Deferred: saved selection presets, drag-and-drop export, Finder quick action, recent exports, localized UI beyond English.

## 3. User Experience

- Core journeys:
  1. First launch: the app opens to an empty-state window explaining that it needs Contacts access to browse and export cards; the user grants access from the system prompt.
  2. Browse/search: the user sees a two-column layout with a searchable contacts sidebar on the left and a detail panel on the right. The sidebar is sectioned alphabetically when no search is active.
  3. Inspect/select: selecting a contact loads a rich read-only detail view that shows all exportable fields grouped into familiar sections. Every row has a toggle or checkbox for export inclusion, and every section supports select-all / clear-all behavior.
  4. Export: clicking `Export vCard` opens a save panel prefilled with the contact’s display name. On confirmation, the app writes a `.vcf` containing only the chosen fields and shows a lightweight success confirmation.
  5. Recover from access issues: if access is denied or restricted, the app explains the limitation and offers the appropriate affordance to open Settings or manage limited access.
- Critical screens/states:
  Contacts access empty state.
  Main browser with sidebar, search field, and detail pane.
  No-selection state in the detail pane.
  Denied-access state with `Open System Settings`.
  Limited-access state that explains only shared contacts are visible and, if available on macOS Tahoe 26, offers `contactAccessPicker` to extend access.
  Contact detail state with:
  contact header: avatar, display name, organization/job title summary.
  sectioned fields: Name, Organization, Phones, Emails, Addresses, URLs, Dates, Relations, Social Profiles, Instant Message Addresses, Notes, Photo, and other Contacts.framework-backed vCard fields present on the record.
  export summary bar: selected field count and export action.
  save/export success and error alerts.
- Accessibility and localization requirements:
  Full keyboard navigation across sidebar, search, field toggles, and export action.
  VoiceOver labels for every field row, including field type and selected state.
  Support reduced transparency, increased contrast, and system accent color.
  No hard-coded custom colors that fight Tahoe materials.
  English UI for v1, with strings structured for later localization.

## 4. Technical Design

- Architecture overview:
  SwiftUI-first macOS app using the app lifecycle introduced by modern SwiftUI.
  `NavigationSplitView` for the primary window so Tahoe 26 system navigation, sidebar behavior, search placement, toolbar treatment, and Liquid Glass styling are inherited from the OS.
  `@Observable` view models on the main actor for UI state, backed by a thin Contacts service layer that isolates Contacts.framework calls and simplifies testing.
  A dedicated export mapper that transforms the selected source contact into a new `CNMutableContact`, copying only the chosen properties before serializing with `CNContactVCardSerialization`.
  No local database. Contact data is held in memory only for the active session.
- Data model:
  `ContactListItem`
  identifier, displayName, secondaryText, sectionKey, searchTokens, optional thumbnail.
  `ContactDetailSnapshot`
  source contact identifier, display metadata, and ordered groups of exportable fields.
  `ExportField`
  stable id, section kind, field label, value summary, source-key mapping, selected flag, and serialized payload descriptor.
  `ExportSection`
  section title, row list, selectable state, and count summary.
  `ExportSelectionState`
  in-memory selection model scoped to the currently selected contact; reset to defaults when switching contacts.
- APIs/integrations:
  Contacts.framework:
  `CNContactStore` for authorization and reads.
  `CNContactFetchRequest` / `enumerateContacts` for list and detail fetches.
  `CNContactFormatter` for localized display names.
  `CNContactVCardSerialization` for final `.vcf` generation.
  SwiftUI:
  `NavigationSplitView`, `List`, `Form` or sectioned `List`, `.searchable`, `Toolbar`, alerts, and a standard file export flow.
  AppKit interop only where SwiftUI is insufficient for the save panel or window behavior.
  OS logging through `Logger`; no third-party dependencies.
- Supported field behavior in v1:
  Structured name fields are individually selectable: prefix, given, middle, family, suffix, nickname, previous family name, phonetic name fields, and phonetic organization name when present.
  Organization fields are individually selectable: organization, department, and job title.
  Multi-value fields are individually selectable per labeled row: phone numbers, email addresses, postal addresses, URLs, dates, contact relations, social profiles, and instant message addresses.
  Single-value fields are individually selectable as standalone rows: note, birthday, non-Gregorian birthday, image/photo, and contact type where representable in the exported vCard.
  Internal metadata such as contact identifier, linked-contact state, and store/container membership are never exported.
- Fetch strategy:
  Sidebar fetch uses a minimal key set for speed: identifier, display name descriptors, organization/job title summary, and thumbnail if cheaply available.
  Selecting a contact triggers a detail fetch with the full exportable key set.
  Search is local and in-memory across the fetched list, matching display name, organization, email, and phone digit substrings case-insensitively and diacritic-insensitively.
  Search results are unsectioned while a query is active; the default view is alphabetically sectioned by localized first-character bucket with `#` fallback.
- Export rules:
  Default selection is all exportable fields selected.
  The detail view provides `Select All` and `Clear All` actions globally and per section.
  `Export vCard` is disabled if zero fields are selected.
  Exported filename defaults to `<Display Name>.vcf`, sanitized for filesystem safety.
  Export location is chosen through the standard macOS save dialog, with no app-managed persistence of recent directories.
  The app writes exactly one vCard per export.
  If serialization fails because the selected subset produces invalid output, the app shows an error and preserves the user’s selection state.
- Tahoe 26 / Liquid Glass design rules:
  Use standard Tahoe controls and containers first; rely on system toolbars, sidebars, search fields, lists, toggles, buttons, and sheets to pick up Liquid Glass automatically.
  Avoid decorative custom glass backgrounds in content regions. Content should remain the focus, with controls visually floating through system materials.
  Prefer spacing, grouping, and toolbar organization over custom chrome.
  If custom glass effects are added later, limit them to small action surfaces and keep them subordinate to platform conventions.
- Dependencies and constraints:
  Target platform: macOS Tahoe 26 only.
  Toolchain baseline: Xcode 26 with the macOS 26 SDK.
  Language/runtime: Swift 6 mode unless repo standards later dictate otherwise.
  App requires `NSContactsUsageDescription`.
  App is sandboxed and should request no network entitlements.

## 5. Reliability and Operations

- Failure modes and recovery:
  Access denied: show a blocked state with instructions and a button to open System Settings.
  Limited access: show only permitted contacts and, when available on macOS, allow the user to expand access from inside the app.
  Contact deleted or changed while selected: observe `CNContactStoreDidChange`, invalidate the stale selection, and refetch or show a non-destructive notice.
  Save canceled: treat as a no-op, no error UI.
  Export write failure: show an alert with the filesystem error and keep the app state intact.
  Serialization edge case: log the failure and present a user-readable export error.
- Observability:
  Use `Logger` for permission transitions, fetch failures, store-change refreshes, and export success/failure.
  No analytics, crash reporting SDKs, or remote logs in v1.
- Rollout and rollback:
  Validate manually on macOS 26 with real contacts before any broader release.
  Distribute internal betas first; if a regression is found, roll back by withholding the build and reverting to the prior notarized build.
- Ownership and support:
  Single-maintainer app with issues triaged from direct tester feedback during pre-release.

## 6. Security and Compliance

- Data classification:
  Contacts data is highly sensitive personal information.
- Access controls:
  Access only through the OS Contacts permission model.
  No background reads.
  No writes back to the Contacts store.
  No network transmission of contact data.
  No persistent cache of full contact payloads to disk.
- Compliance requirements:
  Respect Apple privacy requirements for Contacts usage messaging.
  Limit retention to in-memory session state only.
  If publicly distributed, provide a plain-language privacy statement reflecting the app’s no-upload, no-tracking behavior.

## 7. Performance and Scale

- Expected load:
  Personal address books from tens to roughly 10,000 contacts.
- Latency/throughput targets:
  Cold launch to usable permission/search UI in under 1 second on Apple silicon Macs.
  Initial contact list population in under 1.5 seconds for 10,000 contacts.
  Search response under 150 ms for a 10,000-contact local index.
  Detail fetch under 250 ms for a typical contact.
  Export generation and file write under 300 ms for a typical single contact.
- Capacity assumptions:
  Single-user desktop app, no concurrency-heavy workloads, no server-side scale considerations.

## 8. Delivery Plan

- Milestones:
  Milestone 1: scaffold macOS app shell, permissions flow, and Tahoe-native navigation structure.
  Milestone 2: implement contact list fetch, localized sorting, alphabetical sections, and search.
  Milestone 3: implement contact detail rendering plus per-field selection model.
  Milestone 4: implement subset-to-vCard export, save panel, and error handling.
  Milestone 5: polish, accessibility pass, test harness with mocked contacts service, and Tahoe visual cleanup.
- Risks and mitigations:
  Risk: Contacts.framework field coverage is broader than the initial UI assumptions.
  Mitigation: build a field-mapping layer that can gracefully skip unsupported or empty fields without breaking the screen structure.
  Risk: macOS limited-contacts UX may differ from iOS-focused examples.
  Mitigation: gate limited-access affordances behind API availability and design the denied/limited states so the app still functions clearly without in-app access expansion.
  Risk: a highly customized interface will fight Tahoe’s new design language.
  Mitigation: stay close to standard SwiftUI/AppKit components and only add custom visuals when a concrete usability gap exists.
  Risk: large contact stores may make naive refetching feel slow.
  Mitigation: use minimal list fetches, lazy detail loading, and refresh only when the store changes.
- Open questions:
  None for v1 scope. Future iterations may revisit vCard preview and export presets after the core flow is validated.

## 9. Acceptance Criteria

- Functional criteria:
  The app can request Contacts access and clearly handles all resulting authorization states.
  The user can browse and search the contacts they are permitted to access.
  Selecting a contact opens a read-only detail view with grouped exportable fields.
  The user can include or exclude individual fields and entire sections.
  Export produces a `.vcf` file containing only the selected fields.
  The app never modifies the underlying system contact.
- Non-functional criteria:
  The UI feels native on macOS Tahoe 26 and does not introduce nonstandard chrome that clashes with system materials.
  The app works fully offline after permission is granted.
  The app remains responsive with at least 10,000 contacts.
  The app is keyboard navigable and VoiceOver readable.
  No contact data is sent off-device or persistently cached to disk.
- Test and validation plan:
  Unit tests for:
  contact list sorting and section bucketing.
  search token matching.
  field-to-export mapping.
  subset contact serialization rules.
  filename sanitization.
  Integration tests with a mocked contacts service for permission states and detail rendering.
  Manual validation on macOS Tahoe 26 against the real Contacts database, including denied, limited, and authorized flows.
  Manual comparison of exported cards by importing them into Contacts to verify omitted fields remain absent.

## 10. Decision Log

- 2026-03-16 | Use SwiftUI-first `NavigationSplitView` with standard Tahoe controls | This maximizes native behavior and automatic Liquid Glass adoption while minimizing custom UI maintenance | Custom AppKit-first UI, fully custom glass-heavy interface
- 2026-03-16 | Scope v1 to single-contact export only | Keeps the initial product lightweight and sharply aligned with the core privacy-sharing use case | Batch export, share extension, drag-and-drop-first workflow
- 2026-03-16 | Export by mapping selected values into a new `CNMutableContact` and serializing with `CNContactVCardSerialization` | Reuses Apple’s vCard serializer and reduces format drift risk | Hand-written vCard generator
- 2026-03-16 | Keep contact data in memory only and avoid local persistence/networking | Minimizes privacy risk and simplifies compliance posture | Persistent cache, cloud sync, analytics
- 2026-03-16 | Defer vCard preview and presets; rely on the standard macOS save dialog for export destination | Keeps v1 focused on the core selective-export workflow and leans on native save behavior instead of adding custom persistence/UI | Built-in preview pane, export presets, app-managed last-directory storage
