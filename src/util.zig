const std = @import("std");
const sdl = @import("SDL3");

pub const Error = error{
    SDLInternalError,
    NullPtr,
    NoSwapchain,
};

pub fn checkValue(b: bool) Error!void {
    if (b) return;
    std.debug.print("{s}\r\n", .{sdl.SDL_GetError()});
    return Error.SDLInternalError;
}

pub inline fn todo() noreturn {
    @compileError("TODO: Code not finished");
}
