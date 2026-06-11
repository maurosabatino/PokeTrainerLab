# Design System

## Native-first UI components

PokeTrainerLab uses native SwiftUI controls for standard platform interactions.

Examples:

- `Picker` with `.segmented` style for mutually exclusive view modes.
- `Picker` with `.menu` or native list presentation for larger option sets.
- `searchable` for search.
- `sheet` with system detents for modal options.
- `NavigationStack` and `NavigationLink` for navigation.

Custom components are reserved for product-specific UI:

- expansion cards
- binder card slots
- variant badges
- collection progress
- missing card placeholders
- trading-card-specific visual elements

The goal is to keep iOS-native behavior, animation, accessibility, Liquid Glass adoption, and future platform updates without reimplementing standard controls.
