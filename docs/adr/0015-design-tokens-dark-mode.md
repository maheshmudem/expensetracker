# 0015. Design tokens and dark mode

- Status: Accepted
- Date: 2026-12-06

## Context

The screens came from a light-only template with more than a hundred hard-coded colours. A dark theme, a redesign and a consistent motion style were requested. Rule 12 in `CLAUDE.md` ("preserve the visual design") was written to protect the template look.

## Decision

- Colours come from `AppColors` (`lib/theme/app_colors.dart`), a `ThemeExtension` with semantic tokens (`background`, `surface`, `textPrimary`, `brand`, `brandStrong`, `success`, `warning`, `danger`, `heroGradient`, `glass` ...) defined for light and dark. Screens read them with `context.colors`. The green brand is unchanged.
- `app_settings.theme_mode` (`system` / `light` / `dark`) selects the theme. The default follows the system.
- Motion comes from `AppMotion` (`lib/theme/app_motion.dart`): one set of durations and curves. Every duration becomes zero when the system asks for reduced motion.
- Haptics go through `hapticsProvider` so they can be faked in tests.
- Rule 12 becomes: "Use the design tokens (`context.colors`, `AppMotion`, `AppFonts`); do not hard-code colours or durations".

## Consequences

- New screens work in both themes by default.
- Category and goal colours are user data and stay as stored ARGB values.
- A dark-mode smoke test visits every main screen.
