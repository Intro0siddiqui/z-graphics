const std = @import("std");

pub const surface_extension: [*:0]const u8 = "VK_KHR_android_surface";

pub const PointerEventFn = *const fn (event_type: u32, x: f32, y: f32, button: u32, state: u32) callconv(.c) void;
pub const ScrollEventFn = *const fn (x: f32, y: f32, delta_x: f64, delta_y: f64, source: u32, time_ms: u32, is_stop: u32) callconv(.c) void;
pub const KeyboardEventFn = *const fn (key: u32, state: u32, modifiers: u32) callconv(.c) void;
pub const TextInputEventFn = *const fn (text: [*]const u8, len: u32, user_data: ?*anyopaque) callconv(.c) void;
pub const KeyExEventFn = *const fn (scancode: u32, keysym: u32, state: u32, modifiers: u32, user_data: ?*anyopaque) callconv(.c) void;
pub const ImeVisibilityFn = *const fn (visible: bool, user_data: ?*anyopaque) callconv(.c) void;

/// Touch action constants matching Android `MotionEvent` actions.
pub const TOUCH_ACTION_DOWN: u32 = 0;
pub const TOUCH_ACTION_UP: u32 = 1;
pub const TOUCH_ACTION_MOVE: u32 = 2;
pub const TOUCH_ACTION_CANCEL: u32 = 3;

/// Base drag threshold in logical pixels (scaled by `scale_factor`).
const BASE_DRAG_THRESHOLD_PX: f32 = 8.0;

/// Magic tag identifying a heap-allocated `AndroidWindowState` wrapper.
/// Allows `getNativeWindow`, `createVkSurface`, and `destroyWindow` to
/// distinguish wrapped state pointers from raw `ANativeWindow*` handles.
const STATE_MAGIC: u64 = 0x5A47_414E_4452_4F49; // "ZGANDROI"

pub const AndroidWindowState = struct {
    magic: u64 = STATE_MAGIC,
    native_window: ?*anyopaque = null,
    scale_factor: f32 = 1.0,
    user_data: ?*anyopaque = null,
    text_input_callback: ?TextInputEventFn = null,
    key_ex_callback: ?KeyExEventFn = null,
    ime_visibility_callback: ?ImeVisibilityFn = null,

    // Single-finger touch tracking (tap vs vertical drag/scroll)
    touch_active: bool = false,
    touch_down_x: f32 = 0.0,
    touch_down_y: f32 = 0.0,
    touch_last_x: f32 = 0.0,
    touch_last_y: f32 = 0.0,
    touch_dragging: bool = false,
};

/// Process-global input callbacks (single-window contract, mirroring Wayland).
pub var global_pointer_callback: ?PointerEventFn = null;
pub var global_scroll_callback: ?ScrollEventFn = null;
pub var global_keyboard_callback: ?KeyboardEventFn = null;

pub fn setPointerCallback(cb: ?PointerEventFn) void {
    global_pointer_callback = cb;
}

pub fn setScrollCallback(cb: ?ScrollEventFn) void {
    global_scroll_callback = cb;
}

pub fn setKeyboardCallback(cb: ?KeyboardEventFn) void {
    global_keyboard_callback = cb;
}

fn asState(window: ?*anyopaque) ?*AndroidWindowState {
    const w = window orelse return null;
    if (@intFromPtr(w) % @alignOf(AndroidWindowState) != 0) return null;
    const candidate: *AndroidWindowState = @ptrCast(@alignCast(w));
    if (candidate.magic != STATE_MAGIC) return null;
    return candidate;
}

/// Allocates an `AndroidWindowState` wrapping `ANativeWindow*` via
/// `std.heap.c_allocator`. If `native_window` is already a wrapped state
/// pointer, returns it unchanged.
pub fn wrapNativeWindow(native_window: ?*anyopaque) ?*anyopaque {
    if (asState(native_window)) |existing| {
        return @ptrCast(existing);
    }
    const state = std.heap.c_allocator.create(AndroidWindowState) catch {
        std.debug.print("[Z-GRAPHICS] wrapNativeWindow: allocation failed\n", .{});
        return null;
    };
    state.* = .{
        .magic = STATE_MAGIC,
        .native_window = native_window,
    };
    return @ptrCast(state);
}

