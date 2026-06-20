#version 460

layout(location = 0) in vec2 in_vert_position;
layout(location = 1) in vec2 in_tex_position;

layout(location = 2) in vec2 in_position;
layout(location = 3) in vec2 in_scale;
layout(location = 4) in vec4 in_colour;
layout(location = 5) in uint in_tex_index;
layout(location = 6) in vec2 in_tex_scale;
layout(location = 7) in vec2 in_tex_offset;

layout(set = 1, binding = 0) uniform Camera {
    vec2 camera_position;
    vec2 camera_zoom;
};

layout(location = 0) out vec2 out_tex_position;
layout(location = 1) flat out vec4 out_colour;
layout(location = 2) flat out uint out_tex_index;

void main() {
    vec2 world_vertex = in_vert_position * in_scale + in_position;
    gl_Position = vec4((world_vertex - camera_position) * camera_zoom, 0, 1);
    out_tex_position = (in_tex_position * in_tex_scale) + in_tex_offset;
    out_tex_index = in_tex_index;
    out_colour = in_colour;
}
