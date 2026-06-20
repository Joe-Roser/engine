const std = @import("std");

const assets = @import("assets");
const sdl = @import("SDL3");

const Animation = @import("Animation.zig");
const Camera = @import("Camera.zig");
const Collider = @import("Collider.zig");
const linalg = @import("linalg.zig");
const Vec2 = linalg.Vec2;
const Vec4 = linalg.Vec4;
const Renderer = @import("Renderer.zig");
const Tilemap = @import("Tilemap.zig");
const util = @import("util.zig");
const checkValue = util.checkValue;
const NullPtr = util.Error.NullPtr;

pub fn main(init: std.process.Init) !void {
    try checkValue(sdl.SDL_Init(sdl.SDL_INIT_VIDEO));
    defer sdl.SDL_Quit();

    const window = sdl.SDL_CreateWindow("Hello there", 1000, 1000, 0) orelse return NullPtr;

    var r = try Renderer.init(window);

    // try debugScene(init.io, &r);
    try tilemapScene(init, &r);
}

fn debugScene(io: std.Io, r: *Renderer) !void {
    var camera = Camera{ .position = .{ 0, -0.5 }, .zoom = .{ 1, 1 } };
    r.camera = &camera;
    var wasd: [4]f32 = .{0} ** 4;
    var hitboxes = false;

    const texture_names = .{assets.samurai_path};
    var textures: [1]*sdl.SDL_GPUTexture = undefined;
    try r.loadGPUTextures(&texture_names, &textures);

    r.textures[r.num_textures] = textures[0];
    r.texture_bindings[r.num_textures] = .{ .sampler = r.sampler, .texture = textures[0] };
    r.num_textures += 1;

    var samurai = Renderer.QuadRenderInstance{};
    const samurai_speed = 0.3;

    const samurai_animation_frames = [_]Animation.Frame{
        .{ .texture_index = 1, .texture_scale = .{ 1.0 / 6.0, 1.0 / 8.0 }, .texture_offset = .{ 0.0, 0.0 } },
        .{ .texture_index = 1, .texture_scale = .{ 1.0 / 6.0, 1.0 / 8.0 }, .texture_offset = .{ 1.0 / 6.0, 0.0 } },
        .{ .texture_index = 1, .texture_scale = .{ 1.0 / 6.0, 1.0 / 8.0 }, .texture_offset = .{ 2.0 / 6.0, 0.0 } },
    };
    var samurai_animation = Animation{
        .instance = &samurai,
        .frames = &samurai_animation_frames,
        .framerate = .fromSeconds(0.5),
        .loop = true,
        .playback_speed = 1,
    };
    samurai_animation.start();

    var samurai_collider = Collider.fromPositionScale(samurai.position, samurai.scale);

    const wall = Renderer.QuadRenderInstance{
        .texture_index = 0,
        .position = .{ 0, -1 },
        .scale = .{ 2, 0.5 },
    };
    const wall_collider = Collider.fromPositionScale(wall.position, wall.scale);

    var last_time = std.Io.Timestamp.now(io, .real);
    mainloop: while (true) {
        const frame_start = std.Io.Timestamp.now(io, .real);
        const dt = @as(f32, @floatFromInt(last_time.durationTo(frame_start).toMicroseconds())) / 1_000_000;
        last_time = frame_start;

        var event: sdl.SDL_Event = undefined;
        while (sdl.SDL_PollEvent(&event)) switch (event.type) {
            sdl.SDL_EVENT_QUIT => break :mainloop,
            sdl.SDL_EVENT_KEY_DOWN => switch (event.key.scancode) {
                sdl.SDL_SCANCODE_W => wasd[0] = 1,
                sdl.SDL_SCANCODE_A => wasd[1] = 1,
                sdl.SDL_SCANCODE_S => wasd[2] = 1,
                sdl.SDL_SCANCODE_D => wasd[3] = 1,
                sdl.SDL_SCANCODE_H => hitboxes = !hitboxes,
                sdl.SDL_SCANCODE_C => camera.position = Vec2{ 0.5, 0 } + camera.position,
                else => {},
            },
            sdl.SDL_EVENT_KEY_UP => switch (event.key.scancode) {
                sdl.SDL_SCANCODE_W => wasd[0] = 0,
                sdl.SDL_SCANCODE_A => wasd[1] = 0,
                sdl.SDL_SCANCODE_S => wasd[2] = 0,
                sdl.SDL_SCANCODE_D => wasd[3] = 0,
                else => {},
            },

            else => {},
        };

        // Movement and collision
        const direction = Vec2{ wasd[3] - wasd[1], wasd[0] - wasd[2] };
        const mag = linalg.magnitude(direction);
        if (mag != 0) {
            const position_change = linalg.scalarMul(direction, samurai_speed * dt / mag);

            var new_collider = samurai_collider;
            new_collider.move(position_change);
            if (!new_collider.hit(wall_collider)) {
                samurai.position = position_change + samurai.position;
                samurai_collider = new_collider;
            }
        }

        _ = samurai_animation.update(dt);
        try r.queueInstance(wall);
        try r.queueInstance(samurai);

        if (hitboxes) {
            try r.queueInstance(samurai_collider.toInstane());
            try r.queueInstance(wall_collider.toInstane());
        }

        try r.renderFrame();
    }
}

