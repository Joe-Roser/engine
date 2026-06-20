const std = @import("std");
const Io = std.Io;
const Alloc = std.mem.Allocator;
const shader_path = @import("assets/assets.zig").Shaders.shader_path;

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimise = b.standardOptimizeOption(.{});
    const io = b.graph.io;

    const shader_builder: ShaderBuilder = .init(.{});
    const shader_flag = b.option(bool, "sh", "build shaders") orelse false;
    if (shader_flag) {
        shader_builder.build_dir(io, b.allocator, shader_path ++ "src/", shader_path ++ "out/") catch return;
    }

    const assets = b.createModule(.{
        .root_source_file = b.path("assets/assets.zig"),
    });

    const dlibs = b.dependency("dlibs", .{});
    const sdl = dlibs.module("SDL3");
    const sdl_img = dlibs.module("SDL_image");

    const main_exe = b.addExecutable(.{
        .name = "engine",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimise,
            .imports = &.{
                .{ .name = "SDL3", .module = sdl },
                .{ .name = "SDL_image", .module = sdl_img },
                .{ .name = "assets", .module = assets },
            },
        }),
    });

    b.installArtifact(main_exe);
}

pub const ShaderBuilder = struct {
    pub const Options = struct {};
    pub fn init(o: Options) ShaderBuilder {
        _ = o;
        return .{};
    }

    /// Compiles all shaders from src to destination
    pub fn build_dir(self: *const ShaderBuilder, io: Io, alloc: Alloc, src_dir: []const u8, dst_dir: []const u8) !void {
        _ = self;

        const cwd = Io.Dir.cwd();
        const dir = try cwd.openDir(io, src_dir, .{ .iterate = true });
        var it = dir.iterate();

        try cwd.createDirPath(io, dst_dir);

        while (try it.next(io)) |file| {
            if (file.kind != .file) continue;

            const src = try std.fmt.allocPrint(alloc, "{s}{s}", .{ src_dir, file.name });
            defer alloc.free(src);
            const out = try std.fmt.allocPrint(alloc, "{s}{s}.spv", .{ dst_dir, file.name });
            defer alloc.free(out);

            var cmd = try std.process.spawn(io, .{ .argv = &[_][]const u8{ "glslc", src, "-O", "-Werror", "-o", out } });

            _ = try cmd.wait(io);
        }
    }

    // build a single file
    pub fn build_file(self: *const ShaderBuilder, io: Io, src: []const u8, dst: []const u8) !void {
        _ = self;

        _ = try std.process.spawn(io, .{ .argv = &[_][]const u8{ "glslc", src, "-O", "-Werror", "-o", dst } });
    }
};
