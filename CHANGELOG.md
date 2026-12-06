# Changelog

## 0.1.15

- `DetailLabel` names a form row with a line under it saying what the setting does, so related settings can share a card and each keeps its explanation; it takes the form's label style, so its icon sits in the other rows' column
- `MenuPicker` works on a phone: the chosen value in secondary ink with an up and down chevron beside the row's label, opening the system menu with the chosen one checked
- `CapsuleTabs` on a phone takes a slide as `IconTabBar` does: the capsule follows the finger along the row, a release chooses the tab under it, each tab passed ticks, and a tap still chooses; the Mac keeps a button per tab
- `CapsuleSearchField` on a phone spans the width it is given at a touch height, with a search return key, no capitalization or correction, the search field trait, and a clear button the size of a touch
- `IconTabBar` steps away while the keyboard is up instead of riding on it
- a pushed page's bar blurs the content under the whole bar, its title row included, with the system's soft edge, and the first page's bar uses the soft edge too, so content scrolling up fades out under either bar without a line
- `CardsFormStyle` on a phone leaves room between the bar and its first group, which may have no title of its own to space it
- a `ListGroup`'s name on a phone starts where its rows' content starts, as a card's name does

## 0.1.14

- `IconTabBar` counts places from the leading edge, so in a right to left layout a tap or a slide lands on the place under the finger and the capsule sits on it; a slide that wanders away and comes back is still a slide rather than a tap on the place shown, a drag mostly up or down from the bar changes nothing, and the capsule returns without motion when Reduce Motion is on
- a pushed page's swipe back goes back in the layout's direction, waits for a stack inside the page that has pages of its own, and on iOS 26 reads a row of pages from its leading end, so paging back in a right to left layout pages instead of leaving; its back arrow points back in either direction
- `pushedPageBar` keeps its middle clear of the commands the page sends and forgets their room when they go, and draws a `pageBarCenter` too wide or too tall for the room left (as at the largest text sizes) smaller instead of over the ends of the bar
- `PageBar` moves its controls under the title when the row cannot hold both at their natural widths, and lets them scroll sideways when even that row is too narrow, so the bar keeps the full width and never grows past the screen
- `CapsuleTabs` and `CapsuleButtonStyle` grow with Dynamic Type, height and padding together, instead of clipping larger text, and a capsule button whose title wraps grows to hold it
- `CardGroup`, `CardSection`, `CardLabel`, `CardNote` and `FactLine` take their fill, hairline, radius, insets and inks from `theme`; `FactLine` keeps every line of a value of several lines and, as a labeled content, lets VoiceOver reach each control in a value
- `EmptyLine` on a phone is as tall as a phone row and insets itself only outside a card, a cards form or a grouped list

## 0.1.13

- SheerUI builds for iOS 18 and later beside macOS 15; tokens, text roles, `CardsFormStyle`, `CapsuleTabs`, `Figure` and the chart hover take phone values (16 point page inset, 20 point card inset, 26 point card radius, Dynamic Type roles), and a chart reads under a finger as it does under the pointer
- `IconTabBar` puts a phone's places along the bottom as glyphs on the page's own ground: the capsule follows the finger, a release lands on the place under it, a quick throw carries on to the next one, and `reselect:` hears a tap on the place already shown so the app can return it to its first page
- `PageBar` and `pageBar(_:)` give the first page of a phone stack its own bar (title, controls, one meta line) in place of the navigation bar, which folds controls into an overflow menu; the meta line keeps its room when empty, so every such page starts its content at the same height
- `pushedPageBar(title:)` draws a pushed page's bar (back, title or `pageBarCenter(_:)`, and the page's `pageCommands(_:)` as round glyphs whose whole circle answers a tap), so a swipe back moves each bar with its page; the system's swipe back is kept, and on iOS 26 a swipe right inside the first of a row of pages goes back while one on a later page pages back
- `pageBarTitle(_:)` names a pushed page whose subject changes while it is open, and `bottomBar(_:)` pins an action bar under the content, with the system's firm edge on iOS 26 and the page's ground before it
- `CardGroup`, `CardSection`, `CardLabel`, `CardNote` and `FactLine` build a page of grouped cards: rows on the group fill parted by hairlines, a quiet name over each card with an optional action, a note under it, and facts whose values too long for one line move under their names rather than being cut
- `ColorPad` picks any color on a saturation and brightness square over a hue strip with a preview of the result, and `Color.isClose(to:in:within:)` tells when two colors would read as one
- `SettingsNotice` is now `Notice`, with an overload that takes no action; rename calls to it
- `EmptyLine` on a phone stands where a card's rows would be, inset by the card around it

## 0.1.12

