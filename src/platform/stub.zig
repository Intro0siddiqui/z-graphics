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

pub fn setWindowTitle(window: ?*anyopaque, title: [*:0]const u8) void {
    _ = window;
    _ = title;
}

pub fn getWindowScale(window: ?*anyopaque) f32 {
    _ = window;
    return 1.0;
}

pub fn setWindowScale(window: ?*anyopaque, scale: f32) void {
    _ = window;
    _ = scale;
}

pub fn setWindowUserData(window: ?*anyopaque, user_data: ?*anyopaque) void {
    _ = window;
    _ = user_data;
}

pub fn getWindowUserData(window: ?*anyopaque) ?*anyopaque {
    _ = window;
    return null;
}

pub fn setTextInputCallback(
    window: ?*anyopaque,
    cb: ?*const fn (text: [*]const u8, len: u32, user_data: ?*anyopaque) callconv(.c) void,
) void {
    _ = window;
    _ = cb;
}

pub fn setKeyExCallback(
    window: ?*anyopaque,
    cb: ?*const fn (scancode: u32, keysym: u32, state: u32, modifiers: u32, user_data: ?*anyopaque) callconv(.c) void,
) void {
    _ = window;
    _ = cb;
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
    _ = window;
    return false;
}

pub fn hasFrameCallbackPending(window: ?*anyopaque) bool {
    _ = window;
    return false;
}

pub fn consumeFrameReady(window: ?*anyopaque) bool {
    _ = window;
    return true;
}

pub fn isWindowSuspended(window: ?*anyopaque) bool {
    _ = window;
    return false;
}
