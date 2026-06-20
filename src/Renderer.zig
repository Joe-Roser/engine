const std = @import("std");
const assets = @import("assets");
const Camera = @import("Camera.zig");
const linalg = @import("linalg.zig");
const sdl = @import("SDL3");
const sdl_img = @import("SDL_image");
const util = @import("util.zig");

const Error = util.Error;
const NullPtr = Error.NullPtr;
const checkValue = util.checkValue;
const Vec2 = linalg.Vec2;
const Vec4Safe = linalg.Vec4Safe;
const Vec2Safe = linalg.Vec2Safe;

pub const MAX_TEXTURES = 16; // Update in fragment shader when changed
pub const MAX_INSTANCES = 1024;

pub const QUAD_VERTICIES = [4]Vertex{
    .{ .position = .{ -0.5, 0.5 }, .tex_position = .{ 0, 0 } },
    .{ .position = .{ -0.5, -0.5 }, .tex_position = .{ 0, 1 } },
    .{ .position = .{ 0.5, 0.5 }, .tex_position = .{ 1, 0 } },
    .{ .position = .{ 0.5, -0.5 }, .tex_position = .{ 1, 1 } },
};

pub const Vertex = struct {
    position: Vec2Safe,
    tex_position: Vec2Safe,
};
pub const QuadRenderInstance = struct {
    position: Vec2Safe = .{ 0, 0 },
    scale: Vec2Safe = .{ 1, 1 },
    colour: Vec4Safe = .{ 1, 1, 1, 1 },
    texture_index: u32 = 0,
    texture_scale: Vec2Safe = .{ 1, 1 },
    texture_offset: Vec2Safe = .{ 0, 0 },
};

const Renderer = @This();

window: *sdl.SDL_Window,
gpu: *sdl.SDL_GPUDevice,
camera: *const Camera = &.empty,

num_textures: u32,
num_instances: u32,
textures: [MAX_TEXTURES]*sdl.SDL_GPUTexture,
sampler: *sdl.SDL_GPUSampler,
texture_bindings: [MAX_TEXTURES]sdl.SDL_GPUTextureSamplerBinding,

quad_pipeline: *sdl.SDL_GPUGraphicsPipeline,
quad_instances: [MAX_INSTANCES]QuadRenderInstance,
quad_vertex_buffer: *sdl.SDL_GPUBuffer,
quad_instance_buffer: *sdl.SDL_GPUBuffer,

