const std = @import("std");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const mod_types = @import("types.zig");
const platform = mod_types.platform;

pub fn createWindow(width: u32, height: u32) ?*anyopaque {
    if (builtin.os.tag != .linux) return null;
    return platform.createWindow(width, height);
}

pub fn flush(window: ?*anyopaque) void {
    if (builtin.os.tag != .linux) return;
    platform.flush(window);
}

pub fn pollEvents(window: ?*anyopaque) void {
    if (builtin.os.tag != .linux) return;
    platform.dispatchEvents(window);
}

pub fn checkWindowResize(window: ?*anyopaque, out_w: *u32, out_h: *u32) bool {
    if (builtin.os.tag != .linux) return false;
    return platform.checkResize(window, out_w, out_h);
}

pub fn shouldClose(window: ?*anyopaque) bool {
    if (builtin.os.tag != .linux) return false;
    return platform.shouldClose(window);
}

pub fn setPointerCallback(cb: ?*const fn (u32, f32, f32, u32, u32) callconv(.c) void) void {
    if (builtin.os.tag == .linux) platform.setPointerCallback(cb);
}

pub fn setScrollCallback(cb: ?*const fn (f32, f32, f64, f64, u32, u32, u32) callconv(.c) void) void {
    if (builtin.os.tag == .linux) platform.setScrollCallback(cb);
}

pub fn setKeyboardCallback(cb: ?*const fn (u32, u32, u32) callconv(.c) void) void {
    if (builtin.os.tag == .linux) platform.setKeyboardCallback(cb);
}

pub fn getWaylandDisplay(window: ?*anyopaque) ?*anyopaque {
    if (builtin.os.tag != .linux) return null;
    return platform.getWlDisplay(window);
}

pub fn getWaylandSurface(window: ?*anyopaque) ?*anyopaque {
    if (builtin.os.tag != .linux) return null;
    return platform.getWlSurface(window);
}

pub fn getWaylandSubcompositor(window: ?*anyopaque) ?*anyopaque {
    if (builtin.os.tag != .linux) return null;
    return platform.getWlSubcompositor(window);
}

pub fn getWaylandCompositor(window: ?*anyopaque) ?*anyopaque {
    if (builtin.os.tag != .linux) return null;
    return platform.getWlCompositor(window);
}
