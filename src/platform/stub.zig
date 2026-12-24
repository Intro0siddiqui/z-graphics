//! No-op platform stub for non-Linux targets (macOS, Windows, headless/test).

pub fn setChildSurfaceDesync(subsurface: ?*anyopaque) void {
    _ = subsurface;
}

pub fn setChildSurfacePassthroughInput(compositor: ?*anyopaque, child_surface: ?*anyopaque) void {
    _ = compositor;
    _ = child_surface;
}

pub fn showChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque, x: i32, y: i32) void {
    _ = subsurface;
    _ = parent_surface;
    _ = x;
    _ = y;
}

pub fn hideChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque) void {
    _ = subsurface;
    _ = parent_surface;
}

pub fn detachChildSurface(child_surface: ?*anyopaque) void {
    _ = child_surface;
}

pub fn getWindowPollFd(window: ?*anyopaque) i32 {
    _ = window;
    return -1;
}

pub fn getNextRepeatTimeoutMs(window: ?*anyopaque) i32 {
    _ = window;
    return -1;
}