pub fn init(window: *sdl.SDL_Window) !Renderer {
    // Hardware
    const gpu = sdl.SDL_CreateGPUDevice(sdl.SDL_GPU_SHADERFORMAT_SPIRV, true, null) orelse return NullPtr;
    try checkValue(sdl.SDL_ClaimWindowForGPUDevice(gpu, window));

    // Textures
    const sampler = sdl.SDL_CreateGPUSampler(gpu, &.{}) orelse return NullPtr;
    var textures: [MAX_TEXTURES]*sdl.SDL_GPUTexture = undefined;
    var texture_bindings: [MAX_TEXTURES]sdl.SDL_GPUTextureSamplerBinding = undefined;

    const white_texture_create_info = sdl.SDL_GPUTextureCreateInfo{
        .format = sdl.SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
        .width = 1,
        .height = 1,
        .layer_count_or_depth = 1,
        .num_levels = 1,
        .usage = sdl.SDL_GPU_TEXTUREUSAGE_SAMPLER,
    };
    const white_texture = sdl.SDL_CreateGPUTexture(gpu, &white_texture_create_info) orelse return NullPtr;
    for (0..textures.len) |i| {
        textures[i] = white_texture;
        texture_bindings[i] = .{ .texture = white_texture, .sampler = sampler };
    }
    const white_texture_size = 4;

    // Pipeline
    const quad_pipeline = try setupQuadPipeline(gpu, window);

    const quad_vertex_buffer_info = sdl.SDL_GPUBufferCreateInfo{
        .usage = sdl.SDL_GPU_BUFFERUSAGE_VERTEX,
        .size = @sizeOf(@TypeOf(QUAD_VERTICIES)),
    };
    const quad_vertex_buffer = sdl.SDL_CreateGPUBuffer(gpu, &quad_vertex_buffer_info) orelse return NullPtr;

    const quad_instance_buffer_info = sdl.SDL_GPUBufferCreateInfo{
        .usage = sdl.SDL_GPU_BUFFERUSAGE_VERTEX,
        .size = @sizeOf(QuadRenderInstance) * MAX_INSTANCES,
    };
    const quad_instance_buffer = sdl.SDL_CreateGPUBuffer(gpu, &quad_instance_buffer_info) orelse return NullPtr;

    { // Uploads
        const white_texture_offset = quad_vertex_buffer_info.size;
        const transfer_buffer_size = quad_vertex_buffer_info.size + white_texture_size;

        const transfer_buffer_create_info = sdl.struct_SDL_GPUTransferBufferCreateInfo{
            .usage = sdl.SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD,
            .size = transfer_buffer_size,
        };
        const transfer_buffer = sdl.SDL_CreateGPUTransferBuffer(gpu, &transfer_buffer_create_info) orelse return NullPtr;
        defer sdl.SDL_ReleaseGPUTransferBuffer(gpu, transfer_buffer);

        const transfer_ptr: [*]u8 = @ptrCast(sdl.SDL_MapGPUTransferBuffer(gpu, transfer_buffer, false) orelse return NullPtr);
        defer sdl.SDL_UnmapGPUTransferBuffer(gpu, transfer_buffer);
        const transfer_slice = transfer_ptr[0..transfer_buffer_size];

        const vertex_bytes: []const u8 = std.mem.sliceAsBytes(&QUAD_VERTICIES);
        @memcpy(transfer_slice[0..vertex_bytes.len], vertex_bytes);
        transfer_slice[white_texture_offset] = 255;
        transfer_slice[white_texture_offset + 1] = 255;
        transfer_slice[white_texture_offset + 2] = 255;
        transfer_slice[white_texture_offset + 3] = 255;

        const cmd_buf = sdl.SDL_AcquireGPUCommandBuffer(gpu) orelse return NullPtr;
        const copy_pass = sdl.SDL_BeginGPUCopyPass(cmd_buf) orelse return NullPtr;

        sdl.SDL_UploadToGPUBuffer(copy_pass, &.{
            .transfer_buffer = transfer_buffer,
            .offset = 0,
        }, &.{
            .buffer = quad_vertex_buffer,
            .offset = 0,
            .size = @intCast(vertex_bytes.len),
        }, false);
        sdl.SDL_UploadToGPUTexture(
            copy_pass,
            &sdl.SDL_GPUTextureTransferInfo{ .transfer_buffer = transfer_buffer, .offset = white_texture_offset },
            &sdl.SDL_GPUTextureRegion{ .texture = white_texture, .w = 1, .h = 1, .d = 1 },
            false,
        );

        sdl.SDL_EndGPUCopyPass(copy_pass);
        try checkValue(sdl.SDL_SubmitGPUCommandBuffer(cmd_buf));
    }

    return .{
        .window = window,
        .gpu = gpu,

        .num_textures = 1,
        .sampler = sampler,
        .textures = textures,
        .texture_bindings = texture_bindings,

        .quad_pipeline = quad_pipeline,
        .num_instances = 0,
        .quad_instances = undefined,
        .quad_vertex_buffer = quad_vertex_buffer,
        .quad_instance_buffer = quad_instance_buffer,
    };
}

pub fn deinit(self: *Renderer) void {
    sdl.SDL_ReleaseGPUTexture(self.gpu, self.textures[0]);
    sdl.SDL_ReleaseGPUSampler(self.gpu, self.sampler);

    sdl.SDL_ReleaseGPUBuffer(self.gpu, self.quad_instance_buffer);
    sdl.SDL_ReleaseGPUBuffer(self.gpu, self.quad_vertex_buffer);

    sdl.SDL_ReleaseGPUGraphicsPipeline(self.gpu, self.quad_pipeline);
    sdl.SDL_ReleaseWindowFromGPUDevice(self.gpu, self.window);
    sdl.SDL_DestroyGPUDevice(self.gpu);
}

pub fn loadGPUTextures(self: *Renderer, texture_names: []const [*c]const u8, textures: []*sdl.SDL_GPUTexture) !void {
    std.debug.assert(texture_names.len <= textures.len);

    const cmd_buf = sdl.SDL_AcquireGPUCommandBuffer(self.gpu) orelse return Error.NullPtr;
    const copy_pass = sdl.SDL_BeginGPUCopyPass(cmd_buf) orelse return Error.NullPtr;

    for (texture_names, 0..) |texture_name, i|
        textures[i] = @ptrCast(sdl_img.IMG_LoadGPUTexture(@ptrCast(self.gpu), @ptrCast(copy_pass), texture_name, null, null) orelse return Error.NullPtr);

    sdl.SDL_EndGPUCopyPass(copy_pass);
    try checkValue(sdl.SDL_SubmitGPUCommandBuffer(cmd_buf));
}
pub fn queueGPUTexture(self: *Renderer, textures: []*sdl.SDL_GPUTexture, texture_indicies: []u32) !void {
    std.debug.assert(textures.len <= texture_indicies.len);
    std.debug.assert(self.num_textures + textures.len <= self.textures.len);

    for (textures, texture_indicies, self.num_textures..) |t, *tex_idx, i| {
        self.textures[i] = t;
        self.texture_bindings[i] = .{ .texture = t, .sampler = self.sampler };
        tex_idx.* = i;
    }
    self.num_textures += textures.len;
}