fn tilemapScene(init: std.process.Init, r: *Renderer) !void {
    var camera = Camera{
        .position = .{ 0, 0 },
        .zoom = .{ 0.5, 0.5 },
    };
    r.camera = &camera;
    const camera_speed = 1;

    var sprite = Renderer.QuadRenderInstance{
        .scale = .{ 0.2, 0.2 },
        .position = camera.position,
    };
    var sprite_collision = Collider{
        .from = .{ -0.1, -0.1 },
        .to = .{ 0.1, 0.1 },
    };

    var wasd: [4]f32 = .{0} ** 4;
    var hitboxes = false;

    var tilemap = Tilemap{
        .offset = .{ -1.5, -1.5 },
        .size = .{ 4, 4 },
        .tile_size = .{ 1, 1 },
        .tile_atlas = undefined,
        .tiles = &[_]Tilemap.Tile{
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 0, .texture = 0 },
            .{ .collide = 0, .texture = 0 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 0, .texture = 0 },
            .{ .collide = 0, .texture = 0 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
            .{ .collide = 1, .texture = 1 },
        },
    };

    var last_time = std.Io.Timestamp.now(init.io, .real);

    mainloop: while (true) {
        const frame_start = std.Io.Timestamp.now(init.io, .real);
        const dt = @as(f32, @floatFromInt(last_time.durationTo(frame_start).toMicroseconds())) / 1_000_000;
        last_time = frame_start;

        var event: sdl.SDL_Event = undefined;
        while (sdl.SDL_PollEvent(&event)) switch (event.type) {
            sdl.SDL_EVENT_QUIT => break :mainloop,
            sdl.SDL_EVENT_KEY_DOWN => switch (event.key.scancode) {
                sdl.SDL_SCANCODE_W => wasd[0] = 1,
                sdl.SDL_SCANCODE_A => wasd[1] = 1,
                sdl.SDL_SCANCODE_S => wasd[2] = 1,
                sdl.SDL_SCANCODE_D => wasd[3] = 1,
                sdl.SDL_SCANCODE_H => hitboxes = !hitboxes,
                else => {},
            },
            sdl.SDL_EVENT_KEY_UP => switch (event.key.scancode) {
                sdl.SDL_SCANCODE_W => wasd[0] = 0,
                sdl.SDL_SCANCODE_A => wasd[1] = 0,
                sdl.SDL_SCANCODE_S => wasd[2] = 0,
                sdl.SDL_SCANCODE_D => wasd[3] = 0,
                else => {},
            },

            else => {},
        };

        const direction = Vec2{ wasd[3] - wasd[1], wasd[0] - wasd[2] };
        const mag = linalg.magnitude(direction);
        if (mag != 0) {
            const change = linalg.scalarMul(direction, camera_speed * dt / mag);
            var new_collider = sprite_collision;
            new_collider.move(change);
            if (!tilemap.hit(new_collider)) {
                camera.position = change + camera.position;
                sprite.position = change + sprite.position;
                sprite_collision = new_collider;
            }
        }

        var y: u32 = 0;
        while (y < tilemap.size[1]) : (y += 1) {
            var x: u32 = 0;
            tiles: while (x < tilemap.size[0]) : (x += 1) {
                const tile = tilemap.getTile(.{ x, y });

                const world_pos = Vec2{
                    @as(f32, @floatFromInt(x)) * tilemap.tile_size[0],
                    @as(f32, @floatFromInt(y)) * tilemap.tile_size[1],
                } + tilemap.offset;

                if (hitboxes and tile.collide == 1) {
                    try r.queueInstance(.{
                        .position = world_pos,
                        .scale = tilemap.tile_size,
                        .colour = .{ 0, 0.2, 0, 0.5 },
                    });
                }

                const colour: Vec4 = switch (tile.texture) {
                    0 => continue :tiles,
                    1 => .{ 1, 0, 0, 0.5 },
                    else => unreachable,
                };
                try r.queueInstance(.{
                    .position = world_pos,
                    .scale = tilemap.tile_size,
                    .colour = colour,
                });
            }
        }

        try r.queueInstance(sprite);
        if (hitboxes) try r.queueInstance(sprite_collision.toInstane());

        try r.renderFrame();
    }
}
