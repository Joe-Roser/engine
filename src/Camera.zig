const linalg = @import("linalg.zig");

const Vec2Safe = linalg.Vec2Safe;

const Camera = @This();

position: Vec2Safe,
zoom: Vec2Safe,

pub const empty: Camera = .{ .position = .{ 0, 0 }, .zoom = .{ 1, 1 } };
