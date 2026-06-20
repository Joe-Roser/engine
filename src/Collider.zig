const std = @import("std");
const linalg = @import("linalg.zig");
const Renderer = @import("Renderer.zig");

const Vec2 = linalg.Vec2;

const Collider = @This();

from: Vec2,
to: Vec2,

pub fn fromPositionScale(position: Vec2, scale: Vec2) Collider {
    return .{
        .from = position - linalg.scalarMul(scale, 0.5),
        .to = position + linalg.scalarMul(scale, 0.5),
    };
}

// AABB Collision detection
pub inline fn hit(self: Collider, other: Collider) bool {
    return self.from[0] < other.to[0] and
        self.to[0] > other.from[0] and
        self.from[1] < other.to[1] and
        self.to[1] > other.from[1];
}

pub fn move(self: *Collider, xy: Vec2) void {
    self.from += xy;
    self.to += xy;
}

pub fn toInstane(self: Collider) Renderer.QuadRenderInstance {
    return .{
        .scale = self.to - self.from,
        .position = linalg.scalarMul(self.to + self.from, 0.5),
        .colour = .{ 0, 0.2, 0, 0.3 },
    };
}
