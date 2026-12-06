# SheerUI

SheerUI is a component library for quiet, dense apps: on the Mac a translucent sidebar, the selected page on a bright sheet and headers written into the page instead of toolbars; on the iPhone glyph tabs, pages that draw their own bars and grouped cards; on both, round and capsule controls and color only where it means something. It knows nothing about the products that use it.

The Swift package for macOS and iOS lives at the repository root. Libraries for other platforms, such as TypeScript, will live under `packages/` and share the same design.

## Install

Add the package in Xcode or in `Package.swift`:

```swift
.package(url: "https://github.com/okisdev/SheerUI", from: "0.1.13")
```

Then depend on the `SheerUI` product. SheerUI requires macOS 15 or iOS 18 or later.

## Components

| Area | Components |
| --- | --- |
| Window | `SidebarWindow`, `SidebarList`, `windowChrome()`, `windowChromeBackground()`, `sheetSurface()`, `SidebarRow`, `SidebarRowLabel` |
| Window tabs | `TabStrip` and `TabStripItem` in the optional `SidebarWindow` title bar, with room for leading controls |
| Pages | `Page`, `DrillPage`, `ListPage`, `TabbedPage`, `PageHeader`, `pageCommands(_:)`, `tabAccessory(_:_:)` |
| Lists | `GroupedList`, `GroupedList.selection(_:order:)`, `ListGroup`, `ListRow`, `DisclosureRow`, `StateDot`, `EmptyLine` |
| Phone | `IconTabBar` with `reselect:`, `PageBar`, `pageBar(_:)`, `pushedPageBar(title:)`, `pageBarTitle(_:)`, `pageBarCenter(_:)`, `bottomBar(_:)` |
| Cards | `CardGroup`, `CardSection`, `CardLabel`, `CardNote`, `FactLine` |
| Controls | `CircleButtonStyle`, `CapsuleButtonStyle`, `CapsuleTabs` with optional counts, `CapsuleSearchField`, `ActionCapsule`, `DestructiveButton`, `ColorPad` |
| Identity and facts | `Avatar`, `AvatarStack`, `Tag` |
| Page summaries and commands | `FlowSummary`, `ActionBar`, `ActionBarButton`, `KeyHint`, `KeyCaps` |
| Menus and pop ups | `PopUpMenu`, `PopUpPanel`, `MenuItem`, `MenuNote` for a wrapping caption, `MenuDivider`, `CircleMenu`, `MenuCapsule`, `MenuPicker`, `MonthCalendar`, `popUpPlacement(edge:alignment:)` |
| Questions | `ConfirmCard`, `.confirmCard(isPresented:title:message:actions:)` |
| Forms and sheets | `CardsFormStyle` (`.formStyle(.cards)`), `DetailLabel`, `FormSheet`, `FieldRow`, `CodeField`, `CodeFieldRow`, `InfoRow`, `KeyValueTable`, `Notice`, `SettingsSliderRow`, `ViewerSheet`, `FloatingPanel` |
| States | `EmptyState`, `LoadingState`, `PlaceholderRows`, `FormPlaceholder`, `DotMatrix`, `StepRow`, `ProgressLine`, `Toasts`, `Clipboard` |
| Charts | `ChartFrame`, `ChartReading`, `ChartFact`, `SampleChart`, `ChartSeries`, `ChartPalette`, `ChartReference`, `ChartMarker`, `chartHoverScope()`, `chartBrushScope(onSelect:)`, `chartHighlightedSlot(_:)`, `TimeRangeControl`, `TimeAxis`, `TimelineLane`, `TimelineLaneGroup`, `StateStrip`, `SwimlaneTimeline`, `DotTimeline`, `HorizonRows`, `Sparkbar`, `WeekHeatmap`, `ActivityCalendar`, `Raincloud`, `Scatter`, `DivergingBars` |
| Data | `Figures`, `Figure`, `Meter`, `ShareBar`, `RankedBars`, `CapacityBar`, `CapacityLegend`, `Waffle`, `DonutChart` |
| Menu bar | `MenuBarLabel`, `MenuBarStack`, `MenuBarLevel`, `MenuBarBattery`, `MenuBarPanel`, `MenuBarSection`, `MenuBarHeadline`, `MenuBarReadings`, `MenuBarRow`, `MenuBarTable`, `MenuBarColumns`, `MenuBarFootnote`, `MenuBarCommands` |
| Content | `FileBrowser`, `LogView`, `Artwork`, `ArtworkView` |

