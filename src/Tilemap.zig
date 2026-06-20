const std = @import("std");
const linalg = @import("linalg.zig");
const Animation = @import("Animation.zig");
const Collider = @import("Collider.zig");

const Vec2 = linalg.Vec2;
const Vec2u = linalg.Vec2u;

const Tilemap = @This();
pub const Tile = packed struct {
    collide: u1,
    texture: u7,
};

offset: Vec2,
tiles: []const Tile,
size: Vec2u,
tile_size: Vec2,

tile_atlas: []const Animation.Frame,

pub inline fn getTile(self: *Tilemap, xy: Vec2u) Tile {
    return self.tiles[xy[0] + xy[1] * self.size[0]];
}

pub inline fn toTileSpace(self: *Tilemap, xy: Vec2) !Vec2u {
    const continuous = (xy + linalg.scalarMul(self.tile_size, 0.5) - self.offset) / self.tile_size;
    if (continuous[0] < 0 or continuous[1] < 0) return error.Negative;
    return @floor(continuous);
}

pub fn hit(self: *Tilemap, other: Collider) bool {
    // Alg
    // convert to tile space
    // check the tiles intersected by the collider

    const tile_space_max = self.toTileSpace(other.to) catch return false;
    const tile_space_min = self.toTileSpace(other.from) catch .{ 0, 0 };
    if (self.size[0] < tile_space_min[0] or self.size[1] < tile_space_min[1]) return false;

    var y: u32 = tile_space_min[1];
    while (y <= tile_space_max[1]) : (y += 1) {
        var x: u32 = tile_space_min[0];
        while (x <= tile_space_max[0]) : (x += 1) {
            if (self.getTile(.{ x, y }).collide == 1) return true;
        }
    }

    return false;
}
