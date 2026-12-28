# TotalTossupMoshpitTool

A content tool for the tabletop game Total Tossup Moshpit: lay out 4×4 sheets
of humans and demons, keep a library of the entities that go on them, and
export both as graphics and data.

iOS app for iPhone and iPad (SwiftUI, iOS 18+).

## The sheet

A sheet is a 4×4 grid. Four coin flips pick a cell: the first two choose the
row (`00` at the bottom, `11` at the top) and the last two choose the column
(`00` on the left, `11` on the right). The last flip always decides between a
human and a demon, so each row is two side-by-side pairs holding one of each.

The pairs are shaded in a checkerboard. A shaded pair is filled with short
dashes scattered at every angle, in a dim ink; the pattern is generated, and
is the same every time a sheet is drawn or exported.

The board labels each pair rather than each cell, with the first three flips
written as `O` for 0 and `X` for 1: `OOO` is the bottom left pair, `OOX` the
bottom right and `XXX` the top right. The label sits in the middle of the line
between the pair's two cells, which breaks for it, and the last flip picks the left or
right side. Warnings name a cell the same way, as `OOX left`. Exported data
keeps the four flips as `0` and `1`.

An entity has a team, a strength, left- and right-facing art and a damage
overlay. Most cover one cell; some cover more, and count their strength once
per cell. A sheet is one room or two, and the bold line between rooms never
cuts through an entity.

## Board layouts

A sheet is always a 4×4 grid, and only those 16 cells can be the result of
the coin flips. A sheet's layout can add a buffer one square deep around the
grid for large entities to hang over its edge:

- **Compact**: the grid alone.
- **Tall**: a buffer row above and below, suiting a playing card.
- **Square**: a buffer on all four sides.

An entity must keep at least one square on the grid. The pair, strength and
room rules count only the grid cells it covers, so a strength 6 entity half
off the board counts 12. Every square is worth 3 HP wherever it is, and the
two teams must have the same HP, so they must hang the same number of squares
over the edge.

## Facing

An entity is drawn and shaped facing right. Facing left, everything about it
is mirrored: its art, its damage markings and its shape, so an L-shaped
entity covers the mirrored cells. The shape mirrors inside its bounding box,
so the anchor cell stays put. Flipping an entity on a sheet removes whatever
its mirrored shape lands on, as placing it there would.

One drawing is enough. An entity that should not be mirrored can have a
left-facing drawing of its own, drawn to the mirrored shape.

## Balance

Once every cell is filled, the editor shows how the sheet plays: the humans'
chance of winning it, the average number of rounds, and under the figures the
range nine plays in ten fall in and the time that takes at Total Tossup Live's
pace of 11 seconds a round. The figures follow a drag as it happens. The
chance turns orange more than 5 points from even.

A round is four flips landing on one cell, whose entity marks the other
team's squares in its room, one mark for each point of strength. Every square
takes two wounds before any is knocked out by a third, and the weakest go
first. A knocked-out cell the flips land on is a strength 1 attack by the
other team. The menu beside the figures chooses how many knockouts lose the
sheet, from the first up to six.

The figures are exact, not sampled. All that matters about a position is how
many marks each team has taken in each room, so which enemy an attacker
chooses to mark changes nothing, and neither does where an entity stands
within its room. A square hanging off the grid adds health to its entity's
room but never attacks. With two rooms and five or more knockouts to lose,
each team can lose every square of a different room and leave nobody able to
finish; the editor says how often that happens, and the chance shown is then
the humans' share of the plays that do end.

## Shadows

Art is lifted off the board by a dark shadow cast down and to the right, with
a white halo around the art and its shadow together, so an entity stands clear
of a patterned cell. The shadow's edge is slightly soft and the halo's fades
out over more. In dark mode the two swap, to a white shadow inside a black
halo; exported images always use the light look. The app draws both; the art itself should have neither.
The shadow falls the same way whichever way the entity faces, and its size is
a share of a grid cell, so every entity on a sheet is lifted alike.

