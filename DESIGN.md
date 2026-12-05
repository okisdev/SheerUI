# SheerUI design

What every surface drawn with SheerUI keeps true, and why. The Mac's values live in `Tokens.swift` and `Theme.swift`; this file holds the rules that decide how a phone surface is built from them. A product's own design file overrides a rule here by naming it.

## Principles

1. **The content is the brightest thing on screen.** The ground is plain (white, true black in dark), groups are a faint fill on it, and chrome recedes, because a surface that competes with its content makes both harder to read.
2. **Liquid Glass serves what floats, never what rests.** Glass is for the system bar's controls and anything that moves over content; cards, rows, the tab bar and pickers at rest are drawn flat, because glass on resting content reads as decoration and blurs what it should frame.
3. **Nothing moves by itself.** A control, note or value that appears later takes space reserved for it or replaces something of the same size: a warning line is always there, an action that only sometimes applies is shown dimmed, a preview reserves its largest state. Content that jumps when a choice changes makes the person lose their place.
4. **Show the result, not a rule about it.** Where a choice changes how something looks, a live preview sits above the choices and the choices get short names, because a preview explains three options better than three sentences.
5. **An explanation sits under what it explains, once.** A sentence that changes a decision goes directly under the control it is about; a separate block that explains controls listed elsewhere is restructured so each explanation joins its controls.
6. **Say it shorter or not at all.** A footer is one sentence in caption size, and only where the person would decide differently without it; most sections need none.
7. **A redesign reshapes data, never drops it.** Every state, figure, place and address a surface showed is still shown after it is redesigned, moved into the row's meta line or a detail rather than removed, because the data is what the person opened the surface for and a cleaner look bought by hiding it is a loss.
8. **One kind of thing, one shape.** Rows of one kind have the same number of lines and their values in the same place, because a list that mixes one, two and three line rows reads as broken.

## Phone

### Places
- `IconTabBar` holds three to five places as glyphs on the page's ground: no band, no labels, no glass. The chosen place sits on a filled capsule.
- The capsule follows a finger sliding along the bar, the glyph under it lights and ticks, and the page changes only when the finger lifts, so sliding never flips pages underneath the person.
- A release lands on the place under the finger; a quick throw carries on to the next place in its direction and never further. Taps and slides are one gesture, because a button under a slide fires on release and undoes it.
- Every place keeps its view once visited, and a tap on the place already shown returns it to its first page.

### Bars and scrolling
- Pages under a tab bar take its height as scroll content and indicator margins, so the last row scrolls clear of it.
- Content passing under the system bar is blurred by the system's soft scroll edge, clear and untinted, fading out below the bar; the bar draws no background of its own, so nothing ends on a line, and no material tints what passes under it. Content dissolves into the tab bar through a short fade of the ground.
- Every page of a stack draws its own bar, `pageBar` on the first and `pushedPageBar` on the rest, because a system bar shown on one page and hidden on the next slides its back button out during a swipe back.
- A pushed page's title sits in the middle of its bar at the third title size; a page has no large title.

### Cards and rows
- A card is the group fill (text color at 4 percent in light, white at 11 percent on black) with 26 point corners, the phone's own rounding.
- Content starts 20 points in from a card's edge; a block taller than one row (a preview, a grid) takes the same 20 above and below.
- A row is 50 points tall with its padding. Its divider starts where its text starts and never runs under its icon.
- A row's icon is title 3 in a 28 point column, so titles start on one line whatever the glyph.
- A row's value stays on one line beside its label and shrinks a little before it would wrap.
- A section's name, when the grouping does not already say it, is a quiet subheadline in secondary ink starting where the card's content starts. A page whose groups are obvious shows none.
- A footer is caption size, inset like the section name.

### Choices
- Two or three short options: `CapsuleTabs` beside its label, the label above it where both do not fit, never a system segmented control.
- More options, or long names: a row that shows the chosen value with an up and down chevron and opens a menu. Never an inline or wheel picker inside a card.
- Looks that are judged by eye: tiles that each draw the result, the chosen one on the selected fill.
- A color: `ColorPad`, a square of saturation and brightness for the hue chosen on a strip below it, under a preview drawn in the color. It opens in place under its row; its last line, a warning on the left and the way back to the default on the right, keeps one height.

### Rows that open in place
- A row that opens content under it does so on a 200 ms spring with no bounce, and the rows below move with it, because form rows keep their own identity rather than their position.

### Notices
- `Notice` says what the page or its subject needs said before its content: a glyph and one sentence on a tint of its tone, as round as the cards, with at most one action. A sample state, a device that needs attention and an update waiting are notices; a message inside a form row is not.

## Before calling a phone surface done
- Looked at on a device, in light and dark, scrolled under both bars and to its end.
- Every choice changed once: nothing on the page moved except what the choice is about.
- Every footer and description deleted in turn and kept only where a decision changes without it.