/// Updates the wrapped `ANativeWindow*` handle on an existing
/// `AndroidWindowState` (useful when Android recreates the surface on resume).
pub fn updateNativeWindow(window: ?*anyopaque, native_window: ?*anyopaque) void {
    const s = asState(window) orelse return;
    s.native_window = if (asState(native_window)) |other| other.native_window else native_window;
}

/// Returns the underlying `ANativeWindow*`. Handles both `*AndroidWindowState`
/// and raw `ANativeWindow*` fallback pointers cleanly.
pub fn getNativeWindow(window: ?*anyopaque) ?*anyopaque {
    const w = window orelse return null;
    if (asState(w)) |s| return s.native_window;
    return w;
}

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
    const native_win = getNativeWindow(window) orelse return false;
    if (pfn_proc_addr == null) return false;
    const getProcAddr: *const fn (?*anyopaque, [*:0]const u8) callconv(.c) ?*anyopaque = @ptrCast(@alignCast(pfn_proc_addr.?));
    const pfnCreateAndroid = @as(?PFN_vkCreateAndroidSurfaceKHR, @ptrCast(@alignCast(getProcAddr(instance, "vkCreateAndroidSurfaceKHR")))) orelse {
        std.debug.print("[Z-GRAPHICS] createVkSurface: vkCreateAndroidSurfaceKHR not found\n", .{});
        return false;
    };
    const android_create_info = VkAndroidSurfaceCreateInfoKHR{
        .window = native_win,
    };
    const res = pfnCreateAndroid(instance, &android_create_info, null, out_surface);
    std.debug.print("[Z-GRAPHICS] createVkSurface: vkCreateAndroidSurfaceKHR result={}\n", .{res});
    return res == 0;
}

/// Frees a wrapped `AndroidWindowState` and clears process-global callbacks.
/// Raw `ANativeWindow*` pointers passed directly are not freed.
pub fn destroyWindow(window: ?*anyopaque) void {
    const s = asState(window) orelse return;
    global_pointer_callback = null;
    global_scroll_callback = null;
    global_keyboard_callback = null;
    s.magic = 0;
    s.native_window = null;
    s.user_data = null;
    s.text_input_callback = null;
    s.key_ex_callback = null;
    s.ime_visibility_callback = null;
    std.heap.c_allocator.destroy(s);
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
    const s = asState(window) orelse return 1.0;
    return s.scale_factor;
}

pub fn setWindowScale(window: ?*anyopaque, scale: f32) void {
    const s = asState(window) orelse return;
    if (scale > 0.0) {
        s.scale_factor = scale;
    }
}

pub fn setWindowUserData(window: ?*anyopaque, user_data: ?*anyopaque) void {
    const s = asState(window) orelse return;
    s.user_data = user_data;
}

pub fn getWindowUserData(window: ?*anyopaque) ?*anyopaque {
    const s = asState(window) orelse return null;
    return s.user_data;
}

pub fn setTextInputCallback(window: ?*anyopaque, cb: ?TextInputEventFn) void {
    const s = asState(window) orelse return;
    s.text_input_callback = cb;
}

pub fn setKeyExCallback(window: ?*anyopaque, cb: ?KeyExEventFn) void {
    const s = asState(window) orelse return;
    s.key_ex_callback = cb;
}

pub fn setImeVisibilityCallback(window: ?*anyopaque, cb: ?ImeVisibilityFn) void {
    const s = asState(window) orelse return;
    s.ime_visibility_callback = cb;
}

pub fn requestImeVisibility(window: ?*anyopaque, visible: bool) void {
    const s = asState(window) orelse return;
    if (s.ime_visibility_callback) |cb| {
        cb(visible, s.user_data);
    }
}