## Strength numbers

An entity's strength can be drawn onto its art by the app, so the art itself
carries no number and a change of strength needs no new drawing. On the
entity's screen, turn on Draw on Art, drag on the preview to place the number
and size it with the slider under the preview.

The spot is kept as a fraction of the art's frame. When one facing is the
other's art mirrored, the number moves to the mirrored spot and still reads
the right way round. An entity with a drawing for each facing has a spot for
each. The size is a share of one grid cell, 0.34 of its side at the standard
size, so numbers match across a sheet whatever each entity's shape.

Entities whose art has the number drawn in are left as they are until Draw on
Art is turned on.

## Exports

A sheet exports as a PNG and a JSON file. The JSON (`total-tossup-moshpit.sheet`,
version 2) holds:

- `layout`: `compact`, `tall` or `square`, and under `grid` the rows and
  columns of buffer that layout adds on each side.
- `rooms`: the room, 0 or 1, of every cell, keyed by its four coin flips.
- `placements`: each entity put down, with its `anchor` cell (the bottom-left
  corner of its shape), its `facing`, the grid cells it covers, and
  `squaresOffGrid`, how many of its squares hang over the edge. An anchor in
  the buffer has a row or column of -1 or 4 and no `flips`.
- `entities`: the team, strength and shape of each entity used, so a sheet
  can be read without the library. No art is included.
- `totals`: `strength` per team and per room, and `health` per team.

Version 1 had no layouts: it lacked `layout`, the buffer sizes,
`squaresOffGrid` and `health`, and kept the strength totals directly under
`totals`.

The entity library exports as a zip holding `library.json`
(`total-tossup-moshpit.library`, version 1), an `art` folder and a `damage`
folder. Each entity in the manifest gives the paths of its left and right art
and its damage SVG. Entity ids are the same in both exports.

A shape is a list of offsets from its anchor: `rows` counts up and `columns`
counts right. It describes the entity facing right. A placement facing left
covers the mirrored shape, column offset `c` becoming `columns - 1 - c`; its
`cells` in a sheet export already allow for that.

An entity with a strength number drawn on its art has a `number` in both
exports: `x` and `y` give the number's centre when the entity faces right, as
fractions of the shape's bounding box from its left and top edges, and `size`
is the height of its type as a fraction of one grid cell's side. Facing left
the centre is at `1 - x`, unless `left` gives a spot of its own. Sheet images
have the number drawn in; the art in a library export does not.

## iCloud sync

Entities and sheets sync through the private iCloud database of whoever is
signed in on the device (container
`iCloud.com.joshuajumbles.TotalTossupMoshpitTool`). If iCloud cannot be set
up, the app keeps working from the store on the device. The cloud icon on
each tab shows the state; tap it for details and a report to share.

Debug launch arguments: `-seedSampleEntities YES` replaces the library with
sample data and keeps it off iCloud; `-debugSimulateImport YES` renames a
sheet from another context after five seconds to exercise the screen refresh.

## App icon

The icon is a sheet of two rooms in the sunrise palette shared with the
Unmazing and Bookshelf Poster icons: humans in orange, demons in purple, a
cream wall down the middle and a cream ring on the selected cell. It is
drawn by a script, so change the script and run it again rather than
editing the image:

```bash
swift tools/make-app-icon.swift TotalTossupMoshpitTool/Assets.xcassets/AppIcon.appiconset/AppIcon.png
```

## Roadmap

1. Project bootstrap
2. Core model and layout rules
3. Entity library
4. Sheet editor
5. Rooms and layout warnings
6. Sheet browser
7. Export of sheets and the entity library
8. iCloud sync
9. Visual polish

## Workflow

Changes land through pull requests from branches named for their purpose,
such as `feat/add-entity-library`. Screenshots for pull requests live on the
`pr-media` branch.
