# Changelog

## 0.1.4

- every page's header floats the same way: `Page` and `DrillPage` keep their content scrolling under a header that sits as far from the bar's foot as from the sheet's top (`Metrics.barInset`), and the sidebar's first row lines up with that header in the content's density
- the title bar's round buttons take glass on macOS 26
- a resizable `FloatingPanel` shows a grip in its top leading corner while the pointer is on it
- on macOS 26 everything that floats takes Liquid Glass (action bar, toasts, the floating panel's capsule, `ActionCapsule`); pop ups and questions keep the sheet under their content with a glass edge so they stay legible over anything, including other glass; earlier systems keep the sheet with a hairline and a shadow
- `ListPage` content scrolls under its header, which floats over a firm scroll edge; the header's round buttons, capsule tabs and search field take glass together there, and a focused search field keeps its fill
- the floating panel's capsule flows into its panel and back on macOS 26
- add `concentricBackground(_:radius:)`, a fill whose corners follow its container's
- menus open in a panel of the library's own instead of an AppKit menu: rows with hover and selection fills, `MenuItem` for a mark, detail line or trailing value, `MenuDivider`, arrow keys and Return, and a panel that opens toward the side with room and follows its content's size; `PopUpPanel` opens any content the same way
- add `MonthCalendar`, a month of days to pick one from
- add `ConfirmCard` and `.confirmCard(isPresented:title:message:actions:)`, a question asked inside the window instead of a system alert
- `rowTrailing()` marks a custom row's trailing values so they give way to its commands on hover; `rowGlyph` buttons take the row's round command style
- a soft capsule for a destructive button sets its title in the danger color
- controls inside a static row stay reachable to VoiceOver
- add `KeyCaps`, a shortcut written out one cap per key for pages that teach shortcuts
- button rows take keyboard focus and open with Return or Space
- add item, button and static roles to `ListRow`, keep keyboard focus on the list, and support flat groups with `theme.groups = .plain`
- add `FloatingPanel`, a capsule at the bottom trailing corner that grows into a panel from that corner, for work kept beside the page such as a draft; `FloatingPanel(isExpanded:size:minimumSize:)` binds a size the person drags from the leading and top edges
- brighten row and tab text on hover, fade row commands over the trailing value, and slide the selection as tabs change, while sidebar selection moves without animation. tabs grow and shrink when opened and closed
- add `TabStrip` and an optional title bar to `SidebarWindow`, with tabs that share the available width and close on a middle click
- show optional counts beside `CapsuleTabs` titles
- keep the traffic lights and the space reserved for them fixed across densities, and honor explicit chart heights and search field widths
- set colors, fonts, corners, density and motion across the library with `.theme(_:)` at the root
- add avatars and stacks, fact tags, keyboard hints, a floating action bar and page summaries that wrap around inline views
- `GroupedList.selection(_:order:)` moves through rows across groups with the arrow keys, scrolls the selection into view and opens the selected row with Return
- the file browser's open commands and the disclosure button's label in every language

## 0.1.3

- add `SidebarWindow`, a sidebar on the window's material beside content on the inset sheet, with a draggable top strip and a minimum size
- `SidebarWindow(sidebarWidth:)` takes `.fixed`, `.fixed(_:)`, `.resizable` or `.resizable(ideal:range:)`; a resizable sidebar is dragged by its edge under a column resize pointer, shows a short grabber only while the pointer is on it, returns to its ideal width on a double click, and remembers its width per window
- add `SidebarList`, sidebar rows parted by space that the arrow keys move through
- `CapsuleButtonStyle` takes a weight (`plain`, `prominent`, `ink`) and a size; `.capsule(size:)` and `.inkCapsule` join `.capsule` and `.prominentCapsule`
- `FormSheet` finishes with an ink capsule, since ink fills only the command that completes a task
- `CapsuleTabs` takes a VoiceOver label, read as one picker, and a size
- `ListGroup` titles are `Text` with `LocalizedStringKey` overloads; a string is still shown as is
- `ListRow` takes `selected:` and a custom content builder, keeping its hover commands and Return or Space to open
- `ViewerSheet` titles are `Text` with `LocalizedStringKey` overloads, and it takes an optional `width:`
- the library's own words in Arabic and Hindi, for 13 languages

## 0.1.2

- add `SampleChart`, `ChartSeries` and `ChartPalette` for bars over time, stacked or mirrored around zero, with a hover tooltip and an optional fixed span that ends at the newest sample
- add `Figures` and `Figure` for a grid of headline numbers, each optionally a button
- add `Meter`, `ShareBar`, `CapacityBar` and `CapacityLegend` for levels and how a total splits into parts, folding parts beyond eight into one neutral segment
- add menu bar status items (`MenuBarLabel`, `MenuBarStack`, `MenuBarLevel`, `MenuBarBattery`) that keep their width as readings change, and the popover parts (`MenuBarPanel`, `MenuBarSection`, `MenuBarHeadline`, `MenuBarReadings`, `MenuBarRow`, `MenuBarTable`, `MenuBarColumns`, `MenuBarFootnote`, `MenuBarCommands`)
- add `TabbedPage`, which keeps each tab's view once opened and shows `CapsuleTabs` above them
- every menu bar part that takes a title takes a `Text` or a `LocalizedStringKey`; `MenuBarTableRow` also takes a name as is
- `ListGroup` takes its rows' data and builds only the rows on screen
- `Artwork` gains `.file(URL)` for the system icon of a file or app, and `.image(URL, fallback:)` for a picture by address
- `LogView` takes a `highlight:` closure to color a line's message
- `ListRow` drops its meta line when the meta is empty
- selected and prominent controls follow the view's `.tint` instead of the app accent color
- `CapsuleTabs` and `TabbedPage` respect reduce motion
- `SidebarRow` reads its title to VoiceOver
- `windowChrome()` keeps the window controls in place when the title changes or AppKit rebuilds the title bar
- the battery's spoken label in all 11 languages

## 0.1.1

- add `StepRow` and `StepState` for a job the person watches: the state as a mark in a fixed leading column (an empty ring, live dots, a check, an exclamation mark), so titles stay aligned as steps advance, then the elapsed seconds and at most one command for a failed step
- `FormSheet` puts its title on the same 28 point corner as a page header and its footer 28 from the bottom, so every form sheet lines up with the window's pages and viewer sheets
- `FormSheet` takes a `cancel:` title for sheets whose way out is not Cancel, such as Later
- the step states and elapsed seconds in all 11 languages

## 0.1.0

first release of the swift package for macos 15 and later.

- window chrome, sidebar rows and the page sheet
- page header, `Page`, `DrillPage` and `ListPage` with commands sent from nested views
- grouped lists, capsule and circle controls, capsule tabs and search
- menus built on `PopUpMenu` (`CircleMenu`, `MenuCapsule`, `MenuPicker`), which open on click on macos 27
- card forms, form and viewer sheets, empty and loading states, toasts
- file browser, log view and artwork
- caller titles as `Text` with `LocalizedStringKey` overloads; the library's own words in 11 languages
