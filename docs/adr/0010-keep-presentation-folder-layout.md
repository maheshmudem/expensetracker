# 0010. Keep the presentation folder layout

- Status: Accepted
- Date: 2026-11-29

## Context

The UI was generated with this layout: `lib/presentation/<name>_screen/` with a `widgets/` sub-folder, shared widgets in `lib/widget/`, routes in `lib/routes/`, theme in `lib/theme/`. The new data layer is organised by feature: `lib/features/<feature>/{domain,data,application}`.

A fully feature-first layout would move each screen into `lib/features/<feature>/presentation/`. But several screens show data from many features (Home uses transactions, budgets and reports; Profile uses auth, settings, budgets and reports), the visual design has to be preserved exactly, and the screens are being wired to the data layer by several people at the same time.

## Decision

- **Keep** `lib/presentation`, `lib/widget`, `lib/routes` and `lib/theme` where they are.
- Add the data layer next to them under `lib/core` and `lib/features`, without a `presentation` folder inside features.
- Connect the two only through providers (`features/*/application`) and domain types (`features/*/domain`).
- Enforce the boundary with `test/architecture/import_rules_test.dart` instead of with folder nesting.

## Consequences

- The diff of each screen shows only the change from mock data to real data. Reviewing "does it still look the same" stays possible.
- Screens that combine features have an obvious home.
- Parallel work on screens does not collide with the data layer, which is treated as finished.
- The layout is a hybrid: layer-first for UI, feature-first below it. A newcomer needs [folder-structure.md](../architecture/folder-structure.md) to see that.
- Some inherited names stay (the singular `lib/widget`, the `_screen` suffix on folders, relative imports in a few shared widgets).
- Because folders do not express the dependency rule, the architecture test is the only guard; it must stay in the suite.