Metrics, grounds and text roles are in `Sources/SheerUI/Tokens.swift`.

`ListRow` defaults to `.item` for a member of a collection. Hover reveals its commands over the trailing value, and `selected:` highlights the current item. Use `role: .button` for a single action that highlights while pressed. Use `role: .static` for information and attach context commands with `.contextMenu`. Keyboard focus belongs to `GroupedList.selection(_:order:)`, where the arrow keys move the selection and Return opens it.

Apply `.toastHost()` to the window content to show messages from `Toasts.shared.show(_:systemImage:)` at the bottom center of the key window. Use `.toastHost(placement: .topTrailing)` to choose another position. `ToastPlacement` supports `.top`, `.bottom`, `.topLeading`, `.topTrailing`, `.bottomLeading`, and `.bottomTrailing`. Top placements reserve room for the title bar. With Reduce Motion enabled, toasts fade in and out.

## Editing a document setting

Use `CodeField(text:placeholder:hint:error:)` for a short plain text document. It starts at three lines, grows to the editor height, and scrolls on either axis. Tab inserts four spaces.

In a card form, `CodeFieldRow` shows the committed value’s summary. Edit… opens a draft in a sheet. Return adds a line, Escape discards the draft, and Command-Return applies a valid change. Both `validate` and the optional asynchronous `apply` return an inline error message on failure. Returning `nil` from `apply` writes the draft to the binding and closes the sheet.

```swift
Form {
    CodeFieldRow(
        "Configuration", text: $configuration, placeholder: "enabled: true", hint: Text("Use YAML syntax."),
        summary: { $0.isEmpty ? Text("Default") : Text("Custom") },
        validate: validateConfiguration,
        apply: saveConfiguration
    )
}
.formStyle(.cards)
```

## Opening a row in place

Apply the same stable `.drillID(_:)` to a standard row and the inline detail’s `PageHeader`. The row’s artwork and title move into the breadcrumb and return to the row on Back. The page owns the namespace. A missing or offscreen match uses the page transition.

```swift
ListPage(showsDetail: selected != nil, back: { selected = nil }) {
    GroupedList {
        ListGroup("Items", items) { item in
            ListRow(artwork: item.artwork, title: item.name, meta: "", open: { selected = item }) {}
                .drillID(item.id)
        }
    }
} detail: {
    if let item = selected {
        VStack {
            PageHeader(title: "Collection", subject: Text(verbatim: item.name), artwork: item.artwork)
                .drillID(item.id)
            ItemDetails(item: item)
        }
    }
}
.environment(\.pageTitle, Text("Collection"))
```

For a custom row, mark its picture with `.drillElement(.artwork)` and its text with `.drillElement(.title)`, then put `.drillID(item.id)` on the row. With `DrillPage`, use the route value as the row’s ID. The page supplies the header ID from the path and accepts an optional `artwork:` closure alongside `subject:`.

Outside a drill page, apply `.matchedLabel(id:in:isSource:)` to labels with the same ID in your own namespace. In an animated replacement, each label keeps its font and available width as the two crossfade. When both stay mounted, use `isSource: true` on the label that supplies the position and `isSource: false` on the other. Control their visibility with opacity.

At standard density, the rows travel 12 points toward the leading edge, the detail enters from 18 points toward the trailing edge, and the outgoing capsule tabs travel 6 points. The spring response is `1.6 × theme.motion.fold` (0.32 seconds by default) with a damping fraction of 1. The tab crossfade lasts `0.8 × theme.motion.fold` (0.16 seconds). Reduce Motion uses that crossfade for the drill, and a fold duration of zero switches immediately.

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
