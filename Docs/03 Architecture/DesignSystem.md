# Design System

## Principles

**Native-first.** Standard SwiftUI controls handle standard platform interactions. Custom components exist only for product-specific UI that has no native equivalent.

Native controls in use:
- `Picker(.segmented)` — display mode toggles
- `searchable` — all search bars
- `sheet` with system detents — modal options sheets
- `NavigationStack` + `NavigationLink` — all navigation
- `List` with `swipeActions` — deck list, ownership lists

Custom components are reserved for:
- Expansion cards (gradient header, binder colors, completion progress)
- Collection card slots (variant badge, ownership badge, selection state)
- Card detail foil effects (CMMotionManager + MeshGradient shimmer)
- Filter chips with selected/unselected states

The goal: inherit iOS-native behavior, animation, accessibility, Liquid Glass adoption, and future platform updates without reimplementing standard controls.

---

## Tokens

All tokens use the `PTL` prefix. Import `DesignSystem` — no raw literals in feature code.

### Spacing — `PTLSpacing`

| Token | Value | Usage |
|---|---|---|
| `xxs` | 4pt | Micro gaps (badge inner padding) |
| `xs` | 8pt | Icon-to-label gaps, compact rows |
| `sm` | 12pt | Section inner padding |
| `md` | 16pt | Default content padding |
| `lg` | 24pt | Section separators |
| `xl` | 32pt | Card-to-card gaps |
| `xxl` | 48pt | Screen-level vertical rhythm |

### Corner radius — `PTLCornerRadius`

| Token | Value |
|---|---|
| `sm` | 8pt |
| `md` | 12pt |
| `lg` | 16pt |
| `xl` | 24pt |
| `pill` | 999pt |

### Colors — `PTLColors`

Semantic colors adapt to light/dark mode via `UIColor` trait-based init.

| Token | Light | Dark | Usage |
|---|---|---|---|
| `binderBlue` | — | — | Primary brand, expansion headers |
| `cyan` | — | — | Variant badges, accents |
| `amber` | — | — | Warning states |
| `primaryText` | — | — | Default body text |
| `secondaryText` | — | — | Captions, metadata |
| `accent` | — | — | Interactive elements |
| `success` | — | — | Ownership badges, valid deck |
| `warning` | — | — | Missing cards, format issues |

### Shadows — `PTLShadow`

| Token | Usage |
|---|---|
| `.card` | Expansion and card container elevation |
| `.subtle` | Light lift for list items |

Apply with `.ptlShadow(.card)` modifier (defined in `View+PTLShadow.swift`).

---

## Components

### Cards and containers

**`PTLSettingsSectionCard`** — generic section container with an icon tile on the leading side and arbitrary content in the trailing area. Used in CardDetail info tab and ExpansionViewOptions.

**`PTLExpansionHeaderCard`** — full-width header for expansion views. Shows set name, abbreviation, and record count on a gradient binder-blue background.

**`PTLCardContainer`** — lightweight content wrapper with configurable padding and corner radius. Base for building custom card layouts.

### Chips and filters

**`PTLChip`** — capsule-shaped filter button with active/inactive visual states. Used in `CollectionFilterBar` and `SearchFilterSheet`.

**`PTLResetButton`** — compact reset control for filter clearing.

### Badges

**`PTLBadge`** — small capsule label with configurable foreground and background. Base badge primitive.

**`PTLOwnershipBadge`** — green badge with checkmark and copy count. Shown on owned card slots.

**`PTLVariantBadge`** — cyan badge with sparkles icon and variant count. Shown on multi-variant slots.

**`PTLSelectionCheckmark`** — circle checkmark for bulk-selection mode.

### Loading states

**`PTLCardSkeletonGrid`** — redacted card grid placeholder shown during expansion load.

**`PTLSkeletonCard`** — single redacted card placeholder.

**`PTLInlineLoadingText`** — compact spinner + label for inline progress indicators.

### Headers

**`PTLSectionHeader`** — section title with optional subtitle. Used within list and grid layouts.

---

## Conventions

1. **Always use PTLSpacing tokens**, never raw literals, for padding and spacing in feature code. Exception: one-off micro-adjustments inside design system components themselves.
2. **Always use PTLColors** for semantic colors. Never hardcode `Color.red`, `Color.gray.opacity(0.1)`, etc. in feature views.
3. **Always use PTLCornerRadius** for corner rounding.
4. **New components** go in `DesignSystem/Components/` under the appropriate subfolder (`Cards/`, `Chips/`, `Core/`, `Feedback/`, `Headers/`). Add a `#Preview` in the same file.
5. **No business logic** in design system components. They receive display data, never repositories or use cases.
