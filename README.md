# SheerUI

SheerUI is a component library for quiet, dense desktop apps: a translucent sidebar, the selected page on a bright sheet, headers written into the page instead of toolbars, grouped rows, round and capsule controls, and color only where it means something. It knows nothing about the products that use it.

The Swift package for macOS lives at the repository root. Libraries for other platforms, such as TypeScript, will live under `packages/` and share the same design.

## Install

Add the package in Xcode or in `Package.swift`:

```swift
.package(url: "https://github.com/okisdev/SheerUI", from: "0.1.4")
```

Then depend on the `SheerUI` product. SheerUI requires macOS 15 or later. An app that also targets iOS depends on it for macOS only:

```swift
.product(name: "SheerUI", package: "SheerUI", condition: .when(platforms: [.macOS]))
```

## Components

| Area | Components |
| --- | --- |
| Window | `SidebarWindow`, `SidebarList`, `windowChrome()`, `windowChromeBackground()`, `sheetSurface()`, `SidebarRow`, `SidebarRowLabel` |
| Window tabs | `TabStrip` and `TabStripItem` in the optional `SidebarWindow` title bar, with room for leading controls |
| Pages | `Page`, `DrillPage`, `ListPage`, `TabbedPage`, `PageHeader`, `pageCommands(_:)`, `tabAccessory(_:_:)` |
| Lists | `GroupedList`, `GroupedList.selection(_:order:)`, `ListGroup`, `ListRow`, `DisclosureRow`, `StateDot`, `EmptyLine` |
| Controls | `CircleButtonStyle`, `CapsuleButtonStyle`, `CapsuleTabs` with optional counts, `CapsuleSearchField`, `ActionCapsule`, `DestructiveButton` |
| Identity and facts | `Avatar`, `AvatarStack`, `Tag` |
| Page summaries and commands | `FlowSummary`, `ActionBar`, `ActionBarButton`, `KeyHint`, `KeyCaps` |
| Menus and pop ups | `PopUpMenu`, `PopUpPanel`, `MenuItem`, `MenuDivider`, `CircleMenu`, `MenuCapsule`, `MenuPicker`, `MonthCalendar` |
| Questions | `ConfirmCard`, `.confirmCard(isPresented:title:message:actions:)` |
| Forms and sheets | `CardsFormStyle` (`.formStyle(.cards)`), `FormSheet`, `FieldRow`, `InfoRow`, `KeyValueTable`, `SettingsNotice`, `SettingsSliderRow`, `ViewerSheet`, `FloatingPanel` |
| States | `EmptyState`, `LoadingState`, `PlaceholderRows`, `FormPlaceholder`, `DotMatrix`, `StepRow`, `ProgressLine`, `Toasts`, `Clipboard` |
| Data | `SampleChart`, `ChartSeries`, `ChartPalette`, `Figures`, `Figure`, `Meter`, `ShareBar`, `CapacityBar`, `CapacityLegend` |
| Menu bar | `MenuBarLabel`, `MenuBarStack`, `MenuBarLevel`, `MenuBarBattery`, `MenuBarPanel`, `MenuBarSection`, `MenuBarHeadline`, `MenuBarReadings`, `MenuBarRow`, `MenuBarTable`, `MenuBarColumns`, `MenuBarFootnote`, `MenuBarCommands` |
| Content | `FileBrowser`, `LogView`, `Artwork`, `ArtworkView` |

Metrics, grounds and text roles are in `Sources/SheerUI/Tokens.swift`.

`ListRow` defaults to `.item` for a member of a collection. Hover reveals its commands over the trailing value, and `selected:` highlights the current item. Use `role: .button` for a single action that highlights while pressed. Use `role: .static` for information and attach context commands with `.contextMenu`. Keyboard focus belongs to `GroupedList.selection(_:order:)`, where the arrow keys move the selection and Return opens it.

## Theme

A `Theme` holds the palette, text roles, corner radii, density, and motion durations. Apply `.theme(_:)` at the root to style the whole view hierarchy. The default is `Theme.standard`.

`theme.groups` defaults to `.card`, with a group fill and inset hairlines. Set it to `.plain` for a flat group with two points of space between rows.

```swift
ContentView()
    .theme { theme in
        theme.density = .comfortable
        theme.type.family = "Georgia"
    }
```

## Text and localization

Every title a caller passes is a `Text`, so it resolves in the caller's own bundle. Each component also takes a `LocalizedStringKey`, which resolves in the main bundle. The words SheerUI draws itself (Cancel, Back, Search, and the file browser's commands) come from its own string catalog in English, Arabic, German, Spanish, French, Hindi, Italian, Japanese, Korean, Brazilian Portuguese, Russian, and Simplified and Traditional Chinese.

## Development

```sh
swift build
swift test
xcrun swift-format lint --strict --recursive Sources Tests
```

## License

MIT