- `DonutChart(ledger: false)` draws the ring alone, centered at the width it is given, for a page that already lists the parts beside it
- `chartHighlightedSlot(_:)` shares the palette slot under the pointer between part charts and anything else that lists the same parts, so hovering a ring segment marks its row and hovering the row marks the segment
- `ChartReading` and `ChartLegend` values roll from one number to the next when they change, and a legend following the pointer eases between readings unless Reduce Motion is on
- a page header draws its own ground with a short fade into the room under it, so content scrolling up passes under the title on every visit to the page instead of running through it once the page is shown again; the system's top scroll edge effect, which drew a line under the header, is off under page headers
- a page title's capitals start as far from the top edge as the page's content does from the side
- a drill page no longer clips the root page to the window's bounds after it closes, which cut off the trailing and bottom edges of a page whose content overflows its frame

## 0.1.11

- `MonthCalendar(selection:minimum:maximum:)` takes a `maximum` day: later days cannot be chosen and the next month button stops at its month
- `FormSheet(dismissible: false)` draws no Cancel and ignores Escape, so a window that only finishes, such as a first launch window, can use it
- a pop up in a window too small to hold it lines up with the control's leading edge when the screen has room, and pop ups read leading and trailing from the layout direction, so right to left layouts align from the right
- a pop up opened while accessibility is on exposes its menu rows, captions and selection to VoiceOver and accessibility clients
- stacked and mirrored `SampleChart`s no longer interpolate every series at every other series' dates: 50 series of 1000 staggered points build about 143 thousand points instead of 2.5 million
- `Scatter`, `Sparkbar`, `StateStrip` and `SwimlaneTimeline` draw their marks in one canvas, `Scatter` keeps its nearest point index until its data or size changes, and their accessibility text is formatted only when it is read
- `ActivityCalendar` draws at most 522 weeks ending with the latest day and drops dates that are not finite, so one stray early date cannot stretch it across decades

## 0.1.10

- every chart is one accessibility element: its label is the chart's title (or its summary when it has none), its value is the key reading, and an `AXChartDescriptor` built on demand carries every plotted point, so VoiceOver keeps the audio graph and data table while an accessibility client no longer resolves a label per bar, run or dot; switching between pages of charts takes about 40% less main thread time and its longest stall drops from about 250 ms to 50 ms
- selectable charts (`Sparkbar`, `DotTimeline`) move a focused mark with increment and decrement, announce only that mark, and select it on press
- `DonutChart`, `Waffle`, `CapacityBar` and `RankedBars` read each part's name and value, `DonutChart` includes unused capacity, and expanding `RankedBars` changes what is read
- chart descriptors keep the names a caller gives series, references and forecasts, resolved in the view's locale, and `Scatter` keeps its log scale

## 0.1.9

- `Sparkbar` describes each bar only when an assistive technology reads it, so a 72 bar sparkbar lays out in about 72 ms instead of about 135 ms while accessibility is on
- `TimeRangeControl`'s preset list no longer draws a focus ring around the whole column after a click; the highlighted row still follows the arrow keys

## 0.1.8

- `TimeRangeControl` is one header height capsule showing the selected range; its panel lists the presets with Today and Yesterday beside a month calendar for picking a custom start and end, so a page's tabs and range fit one row
- `SampleChart(valueScale: .binary)` puts memory axes on whole powers of two (0, 4, 8, 12, 16 GB), and the top value label no longer clips
- add `ChartReading` for a value with its denominator after a slash in secondary ink, and `ChartFact` for at most two short facts under it; `ChartFrame` and `Figure` take them and space a title, its reading and its facts 6, 4 and 16 points apart
- `SampleChart(peak: true)` marks each series' highest point with a dot whose tooltip gives its time and value

## 0.1.7

