import Foundation

/// Where an entity's strength number is drawn on its art, so the number
/// comes from the entity's strength rather than being part of the drawing.
struct NumberMarker: Codable, Equatable, Sendable {
    /// A spot on the art as fractions of the frame its shape is fitted
    /// into: `x` from the left edge, `y` from the top.
    struct Point: Codable, Equatable, Sendable {
        var x: Double
        var y: Double

        init(x: Double, y: Double) {
            self.x = min(max(x, 0), 1)
            self.y = min(max(y, 0), 1)
        }

        /// The same spot on the art flipped to face the other way.
        var mirrored: Point { Point(x: 1 - x, y: y) }
    }

    /// The spot when the entity faces right.
    var point = Point(x: 0.5, y: 0.5)
    /// The spot when it faces left, for an entity whose left-facing art is
    /// its own drawing. Without one, the right-facing spot is mirrored.
    var leftPoint: Point?
    /// The size as a multiple of `standardSize`.
    var scale = 1.0

    /// The size of a number at scale 1, as a fraction of one grid cell's
    /// side. It is tied to the cell, not the entity, so numbers read evenly
    /// across a sheet whatever each entity's shape.
    static let standardSize = 0.34
    static let scaleRange = 0.4...1.75

    /// The number's size as a fraction of one grid cell's side.
    var size: Double { Self.standardSize * scale }

    /// - Parameter separateDrawings: Whether each facing has art of its
    ///   own, rather than one being the other mirrored.
    func point(facing: Facing, separateDrawings: Bool) -> Point {
        guard facing == .left else { return point }
        if separateDrawings, let leftPoint { return leftPoint }
        return point.mirrored
    }

    /// Moves the number as seen in one facing. With mirrored art the other
    /// facing follows; with separate drawings each facing keeps its own spot.
    mutating func move(to new: Point, facing: Facing, separateDrawings: Bool) {
        switch (facing, separateDrawings) {
        case (.right, _): point = new
        case (.left, true): leftPoint = new
        case (.left, false):
            point = new.mirrored
            leftPoint = nil
        }
    }
}
