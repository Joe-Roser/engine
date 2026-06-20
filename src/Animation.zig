const std = @import("std");
const time = @import("time.zig");
const linalg = @import("linalg.zig");
const Renderer = @import("Renderer.zig");

const Countdown = time.Countdown;
const Duration = time.Duration;
const Vec2 = linalg.Vec2;

const Animation = @This();

pub const Frame = struct {
    texture_index: u32,
    texture_scale: Vec2,
    texture_offset: Vec2,
};

instance: *Renderer.QuadRenderInstance,

frames: []const Frame,
framerate: Duration,
next_frame: Countdown = .zero,
playback_speed: f32,
frame_idx: u8 = 0,
loop: bool,

pub fn start(self: *Animation) void {
    self.frame_idx = 0;
    self.next_frame = .{ .remaining = self.framerate.length };
    self.updateFrame();
}

pub fn update(self: *Animation, dt: f32) bool {
    var delta = dt * self.playback_speed;
    if (!self.next_frame.update(&delta)) return false; // If the countdown doesn't end
    if (self.frame_idx != self.frames.len - 1) { // If its not the last frame
        self.frame_idx += 1;
        self.updateFrame();
        self.next_frame = .{ .remaining = self.framerate.length - delta };
        return false;
    }
    if (!self.loop) return true; // If the countdown finished, its the last frame and its not a loop, end.

    // If the countdown finished, its the last frame, but its a loop, restart
    self.frame_idx = 0;
    self.updateFrame();
    self.next_frame = .{ .remaining = self.framerate.length - delta };
    return false;
}

pub fn changeFrame(self: *Animation, frame: Frame) void {
    self.instance.texture_index = frame.texture_index;
    self.instance.texture_scale = frame.texture_scale;
    self.instance.texture_offset = frame.texture_offset;
}
inline fn updateFrame(self: *Animation) void {
    self.changeFrame(self.frames[self.frame_idx]);
}
