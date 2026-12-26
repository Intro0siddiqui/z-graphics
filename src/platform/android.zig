const std = @import("std");

pub const surface_extension: [*:0]const u8 = "VK_KHR_android_surface";

pub fn createWindow(width: u32, height: u32) ?*anyopaque {
    _ = width;
    _ = height;
    return null;
}

const VkAndroidSurfaceCreateInfoKHR = extern struct {
    sType: u32 = 1000008000,
    pNext: ?*const anyopaque = null,
    flags: u32 = 0,
    window: ?*anyopaque,
};

const PFN_vkCreateAndroidSurfaceKHR = *const fn (
    instance: ?*anyopaque,
    pCreateInfo: *const VkAndroidSurfaceCreateInfoKHR,
    pAllocator: ?*const anyopaque,
    pSurface: *?*anyopaque,
) callconv(.c) i32;

pub fn createVkSurface(
    instance: ?*anyopaque,
    pfn_proc_addr: ?*const anyopaque,
    window: ?*anyopaque,
    out_surface: *?*anyopaque,
) bool {
    const w = window orelse return false;
    if (pfn_proc_addr == null) return false;
    const getProcAddr: *const fn (?*anyopaque, [*:0]const u8) callconv(.c) ?*anyopaque = @ptrCast(@alignCast(pfn_proc_addr.?));
    const pfnCreateAndroid = @as(?PFN_vkCreateAndroidSurfaceKHR, @ptrCast(@alignCast(getProcAddr(instance, "vkCreateAndroidSurfaceKHR")))) orelse {
        std.debug.print("[Z-GRAPHICS] createVkSurface: vkCreateAndroidSurfaceKHR not found\n", .{});
        return false;
    };
    const android_create_info = VkAndroidSurfaceCreateInfoKHR{
        .window = w,
    };
    const res = pfnCreateAndroid(instance, &android_create_info, null, out_surface);
    std.debug.print("[Z-GRAPHICS] createVkSurface: vkCreateAndroidSurfaceKHR result={}\n", .{res});
    return res == 0;
}

pub fn destroyWindow(window: ?*anyopaque) void {
    _ = window;
}

pub fn dispatchEvents(window: ?*anyopaque) void {
    _ = window;
}

pub fn getWindowPollFd(window: ?*anyopaque) i32 {
    _ = window;
    return -1;
}

pub fn getNextRepeatTimeoutMs(window: ?*anyopaque) i32 {
    _ = window;
    return -1;
}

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