/// Dispatches an Android single-finger touch event into pointer and scroll callbacks.
///
/// Action values:
/// - `0 = DOWN`: emits pointer motion + primary button down (`event_type=1, button=1, state=1`).
/// - `1 = UP`: emits scroll stop (if dragging) + primary button up (`event_type=2, button=1, state=0`).
/// - `2 = MOVE`: once vertical travel exceeds `8.0 * scale_factor`, marks drag active and
///   emits `scroll_cb(x, y, 0.0, -dy, 1, 0, 0)` (natural scroll sign) plus pointer motion
///   (`event_type=0, button=0, state=0`).
/// - `3 = CANCEL`: emits scroll stop (if dragging) + primary button up (if active) and resets state.
///
/// When `pointer_cb` or `scroll_cb` is `null`, falls back to the corresponding
/// process-global callback registered via `setPointerCallback`/`setScrollCallback`.
pub fn dispatchTouch(
    window: ?*anyopaque,
    action: u32,
    x: f32,
    y: f32,
    pointer_cb: ?PointerEventFn,
    scroll_cb: ?ScrollEventFn,
) void {
    const s = asState(window) orelse return;
    const active_pointer_cb = pointer_cb orelse global_pointer_callback;
    const active_scroll_cb = scroll_cb orelse global_scroll_callback;

    switch (action) {
        TOUCH_ACTION_DOWN => {
            s.touch_active = true;
            s.touch_dragging = false;
            s.touch_down_x = x;
            s.touch_down_y = y;
            s.touch_last_x = x;
            s.touch_last_y = y;
            if (active_pointer_cb) |cb| {
                cb(0, x, y, 0, 0); // motion
                cb(1, x, y, 1, 1); // down (primary/touch)
            }
        },
        TOUCH_ACTION_MOVE => {
            if (!s.touch_active) return;
            const dy = y - s.touch_last_y;
            const total_dy = @abs(y - s.touch_down_y);
            const scale = if (s.scale_factor > 0.0) s.scale_factor else 1.0;
            const threshold = BASE_DRAG_THRESHOLD_PX * scale;

            if (!s.touch_dragging and total_dy > threshold) {
                s.touch_dragging = true;
            }
            s.touch_last_x = x;
            s.touch_last_y = y;

            if (s.touch_dragging) {
                if (active_scroll_cb) |cb| {
                    // source=1 (finger), is_stop=0, natural scroll sign (-dy)
                    cb(x, y, 0.0, @as(f64, -dy), 1, 0, 0);
                }
            }
            if (active_pointer_cb) |cb| {
                cb(0, x, y, 0, 0); // motion
            }
        },
        TOUCH_ACTION_UP => {
            s.touch_last_x = x;
            s.touch_last_y = y;
            if (s.touch_dragging) {
                if (active_scroll_cb) |cb| {
                    cb(x, y, 0.0, 0.0, 1, 0, 1); // scroll stop
                }
            }
            if (active_pointer_cb) |cb| {
                cb(2, x, y, 1, 0); // up
            }
            s.touch_active = false;
            s.touch_dragging = false;
        },
        TOUCH_ACTION_CANCEL => {
            if (s.touch_dragging) {
                if (active_scroll_cb) |cb| {
                    cb(x, y, 0.0, 0.0, 1, 0, 1); // scroll stop
                }
            }
            if (s.touch_active) {
                if (active_pointer_cb) |cb| {
                    cb(2, x, y, 1, 0); // release pressed widget cleanly
                }
            }
            s.touch_active = false;
            s.touch_dragging = false;
        },
        else => {},
    }
}

/// Invokes the window's registered UTF-8 text input callback with `user_data`.
pub fn dispatchText(window: ?*anyopaque, text: [*]const u8, len: u32) void {
    const s = asState(window) orelse return;
    if (s.text_input_callback) |cb| {
        cb(text, len, s.user_data);
    }
}

/// Invokes the window's registered extended key callback with `user_data`.
pub fn dispatchKey(window: ?*anyopaque, scancode: u32, keysym: u32, state: u32, modifiers: u32) void {
    const s = asState(window) orelse return;
    if (s.key_ex_callback) |cb| {
        cb(scancode, keysym, state, modifiers, s.user_data);
    }
}
