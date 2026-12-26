const std = @import("std");
const builtin = @import("builtin");
const mod_types = @import("types.zig");
const platform = mod_types.platform;

const is_desktop_linux = builtin.os.tag == .linux and !builtin.abi.isAndroid();

pub fn createWindow(width: u32, height: u32) ?*anyopaque {
    if (!is_desktop_linux) return null;
    return platform.createWindow(width, height);
}

pub fn flush(window: ?*anyopaque) void {
    if (!is_desktop_linux) return;
    platform.flush(window);
}

pub fn pollEvents(window: ?*anyopaque) void {
    if (!is_desktop_linux) return;
    platform.dispatchEvents(window);
}

pub fn checkWindowResize(window: ?*anyopaque, out_w: *u32, out_h: *u32) bool {
    if (!is_desktop_linux) return false;
    return platform.checkResize(window, out_w, out_h);
}

pub fn shouldClose(window: ?*anyopaque) bool {
    if (!is_desktop_linux) return false;
    return platform.shouldClose(window);
}

pub fn getWindowPollFd(window: ?*anyopaque) i32 {
    if (!is_desktop_linux) return -1;
    return platform.getWindowPollFd(window);
}

pub fn getNextRepeatTimeoutMs(window: ?*anyopaque) i32 {
    if (!is_desktop_linux) return -1;
    return platform.getNextRepeatTimeoutMs(window);
}

pub fn setPointerCallback(cb: ?*const fn (u32, f32, f32, u32, u32) callconv(.c) void) void {
    if (is_desktop_linux) platform.setPointerCallback(cb);
}

pub fn setScrollCallback(cb: ?*const fn (f32, f32, f64, f64, u32, u32, u32) callconv(.c) void) void {
    if (is_desktop_linux) platform.setScrollCallback(cb);
}

pub fn setKeyboardCallback(cb: ?*const fn (u32, u32, u32) callconv(.c) void) void {
    if (is_desktop_linux) platform.setKeyboardCallback(cb);
}

pub fn getWaylandDisplay(window: ?*anyopaque) ?*anyopaque {
    if (!is_desktop_linux) return null;
    return platform.getWlDisplay(window);
}

pub fn getWaylandSurface(window: ?*anyopaque) ?*anyopaque {
    if (!is_desktop_linux) return null;
    return platform.getWlSurface(window);
}

pub fn getWaylandSubcompositor(window: ?*anyopaque) ?*anyopaque {
    if (!is_desktop_linux) return null;
    return platform.getWlSubcompositor(window);
}

pub fn getWaylandCompositor(window: ?*anyopaque) ?*anyopaque {
    if (!is_desktop_linux) return null;
    return platform.getWlCompositor(window);
}

pub fn setChildSurfaceDesync(subsurface: ?*anyopaque) void {
    if (!is_desktop_linux) return;
    platform.setChildSurfaceDesync(subsurface);
}

pub fn setChildSurfacePassthroughInput(compositor: ?*anyopaque, child_surface: ?*anyopaque) void {
    if (!is_desktop_linux) return;
    platform.setChildSurfacePassthroughInput(compositor, child_surface);
}

pub fn showChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque, x: i32, y: i32) void {
    if (!is_desktop_linux) return;
    platform.showChildSurface(subsurface, parent_surface, x, y);
}

pub fn hideChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque) void {
    if (!is_desktop_linux) return;
    platform.hideChildSurface(subsurface, parent_surface);
}

pub fn detachChildSurface(child_surface: ?*anyopaque) void {
    if (!is_desktop_linux) return;
    platform.detachChildSurface(child_surface);
}

pub fn setWindowTitle(window: ?*anyopaque, title: [*:0]const u8) void {
    if (!is_desktop_linux) return;
    platform.setWindowTitle(window, title);
}

pub fn getWindowScale(window: ?*anyopaque) f32 {
    if (!is_desktop_linux) return 1.0;
    return platform.getWindowScale(window);
}

pub fn setWindowScale(window: ?*anyopaque, scale: f32) void {
    if (!is_desktop_linux) return;
    platform.setWindowScale(window, scale);
}

pub fn setWindowUserData(window: ?*anyopaque, user_data: ?*anyopaque) void {
    if (!is_desktop_linux) return;
    platform.setWindowUserData(window, user_data);
}

pub fn getWindowUserData(window: ?*anyopaque) ?*anyopaque {
    if (!is_desktop_linux) return null;
    return platform.getWindowUserData(window);
}

pub fn setTextInputCallback(
    window: ?*anyopaque,
    cb: ?*const fn (text: [*]const u8, len: u32, user_data: ?*anyopaque) callconv(.c) void,
) void {
    if (!is_desktop_linux) return;
    platform.setTextInputCallback(window, cb);
}

pub fn setKeyExCallback(
    window: ?*anyopaque,
    cb: ?*const fn (scancode: u32, keysym: u32, state: u32, modifiers: u32, user_data: ?*anyopaque) callconv(.c) void,
) void {
    if (!is_desktop_linux) return;
    platform.setKeyExCallback(window, cb);
}
