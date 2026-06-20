const std = @import("std");

pub const Countdown = struct {
    remaining: f32,

    pub fn init(milliseconds: f32) Countdown {
        return .{ .remaining = milliseconds };
    }
    pub const zero: Countdown = .{ .remaining = 0 };

    /// Ticks a countdown
    /// If the countdown ends, returns true, and the extra time will be returned in the argument
    pub fn update(self: *Countdown, decrease: *f32) bool {
        if (decrease.* < self.remaining) {
            self.remaining -= decrease.*;
            return false;
        } else {
            decrease.* -= self.remaining;
            return true;
        }
    }
};

/// A strictly positive duration in seconds
pub const Duration = struct {
    length: f32,

    pub fn fromSeconds(seconds: f32) Duration {
        return .{ .length = seconds };
    }
};
