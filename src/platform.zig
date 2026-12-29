//! Cross-platform window and child-surface management helpers.
const builtin = @import("builtin");

const backend = if (builtin.is_test)
    @import("platform/stub.zig")
else if (builtin.os.tag == .linux and !builtin.abi.isAndroid())
    @import("platform/linux.zig")
else if (builtin.os.tag == .linux and builtin.abi.isAndroid())
    @import("platform/android.zig")
else
    @import("platform/stub.zig");

pub fn setChildSurfaceDesync(subsurface: ?*anyopaque) void {
    backend.setChildSurfaceDesync(subsurface);
}

pub fn setChildSurfacePassthroughInput(compositor: ?*anyopaque, child_surface: ?*anyopaque) void {
    backend.setChildSurfacePassthroughInput(compositor, child_surface);
}

pub fn showChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque, x: i32, y: i32) void {
    backend.showChildSurface(subsurface, parent_surface, x, y);
}

pub fn hideChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque) void {
    backend.hideChildSurface(subsurface, parent_surface);
}

pub fn detachChildSurface(child_surface: ?*anyopaque) void {
    backend.detachChildSurface(child_surface);
}

pub fn getWindowPollFd(window: ?*anyopaque) i32 {
    return backend.getWindowPollFd(window);
}

pub fn getNextRepeatTimeoutMs(window: ?*anyopaque) i32 {
    return backend.getNextRepeatTimeoutMs(window);
}

pub fn setWindowTitle(window: ?*anyopaque, title: [*:0]const u8) void {
    backend.setWindowTitle(window, title);
}

pub fn getWindowScale(window: ?*anyopaque) f32 {
    return backend.getWindowScale(window);
}

pub fn setWindowScale(window: ?*anyopaque, scale: f32) void {
    backend.setWindowScale(window, scale);
}

pub fn setWindowUserData(window: ?*anyopaque, user_data: ?*anyopaque) void {
    backend.setWindowUserData(window, user_data);
}

pub fn getWindowUserData(window: ?*anyopaque) ?*anyopaque {
    return backend.getWindowUserData(window);
}

pub fn setTextInputCallback(
    window: ?*anyopaque,
    cb: ?*const fn (text: [*]const u8, len: u32, user_data: ?*anyopaque) callconv(.c) void,
) void {
    backend.setTextInputCallback(window, cb);
}

pub fn setKeyExCallback(
    window: ?*anyopaque,
    cb: ?*const fn (scancode: u32, keysym: u32, state: u32, modifiers: u32, user_data: ?*anyopaque) callconv(.c) void,
) void {
    backend.setKeyExCallback(window, cb);
}

pub fn setImeVisibilityCallback(
    window: ?*anyopaque,
    cb: ?*const fn (visible: bool, user_data: ?*anyopaque) callconv(.c) void,
) void {
    backend.setImeVisibilityCallback(window, cb);
}

pub fn requestImeVisibility(window: ?*anyopaque, visible: bool) void {
    backend.requestImeVisibility(window, visible);
}

pub fn requestFrameCallback(window: ?*anyopaque) bool {
    return backend.requestFrameCallback(window);
}

pub fn hasFrameCallbackPending(window: ?*anyopaque) bool {
    return backend.hasFrameCallbackPending(window);
}

pub fn consumeFrameReady(window: ?*anyopaque) bool {
    return backend.consumeFrameReady(window);
}

pub fn isWindowSuspended(window: ?*anyopaque) bool {
    return backend.isWindowSuspended(window);
}

test "child-surface helpers handle null pointers safely" {
    setChildSurfaceDesync(null);
    setChildSurfacePassthroughInput(null, null);
    showChildSurface(null, null, 0, 0);
    hideChildSurface(null, null);
    detachChildSurface(null);
}

test "child-surface helpers accept non-null opaque handles in test mode" {
    var dummy_a: u8 = 0;
    var dummy_b: u8 = 0;
    const ptr_a: ?*anyopaque = @ptrCast(&dummy_a);
    const ptr_b: ?*anyopaque = @ptrCast(&dummy_b);
    setChildSurfaceDesync(ptr_a);
    setChildSurfacePassthroughInput(ptr_a, ptr_b);
    showChildSurface(ptr_a, ptr_b, 16, 48);
    showChildSurface(ptr_a, null, 0, 0);
    hideChildSurface(ptr_a, ptr_b);
    detachChildSurface(ptr_a);
}

test "event loop helpers return -1 for null and stub handles" {
    const std = @import("std");
    var dummy: u8 = 0;
    const ptr: ?*anyopaque = @ptrCast(&dummy);
    try std.testing.expectEqual(@as(i32, -1), getWindowPollFd(null));
    try std.testing.expectEqual(@as(i32, -1), getWindowPollFd(ptr));
    try std.testing.expectEqual(@as(i32, -1), getNextRepeatTimeoutMs(null));
    try std.testing.expectEqual(@as(i32, -1), getNextRepeatTimeoutMs(ptr));
}

test "frame pacing helpers return safe defaults for null and stub handles" {
    const std = @import("std");
    var dummy: u8 = 0;
    const ptr: ?*anyopaque = @ptrCast(&dummy);
    try std.testing.expect(!requestFrameCallback(null));
    try std.testing.expect(!requestFrameCallback(ptr));
    try std.testing.expect(!hasFrameCallbackPending(null));
    try std.testing.expect(!hasFrameCallbackPending(ptr));
    try std.testing.expect(consumeFrameReady(null));
    try std.testing.expect(consumeFrameReady(ptr));
    try std.testing.expect(!isWindowSuspended(null));
    try std.testing.expect(!isWindowSuspended(ptr));
}