- charts are redrawn as one system: `ChartFrame` holds a title, the current value with its denominator, a detail line, a legend, and a fixed height plot that keeps its height while loading, empty, or failed; `.card` puts it on a soft card
- `SampleChart` draws each series as one path in a canvas, with nice value ticks, time ticks that hold across months and daylight saving, a crosshair and tooltip, references, event markers, forecasts, `.area`, `.mirrored`, and `.mirroredStacked(below:)`; a 14 series by 2000 point chart renders in about 11 ms instead of about 580 ms
- `SampleChart` without an explicit `height` uses the density’s chart height (96 pt for compact, 160 pt for regular, and 189 pt for comfortable)
- `SampleChart.legendTable(columns:values:)` lists each series with value columns, and clicking a row hides or shows the series without rescaling the plot
- `ChartPalette` has fixed light and dark hues, a sequential ramp, and `otherSlot` for the series that sums what a chart leaves out
- charts on one page share a hover moment through `chartHoverScope()`, and dragging across a time chart selects a span through `chartBrushScope(onSelect:)`; each form has one hover region, so pages of charts scroll without hit testing every mark
- add `TimeRangeControl` for preset and custom time ranges, and `TimeAxis` with `TimelineLane` and `TimelineLaneGroup` for one timeline per row of a list under a shared axis
- add `StateStrip`, `SwimlaneTimeline`, `DotTimeline`, `HorizonRows`, `Sparkbar`, `WeekHeatmap`, `ActivityCalendar`, `Raincloud`, `Scatter`, `DivergingBars`, `Waffle`, `DonutChart`, and `RankedBars`
- `Figure` has a key figure form with a denominator, a change badge whose tone follows the metric's polarity, and a full width sparkline with baseline and average guides; `Figures` spreads a short row across the full width
- `CapacityBar` is thicker and `CapacityLegend` flows in up to four columns
- chart accessibility is built when an assistive technology asks for it, with `AXChartDescriptor` for `SampleChart`, instead of formatting every point on every update
- add `.pageInsertion()` and `.switching(_:)` transitions; a `TabbedPage` cross fades its tabs and slides the selection mark
- add `popUpPlacement(edge:alignment:)` to choose the edge and alignment a control's pop up opens on
- `MenuBarPanel` takes a `width`, and `Metrics.menuPanelWidth` is public
- a matched label keeps its width while it moves between a row and a header

## 0.1.6

- a pop up lines its edge up with the control that opened it, leading to leading or trailing to trailing, instead of lining its row text up with the control's text
- `MenuCapsule` and `MenuPicker` on a floating page header take the header controls' height and Liquid Glass; elsewhere they keep the row control height and fill
- rows in a group card and figures no longer draw a fill on hover or press: hover brightens their secondary text and reveals row commands, a press dims the row, and only the selection keeps a fill; `Theme.Palette.rowHover` and `rowPressed` are removed
- the plain `MenuBarPanel` style is the default: one opaque surface with hairlines between sections, section names in secondary ink, rows aligned with their section names, and `.cards` for the earlier look
- pop ups in a window too small to hold them open toward the side the screen has room on and never cover the menu bar
- `MenuBarCommands` fills the panel width so a `Spacer` in its content pushes trailing commands to the edge
- a `GroupedList` or `.cards` form inside a `GroupedList` joins the outer list's scroll and inset as more groups instead of scrolling inside it, and a form that scrolls by itself fades under a floating header like a list
- content scrolling under a floating page header fades at its edge in a `SidebarWindow` too, where the transparent title bar used to drop the edge effect and let rows run under the header's controls
- a sidebar's first row never rises above `Metrics.sidebarTop`, so a window without a title bar keeps clear space under its window controls; it still lines up with the page header when that sits lower
- a pop up or `ViewerSheet` lays out its menus, lists, and forms as its own surface instead of inheriting the floating header or grouped list of the control that opened it

## 0.1.5

- drill titles crossfade at their leading edge, preserving each title’s truncation as artwork scales between the row and header. Use `.matchedLabel(id:in:isSource:)` to match labels in a shared namespace
- add `CodeField` for short code documents and `CodeFieldRow` for editing a document setting in a sheet with validation and asynchronous apply
- rows inside a group card take quieter states of their own (`Theme.Palette.rowHover` and `rowPressed`), a step apart from each other and from the selection, and their fill keeps 6 points of the card around it
- page titles and the sidebar’s first row share the `Metrics.pageTop` placement, with scrolling content starting below the taller floating header
- tabbed list headers center their counts and commands on the capsule tabs through drill navigation
- `ListPage` and `DrillPage` share a directional transition, keep the list’s scroll position on Back, and crossfade under Reduce Motion. Use `.drillID(_:)` to match a row’s artwork and title to the breadcrumb
- `CircleMenu` uses the header’s shared Liquid Glass on macOS 26 and later and the circle button fill on earlier systems
- pop ups use the same spring to open and close and respect Reduce Motion
- add `MenuNote`, a wrapping caption aligned with menu rows
- opening a pop up moves accessibility focus into the panel, where VoiceOver can read captions and activate menu rows
- pressing a confirmation button with VoiceOver or its keyboard shortcut runs the answer and dismisses the card
- tabs and tab accessories stay disabled while the selected page asks a question
- `toastHost(placement:)` places toasts at the top, bottom, or any corner of the key window, with bottom center as the default
- `ToastPlacement` has string raw values so an app can store the chosen placement
- card form rows keep their height when a capsule control changes to text
- window controls keep their position when switching pages changes the window title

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
