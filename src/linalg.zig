const std = @import("std");

pub const Vec2 = @Vector(2, f32);
pub const Vec3 = @Vector(3, f32);
pub const Vec4 = @Vector(4, f32);

pub const Vec2Safe = [2]f32;
pub const Vec3Safe = [3]f32;
pub const Vec4Safe = [4]f32;

pub const Vec2u = @Vector(2, u32);

pub const Vec2i = @Vector(2, i32);

// pub const Vec2 = [2]f32;
// pub const Vec3 = [3]f32;
// pub const Vec4 = [4]f32;

fn Child(T: type) type {
    return @typeInfo(T).vector.child;
}

pub inline fn scalarAdd(vec: anytype, scalar: Child(@TypeOf(vec))) @TypeOf(vec) {
    const a: @TypeOf(vec) = @splat(scalar);
    return vec + a;
}
pub inline fn scalarMul(vec: anytype, scalar: Child(@TypeOf(vec))) @TypeOf(vec) {
    const a: @TypeOf(vec) = @splat(scalar);
    return vec * a;
}

pub inline fn dotProd(v1: anytype, v2: @TypeOf(v1)) @typeInfo(@TypeOf(v1, v2)).vector.child {
    return @reduce(.Add, v1 * v2);
}
pub inline fn magnitude(a: anytype) Child(@TypeOf(a)) {
    return std.math.sqrt(dotProd(a, a));
}
