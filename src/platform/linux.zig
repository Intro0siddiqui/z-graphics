const std = @import("std");
const builtin = @import("builtin");
const wayland = @import("linux_wayland.zig");

pub const surface_extension: [*:0]const u8 = "VK_KHR_surface";

pub fn createWindow(width: u32, height: u32) ?*anyopaque {
    if (builtin.os.tag != .linux) return null;
    if (wayland.createWindow(width, height)) |wl_win| {
        return @ptrCast(wl_win);
    }
    return null;
}

pub fn createVkSurface(
    instance: ?*anyopaque,
    pfn_proc_addr: ?*const anyopaque,
    window: ?*anyopaque,
    out_surface: *?*anyopaque,
) bool {
    const w = window orelse return false;
    return wayland.createVkSurface(instance, pfn_proc_addr, @ptrCast(@alignCast(w)), out_surface);
}

pub fn destroyWindow(window: ?*anyopaque) void {
    if (window) |w| {
        wayland.destroyWindow(@ptrCast(@alignCast(w)));
    }
}

pub fn flush(window: ?*anyopaque) void {
    if (window) |w| {
        wayland.flush(@ptrCast(@alignCast(w)));
    }
}

pub fn dispatchEvents(window: ?*anyopaque) void {
    if (window) |w| {
        wayland.dispatchEvents(@ptrCast(@alignCast(w)));
    }
}

pub fn checkResize(window: ?*anyopaque, out_w: *u32, out_h: *u32) bool {
    if (window) |w| {
        return wayland.checkResize(@ptrCast(@alignCast(w)), out_w, out_h);
    }
    return false;
}

pub fn shouldClose(window: ?*anyopaque) bool {
    if (window) |w| {
        return wayland.shouldClose(@ptrCast(@alignCast(w)));
    }
    return false;
}

pub fn getWindowPollFd(window: ?*anyopaque) i32 {
    if (window) |w| {
        return wayland.getPollFd(@ptrCast(@alignCast(w)));
    }
    return -1;
}

pub fn getNextRepeatTimeoutMs(window: ?*anyopaque) i32 {
    if (window) |w| {
        return wayland.getNextRepeatTimeoutMs(@ptrCast(@alignCast(w)));
    }
    return -1;
}

pub fn setPointerCallback(cb: ?wayland.PointerEventFn) void {
    wayland.setPointerCallback(cb);
}

pub fn setScrollCallback(cb: ?wayland.ScrollEventFn) void {
    wayland.setScrollCallback(cb);
}

pub fn setKeyboardCallback(cb: ?wayland.KeyboardEventFn) void {
    wayland.setKeyboardCallback(cb);
}

pub fn getWlDisplay(window: ?*anyopaque) ?*anyopaque {
    if (window) |w| {
        const s: *wayland.WaylandWindowState = @ptrCast(@alignCast(w));
        return @ptrCast(s.getWlDisplay());
    }
    return null;
}

pub fn getWlSurface(window: ?*anyopaque) ?*anyopaque {
    if (window) |w| {
        const s: *wayland.WaylandWindowState = @ptrCast(@alignCast(w));
        return @ptrCast(s.getWlSurface());
    }
    return null;
}

pub fn getWlSubcompositor(window: ?*anyopaque) ?*anyopaque {
    if (window) |w| {
        const s: *wayland.WaylandWindowState = @ptrCast(@alignCast(w));
        if (s.getWlSubcompositor()) |sub| return @ptrCast(sub);
    }
    return null;
}

pub fn getWlCompositor(window: ?*anyopaque) ?*anyopaque {
    if (window) |w| {
        const s: *wayland.WaylandWindowState = @ptrCast(@alignCast(w));
        if (s.getWlCompositor()) |comp| return @ptrCast(comp);
    }
    return null;
}

pub fn setChildSurfaceDesync(subsurface: ?*anyopaque) void {
    wayland.setChildSurfaceDesync(subsurface);
}

pub fn setChildSurfacePassthroughInput(compositor: ?*anyopaque, child_surface: ?*anyopaque) void {
    wayland.setChildSurfacePassthroughInput(compositor, child_surface);
}

pub fn showChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque, x: i32, y: i32) void {
    wayland.showChildSurface(subsurface, parent_surface, x, y);
}

pub fn hideChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque) void {
    wayland.hideChildSurface(subsurface, parent_surface);
}

pub fn detachChildSurface(child_surface: ?*anyopaque) void {
    wayland.detachChildSurface(child_surface);
}

pub fn setWindowTitle(window: ?*anyopaque, title: [*:0]const u8) void {
    if (window) |w| {
        wayland.setWindowTitle(@ptrCast(@alignCast(w)), title);
    }
}

pub fn getWindowScale(window: ?*anyopaque) f32 {
    if (window) |w| {
        return wayland.getWindowScale(@ptrCast(@alignCast(w)));
    }
    return 1.0;
}

pub fn setWindowScale(window: ?*anyopaque, scale: f32) void {
    if (window) |w| {
        wayland.setWindowScale(@ptrCast(@alignCast(w)), scale);
    }
}

pub fn setWindowUserData(window: ?*anyopaque, user_data: ?*anyopaque) void {
    if (window) |w| {
        wayland.setWindowUserData(@ptrCast(@alignCast(w)), user_data);
    }
}

pub fn getWindowUserData(window: ?*anyopaque) ?*anyopaque {
    if (window) |w| {
        return wayland.getWindowUserData(@ptrCast(@alignCast(w)));
    }
    return null;
}

pub fn setTextInputCallback(window: ?*anyopaque, cb: ?wayland.TextInputEventFn) void {
    if (window) |w| {
        wayland.setTextInputCallback(@ptrCast(@alignCast(w)), cb);
    }
}

pub fn setKeyExCallback(window: ?*anyopaque, cb: ?wayland.KeyExEventFn) void {
    if (window) |w| {
        wayland.setKeyExCallback(@ptrCast(@alignCast(w)), cb);
    }
}

pub fn setImeVisibilityCallback(
    window: ?*anyopaque,
    cb: ?*const fn (visible: bool, user_data: ?*anyopaque) callconv(.c) void,
) void {
    _ = window;
    _ = cb;
}

pub fn requestImeVisibility(window: ?*anyopaque, visible: bool) void {
    _ = window;
    _ = visible;
}

pub fn requestFrameCallback(window: ?*anyopaque) bool {
    if (window) |w| {
        return wayland.requestFrameCallback(@ptrCast(@alignCast(w)));
    }
    return false;
}

pub fn hasFrameCallbackPending(window: ?*anyopaque) bool {
    if (window) |w| {
        return wayland.hasFrameCallbackPending(@ptrCast(@alignCast(w)));
    }
    return false;
}

pub fn consumeFrameReady(window: ?*anyopaque) bool {
    if (window) |w| {
        return wayland.consumeFrameReady(@ptrCast(@alignCast(w)));
    }
    return true;
}

pub fn isWindowSuspended(window: ?*anyopaque) bool {
    if (window) |w| {
        return wayland.isWindowSuspended(@ptrCast(@alignCast(w)));
    }
    return false;
}