pub fn queueInstance(self: *Renderer, instance: QuadRenderInstance) !void {
    if (self.num_instances == self.quad_instances.len) return error.OutOfMemory;
    self.quad_instances[self.num_instances] = instance;
    self.num_instances += 1;
}

pub fn renderFrame(self: *Renderer) !void {
    const cmd = sdl.SDL_AcquireGPUCommandBuffer(self.gpu) orelse return NullPtr;
    errdefer _ = sdl.SDL_CancelGPUCommandBuffer(cmd);

    var swapchain: ?*sdl.SDL_GPUTexture = null;
    try checkValue(sdl.SDL_WaitAndAcquireGPUSwapchainTexture(cmd, self.window, &swapchain, 0, 0));
    if (swapchain == null) return Error.NoSwapchain;

    const colour_target: sdl.SDL_GPUColorTargetInfo = .{
        .texture = swapchain,
        .load_op = sdl.SDL_GPU_LOADOP_CLEAR,
        .store_op = sdl.SDL_GPU_STOREOP_STORE,
        .clear_color = .{ .r = 0.2, .g = 0.2, .b = 0.2, .a = 1.0 },
    };

    if (self.num_instances != 0) {
        try self.uploadInstances(cmd);
        try self.renderInstances(cmd, &colour_target);
    }

    try checkValue(sdl.SDL_SubmitGPUCommandBuffer(cmd));
}

fn renderInstances(self: *Renderer, cmd: *sdl.SDL_GPUCommandBuffer, colour_target: *const sdl.SDL_GPUColorTargetInfo) !void {
    const pass = sdl.SDL_BeginGPURenderPass(cmd, colour_target, 1, null) orelse return NullPtr;
    sdl.SDL_BindGPUGraphicsPipeline(pass, self.quad_pipeline);

    const buffer_bindings = [_]sdl.SDL_GPUBufferBinding{
        sdl.SDL_GPUBufferBinding{ .buffer = self.quad_vertex_buffer, .offset = 0 },
        sdl.SDL_GPUBufferBinding{ .buffer = self.quad_instance_buffer, .offset = 0 },
    };
    sdl.SDL_BindGPUVertexBuffers(pass, 0, &buffer_bindings, 2);
    sdl.SDL_PushGPUVertexUniformData(cmd, 0, self.camera, @sizeOf(Camera));

    sdl.SDL_BindGPUFragmentSamplers(pass, 0, &self.texture_bindings, self.texture_bindings.len);

    sdl.SDL_DrawGPUPrimitives(
        pass,
        @intCast(QUAD_VERTICIES.len),
        @intCast(self.num_instances),
        0,
        0,
    );
    sdl.SDL_EndGPURenderPass(pass);

    // Reset for next frame
    self.num_instances = 0;
}

fn uploadInstances(self: *Renderer, cmd: *sdl.SDL_GPUCommandBuffer) !void {
    const instances_size = @sizeOf(QuadRenderInstance) * self.num_instances;

    const upload_info = sdl.SDL_GPUTransferBufferCreateInfo{
        .usage = sdl.SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD,
        .size = instances_size,
    };

    const transfer = sdl.SDL_CreateGPUTransferBuffer(self.gpu, &upload_info) orelse return NullPtr;
    defer sdl.SDL_ReleaseGPUTransferBuffer(self.gpu, transfer);

    const transfer_slice = @as([*]u8, @ptrCast(sdl.SDL_MapGPUTransferBuffer(self.gpu, transfer, false) orelse return NullPtr))[0..instances_size];
    defer sdl.SDL_UnmapGPUTransferBuffer(self.gpu, transfer);

    @memcpy(transfer_slice, std.mem.sliceAsBytes(self.quad_instances[0..self.num_instances]));

    const copy = sdl.SDL_BeginGPUCopyPass(cmd) orelse return NullPtr;
    defer sdl.SDL_EndGPUCopyPass(copy);

    sdl.SDL_UploadToGPUBuffer(copy, &.{
        .transfer_buffer = transfer,
        .offset = 0,
    }, &.{
        .buffer = self.quad_instance_buffer,
        .offset = 0,
        .size = instances_size,
    }, false);
}

