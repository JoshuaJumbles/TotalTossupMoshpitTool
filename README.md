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

An entity has a team, a strength, left- and right-facing art and a damage
overlay. Most cover one cell; some cover more, and count their strength once
per cell. A sheet is one room or two, and the bold line between rooms never
cuts through an entity.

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
