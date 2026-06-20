pub const Shaders = struct {
    pub const shader_path = "assets/shaders/";

    pub const QuadVertex = @embedFile("shaders/out/texture2d.vert.spv");
    pub const QuadFragment = @embedFile("shaders/out/texture2d.frag.spv");
};
pub const samurai_path = "assets/samurai.png";
