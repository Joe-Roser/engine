#version 460

layout(set = 2, binding = 0) uniform sampler2D in_tex_sampler[16];

layout(location = 0) in vec2 in_uv;
layout(location = 1) flat in vec4 in_colour;
layout(location = 2) flat in uint in_sampler_index;

layout(location = 0) out vec4 out_color;

void main() {
    out_color = texture(in_tex_sampler[in_sampler_index], in_uv) * in_colour;
}
