# Pokemon Decks Design System

## Direction

Clay-inspired creative utility: organic shapes, restrained layered gradients, warm paper surfaces, and expressive glass panels. The app should feel like a playful deck-building studio while keeping text, filters, and card metadata easy to scan.

## Tokens

- Ink: `ClayTheme.ink`
- Muted text: `ClayTheme.muted`
- Paper: `ClayTheme.paper`
- Elevated surface: `ClayTheme.surface`
- Subtle divider: `ClayTheme.line`
- Primary accent: `ClayTheme.blush`
- Success accent: `ClayTheme.mint`
- Support accents: `ClayTheme.sky`, `ClayTheme.lilac`, `ClayTheme.apricot`

## Layout

- Prefer scrollable full-screen compositions over default gray forms.
- Use large editorial headings on top-level screens.
- Use 18-24 pt spacing between major blocks.
- Use adaptive grids for card browsing.

## Components

- Use `ClayPageBackground` for app surfaces.
- Use `GlassPanel` for grouped content.
- Use `.clayGlass(...)` for repeated tiles, cards, and floating progress surfaces.
- Prefer corner radii from 24-32 for major panels and subtly uneven card artwork shapes.

## Tone

Visual language should stay soft, energetic, and tactile, with saturated accents used for action states and lower-opacity background color for readability. Avoid sterile table-heavy layouts unless the user asks for power-user density.
