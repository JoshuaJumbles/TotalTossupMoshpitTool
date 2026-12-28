// Draws the Total Tossup Moshpit Tool app icon: a sheet of two rooms, its
// humans in orange and its demons in purple, with one cell selected.
// Background, colours and cream accent match the Unmazing and Bookshelf
// Poster icons, so they sit together as a set.
//
// Usage: swift tools/make-app-icon.swift TotalTossupMoshpitTool/Assets.xcassets/AppIcon.appiconset/AppIcon.png

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size: CGFloat = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

typealias RGB = (r: CGFloat, g: CGFloat, b: CGFloat)

func rgb(_ hex: UInt32) -> RGB {
    (CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255)
}

func mix(_ a: RGB, _ b: RGB, _ t: CGFloat) -> RGB {
    (a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t)
}

func color(_ c: RGB) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [c.r, c.g, c.b, 1])!
}

let backgroundTop = rgb(0x3A1F5C)
let backgroundBottom = rgb(0x1E1438)
let cream = rgb(0xFDF3D8)
/// Each team's colour in the top row and in the bottom row.
let human = (top: rgb(0xFBA052), bottom: rgb(0xF57E45))
let demon = (top: rgb(0x9A45CC), bottom: rgb(0x8638B8))

// The sheet, top row first: H is a human, D a demon. Every pair of
// columns holds one of each, as the last flip needs.
let teams = [
    "HDHD",
    "DHHD",
    "DHHD",
    "DHDH",
]
/// Entities two cells tall, by column and top row. Each stays in one room.
let tall = [(column: 2, row: 0), (column: 0, row: 1), (column: 1, row: 2)]
let selected = (column: 3, row: 0)

// The look, in pixels of the 1024 icon.
let cell: CGFloat = 132
let gutter: CGFloat = 40
let corner: CGFloat = 30
let wallWidth: CGFloat = 20
/// How far the wall runs past the board at each end.
let wallReach: CGFloat = 44
/// The selected cell shrinks to make room for the ring round it.
let selectedInset: CGFloat = 12
let ringOutset: CGFloat = 4
let ringWidth: CGFloat = 14

let pitch = cell + gutter
let origin = (size - (cell * 4 + gutter * 3)) / 2

func rect(column: Int, row: Int, rows: Int = 1) -> CGRect {
    CGRect(
        x: origin + CGFloat(column) * pitch, y: origin + CGFloat(row) * pitch,
        width: cell, height: cell * CGFloat(rows) + gutter * CGFloat(rows - 1)
    )
}

func colour(column: Int, row: Int) -> RGB {
    let isDemon = Array(teams[row])[column] == "D"
    let team = isDemon ? demon : human
    return mix(team.top, team.bottom, CGFloat(row) / 3)
}

let context = CGContext(
    data: nil, width: Int(size), height: Int(size),
    bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!

// Work in top-left coordinates.
context.translateBy(x: 0, y: size)
context.scaleBy(x: 1, y: -1)

// Background: deep purple, slightly darker towards the bottom.
let gradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [color(backgroundTop), color(backgroundBottom)] as CFArray,
    locations: [0, 1]
)!
context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size), options: [])

func tile(_ rect: CGRect, radius: CGFloat, _ fill: RGB) {
    context.setFillColor(color(fill))
    context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.fillPath()
}

for entity in tall {
    tile(rect(column: entity.column, row: entity.row, rows: 2), radius: corner, colour(column: entity.column, row: entity.row))
}
for row in 0..<4 {
    for column in 0..<4 where !tall.contains(where: { $0.column == column && ($0.row == row || $0.row + 1 == row) }) {
        let picked = column == selected.column && row == selected.row
        let inset = picked ? selectedInset : 0
        tile(rect(column: column, row: row).insetBy(dx: inset, dy: inset), radius: corner - inset * 2 / 3, colour(column: column, row: row))
    }
}

context.setStrokeColor(color(cream))
context.setLineCap(.round)

// The wall between the rooms, down the middle.
context.setLineWidth(wallWidth)
context.move(to: CGPoint(x: size / 2, y: origin - wallReach))
context.addLine(to: CGPoint(x: size / 2, y: size - origin + wallReach))
context.strokePath()

// The selection ring.
context.setLineWidth(ringWidth)
let ring = rect(column: selected.column, row: selected.row).insetBy(dx: -ringOutset, dy: -ringOutset)
context.addPath(CGPath(roundedRect: ring, cornerWidth: corner, cornerHeight: corner, transform: nil))
context.strokePath()

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png")
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(output.path)") }
print("Wrote \(output.path)")