pub fn loadShader(gpu: *sdl.SDL_GPUDevice, code: []const u8, stage: sdl.SDL_GPUShaderStage, num_uniform_buffers: u32, num_samplers: u32) !*sdl.SDL_GPUShader {
    const create_info: sdl.SDL_GPUShaderCreateInfo = .{
        .code_size = code.len,
        .code = code.ptr,
        .entrypoint = "main",
        .format = sdl.SDL_GPU_SHADERFORMAT_SPIRV,
        .stage = stage,
        .num_uniform_buffers = num_uniform_buffers,
        .num_samplers = num_samplers,
    };
    return sdl.SDL_CreateGPUShader(gpu, &create_info) orelse Error.NullPtr;
}

pub fn setupQuadPipeline(gpu: *sdl.SDL_GPUDevice, window: *sdl.SDL_Window) !*sdl.SDL_GPUGraphicsPipeline {
    // Create Shaders
    const vertex_shader = try loadShader(gpu, assets.Shaders.QuadVertex, sdl.SDL_GPU_SHADERSTAGE_VERTEX, 1, 0);
    const fragment_shader = try loadShader(gpu, assets.Shaders.QuadFragment, sdl.SDL_GPU_SHADERSTAGE_FRAGMENT, 0, MAX_TEXTURES);
    defer sdl.SDL_ReleaseGPUShader(gpu, vertex_shader);
    defer sdl.SDL_ReleaseGPUShader(gpu, fragment_shader);

    const vertex_buf_descriptions = [_]sdl.SDL_GPUVertexBufferDescription{
        .{ .slot = 0, .pitch = @sizeOf(Vertex), .input_rate = sdl.SDL_GPU_VERTEXINPUTRATE_VERTEX },
        .{ .slot = 1, .pitch = @sizeOf(QuadRenderInstance), .input_rate = sdl.SDL_GPU_VERTEXINPUTRATE_INSTANCE },
    };
    const vertex_attrs = [_]sdl.SDL_GPUVertexAttribute{
        // Vertex
        .{ .location = 0, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, .offset = @offsetOf(Vertex, "position"), .buffer_slot = 0 },
        .{ .location = 1, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, .offset = @offsetOf(Vertex, "tex_position"), .buffer_slot = 0 },

        // Instance
        .{ .location = 2, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, .offset = @offsetOf(QuadRenderInstance, "position"), .buffer_slot = 1 },
        .{ .location = 3, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, .offset = @offsetOf(QuadRenderInstance, "scale"), .buffer_slot = 1 },
        .{ .location = 4, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT4, .offset = @offsetOf(QuadRenderInstance, "colour"), .buffer_slot = 1 },
        .{ .location = 5, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_UINT, .offset = @offsetOf(QuadRenderInstance, "texture_index"), .buffer_slot = 1 },
        .{ .location = 6, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, .offset = @offsetOf(QuadRenderInstance, "texture_scale"), .buffer_slot = 1 },
        .{ .location = 7, .format = sdl.SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, .offset = @offsetOf(QuadRenderInstance, "texture_offset"), .buffer_slot = 1 },
    };

    // Create Shader Pipeline
    const pipeline_info: sdl.SDL_GPUGraphicsPipelineCreateInfo = .{
        .vertex_shader = vertex_shader,
        .vertex_input_state = .{
            .num_vertex_buffers = vertex_buf_descriptions.len,
            .vertex_buffer_descriptions = &vertex_buf_descriptions,
            .num_vertex_attributes = vertex_attrs.len,
            .vertex_attributes = &vertex_attrs,
        },
        .fragment_shader = fragment_shader,

        .primitive_type = sdl.SDL_GPU_PRIMITIVETYPE_TRIANGLESTRIP,

        .rasterizer_state = .{
            .cull_mode = sdl.SDL_GPU_CULLMODE_BACK,
        },

        .target_info = .{
            .num_color_targets = 1,
            .color_target_descriptions = &sdl.SDL_GPUColorTargetDescription{
                .format = sdl.SDL_GetGPUSwapchainTextureFormat(gpu, window),
                .blend_state = .{
                    .enable_blend = true,

                    .src_color_blendfactor = sdl.SDL_GPU_BLENDFACTOR_SRC_ALPHA,
                    .dst_color_blendfactor = sdl.SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
                    .color_blend_op = sdl.SDL_GPU_BLENDOP_ADD,

                    .src_alpha_blendfactor = sdl.SDL_GPU_BLENDFACTOR_ONE,
                    .dst_alpha_blendfactor = sdl.SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
                    .alpha_blend_op = sdl.SDL_GPU_BLENDOP_ADD,
                },
            },
        },
    };
    return sdl.SDL_CreateGPUGraphicsPipeline(gpu, &pipeline_info) orelse Error.NullPtr;
}

pub fn setCamera(self: *Renderer, camera: *Camera) void {
    self.camera = camera;
}
