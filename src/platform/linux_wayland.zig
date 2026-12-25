const std = @import("std");
const builtin = @import("builtin");

const wl = @import("wayland_c");

extern "c" fn poll(fds: [*]wl_pollfd, nfds: c_ulong, timeout: c_int) callconv(.c) c_int;
const wl_pollfd = extern struct {
    fd: c_int,
    events: c_short,
    revents: c_short,
};
const POLLIN: c_short = 0x0001;
const POLLOUT: c_short = 0x0004;

extern "c" fn wl_display_prepare_read(display: *wl.wl_display) callconv(.c) c_int;
extern "c" fn wl_display_read_events(display: *wl.wl_display) callconv(.c) c_int;
extern "c" fn wl_display_cancel_read(display: *wl.wl_display) callconv(.c) void;

pub const PointerEventFn = *const fn (event_type: u32, x: f32, y: f32, button: u32, state: u32) callconv(.c) void;
pub const ScrollEventFn = *const fn (x: f32, y: f32, delta_x: f64, delta_y: f64, source: u32, time_ms: u32, is_stop: u32) callconv(.c) void;
pub const KeyboardEventFn = *const fn (key: u32, state: u32, modifiers: u32) callconv(.c) void;

/// Process-global input callbacks (single-window contract: one active window
/// per process). Cleared automatically in `destroyWindow`.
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

pub const WaylandWindowState = struct {
    display: *wl.wl_display,
    registry: *wl.wl_registry,
    compositor: ?*wl.wl_compositor = null,
    subcompositor: ?*wl.wl_subcompositor = null,
    wm_base: ?*wl.xdg_wm_base = null,
    seat: ?*wl.wl_seat = null,
    pointer: ?*wl.wl_pointer = null,
    keyboard: ?*wl.wl_keyboard = null,
    surface: *wl.wl_surface,
    xdg_surface: *wl.xdg_surface,
    toplevel: *wl.xdg_toplevel,
    configured: bool = false,
    width: u32,
    height: u32,
    pointer_x: f32 = 0,
    pointer_y: f32 = 0,
    pointer_button_state: u32 = 0,
    scroll_has_event: bool = false,
    scroll_delta_x: f64 = 0,
    scroll_delta_y: f64 = 0,
    scroll_source: u32 = 0,
    scroll_time: u32 = 0,
    scroll_is_stop: bool = false,
    shift_pressed: bool = false,
    ctrl_pressed: bool = false,
    alt_pressed: bool = false,
    meta_pressed: bool = false,
    caps_lock_active: bool = false,
    repeat_rate: i32 = 25,
    repeat_delay_ms: i32 = 400,
    repeat_key: ?u32 = null,
    repeat_next_ms: i64 = 0,
    resized: bool = false,
    should_close: bool = false,

    pub fn getWlDisplay(self: *const WaylandWindowState) *wl.wl_display {
        return self.display;
    }

    pub fn getWlSurface(self: *const WaylandWindowState) *wl.wl_surface {
        return self.surface;
    }

    pub fn getWlSubcompositor(self: *const WaylandWindowState) ?*wl.wl_subcompositor {
        return self.subcompositor;
    }

    pub fn getWlCompositor(self: *const WaylandWindowState) ?*wl.wl_compositor {
        return self.compositor;
    }
};

fn wl_fixed_to_f32(f: wl.wl_fixed_t) f32 {
    return @as(f32, @floatFromInt(f)) / 256.0;
}

fn pointer_enter(data: ?*anyopaque, pointer: ?*wl.wl_pointer, serial: u32, surface: ?*wl.wl_surface, sx: wl.wl_fixed_t, sy: wl.wl_fixed_t) callconv(.c) void {
    _ = pointer;
    _ = serial;
    _ = surface;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    state.pointer_x = wl_fixed_to_f32(sx);
    state.pointer_y = wl_fixed_to_f32(sy);
    if (global_pointer_callback) |cb| {
        cb(0, state.pointer_x, state.pointer_y, 0, 0); // 0 = motion
    }
}

fn pointer_leave(data: ?*anyopaque, pointer: ?*wl.wl_pointer, serial: u32, surface: ?*wl.wl_surface) callconv(.c) void {
    _ = pointer;
    _ = serial;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    if (surface != null and surface.? == state.surface) {
        if (global_pointer_callback) |cb| {
            cb(0, -1.0, -1.0, 0, 0);
        }
    }
}

fn pointer_motion(data: ?*anyopaque, pointer: ?*wl.wl_pointer, time: u32, sx: wl.wl_fixed_t, sy: wl.wl_fixed_t) callconv(.c) void {
    _ = pointer;
    _ = time;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    state.pointer_x = wl_fixed_to_f32(sx);
    state.pointer_y = wl_fixed_to_f32(sy);
    if (global_pointer_callback) |cb| {
        cb(0, state.pointer_x, state.pointer_y, 0, 0); // 0 = motion
    }
}

fn pointer_button(data: ?*anyopaque, pointer: ?*wl.wl_pointer, serial: u32, time: u32, button: u32, btn_state: u32) callconv(.c) void {
    _ = pointer;
    _ = serial;
    _ = time;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    state.pointer_button_state = btn_state;
    // Map linux BTN_LEFT (272 = 0x110) to 1, BTN_RIGHT (273) to 3, BTN_MIDDLE (274) to 2
    const wpe_btn: u32 = if (button == 272) 1 else if (button == 273) 3 else if (button == 274) 2 else button;
    const event_type: u32 = if (btn_state != 0) 1 else 2; // 1 = down, 2 = up
    if (global_pointer_callback) |cb| {
        cb(event_type, state.pointer_x, state.pointer_y, wpe_btn, btn_state);
    }
}

fn pointer_axis(data: ?*anyopaque, pointer: ?*wl.wl_pointer, time: u32, axis: u32, value: wl.wl_fixed_t) callconv(.c) void {
    _ = pointer;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    // WPE negates Wayland wl_pointer.axis fixed-point deltas.
    const delta: f64 = -@as(f64, @floatFromInt(value)) / 256.0;
    if (axis == 1) {
        state.scroll_delta_x += delta;
    } else if (axis == 0) {
        state.scroll_delta_y += delta;
    }
    state.scroll_time = time;
    state.scroll_has_event = true;
}

fn pointer_frame(data: ?*anyopaque, pointer: ?*wl.wl_pointer) callconv(.c) void {
    _ = pointer;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    if (state.scroll_has_event) {
        if (global_scroll_callback) |cb| {
            cb(
                state.pointer_x,
                state.pointer_y,
                state.scroll_delta_x,
                state.scroll_delta_y,
                state.scroll_source,
                state.scroll_time,
                if (state.scroll_is_stop) 1 else 0,
            );
        }
        state.scroll_has_event = false;
        state.scroll_delta_x = 0;
        state.scroll_delta_y = 0;
        state.scroll_is_stop = false;
    }
}

fn pointer_axis_source(data: ?*anyopaque, pointer: ?*wl.wl_pointer, axis_source: u32) callconv(.c) void {
    _ = pointer;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    // Map WL_POINTER_AXIS_SOURCE_* to WPEInputSource:
    // 0 (WHEEL) -> 0 (MOUSE), 1 (FINGER) -> 4 (TOUCHPAD), 2 (CONTINUOUS) -> 5 (TRACKPOINT)
    state.scroll_source = switch (axis_source) {
        1 => 4,
        2 => 5,
        else => 0,
    };
}

fn pointer_axis_stop(data: ?*anyopaque, pointer: ?*wl.wl_pointer, time: u32, axis: u32) callconv(.c) void {
    _ = pointer;
    _ = axis;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    state.scroll_is_stop = true;
    state.scroll_time = time;
    state.scroll_has_event = true;
}

fn pointer_axis_discrete(data: ?*anyopaque, pointer: ?*wl.wl_pointer, axis: u32, discrete: i32) callconv(.c) void {
    _ = data;
    _ = pointer;
    _ = axis;
    _ = discrete;
}

fn pointer_axis_value120(data: ?*anyopaque, pointer: ?*wl.wl_pointer, axis: u32, value120: i32) callconv(.c) void {
    _ = data;
    _ = pointer;
    _ = axis;
    _ = value120;
}

fn pointer_axis_relative_direction(data: ?*anyopaque, pointer: ?*wl.wl_pointer, axis: u32, direction: u32) callconv(.c) void {
    _ = data;
    _ = pointer;
    _ = axis;
    _ = direction;
}

const pointer_listener = wl.wl_pointer_listener{
    .enter = pointer_enter,
    .leave = pointer_leave,
    .motion = pointer_motion,
    .button = pointer_button,
    .axis = pointer_axis,
    .frame = pointer_frame,
    .axis_source = pointer_axis_source,
    .axis_stop = pointer_axis_stop,
    .axis_discrete = pointer_axis_discrete,
    .axis_value120 = pointer_axis_value120,
    .axis_relative_direction = pointer_axis_relative_direction,
};

fn keyboard_keymap(data: ?*anyopaque, keyboard: ?*wl.wl_keyboard, format: u32, fd: i32, size: u32) callconv(.c) void {
    _ = data;
    _ = keyboard;
    _ = format;
    _ = size;
    if (fd >= 0) {
        _ = std.os.linux.close(fd);
    }
}

fn keyboard_enter(data: ?*anyopaque, keyboard: ?*wl.wl_keyboard, serial: u32, surface: ?*wl.wl_surface, keys: ?*wl.wl_array) callconv(.c) void {
    _ = data;
    _ = keyboard;
    _ = serial;
    _ = surface;
    _ = keys;
}

fn buildModifiers(state: *const WaylandWindowState) u32 {
    var modifiers: u32 = 0;
    if (state.shift_pressed) modifiers |= (1 << 0); // bit 0 = Shift
    if (state.alt_pressed) modifiers |= (1 << 1); // bit 1 = Alt
    if (state.ctrl_pressed) modifiers |= (1 << 2); // bit 2 = Ctrl
    if (state.meta_pressed) modifiers |= (1 << 3); // bit 3 = Meta
    if (state.caps_lock_active) modifiers |= (1 << 4); // bit 4 = CapsLock
    return modifiers;
}

fn keyboard_leave(data: ?*anyopaque, keyboard: ?*wl.wl_keyboard, serial: u32, surface: ?*wl.wl_surface) callconv(.c) void {
    _ = keyboard;
    _ = serial;
    _ = surface;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    state.shift_pressed = false;
    state.ctrl_pressed = false;
    state.alt_pressed = false;
    state.meta_pressed = false;
    // Do NOT reset caps_lock_active on leave; wait for compositor keyboard_modifiers on enter.
    state.repeat_key = null;
}

fn keyboard_key(data: ?*anyopaque, keyboard: ?*wl.wl_keyboard, serial: u32, time: u32, key: u32, key_state: u32) callconv(.c) void {
    _ = keyboard;
    _ = serial;
    _ = time;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    const is_down = (key_state != 0);

    // Explicitly track modifier keys directly to prevent any ordering race with modifiers event
    if (key == 42 or key == 54) { // KEY_LEFTSHIFT, KEY_RIGHTSHIFT
        state.shift_pressed = is_down;
    } else if (key == 29 or key == 97) { // KEY_LEFTCTRL, KEY_RIGHTCTRL
        state.ctrl_pressed = is_down;
    } else if (key == 56 or key == 100) { // KEY_LEFTALT, KEY_RIGHTALT
        state.alt_pressed = is_down;
    } else if (key == 125 or key == 126) { // KEY_LEFTMETA, KEY_RIGHTMETA
        state.meta_pressed = is_down;
    }

    // Exclude modifier and lock keys from key repeat:
    // Shift (42, 54), Ctrl (29, 97), Alt (56, 100), Meta (125, 126),
    // CapsLock (58), NumLock (69), ScrollLock (70).
    const is_non_repeating = switch (key) {
        42, 54, 29, 97, 56, 100, 125, 126, 58, 69, 70 => true,
        else => false,
    };

    if (!is_non_repeating) {
        if (is_down and state.repeat_rate > 0) {
            state.repeat_key = key;
            state.repeat_next_ms = nowMs() + @as(i64, state.repeat_delay_ms);
        } else if (!is_down and state.repeat_key == key) {
            state.repeat_key = null;
        }
    }

    const modifiers = buildModifiers(state);

    if (global_keyboard_callback) |cb| {
        cb(key, key_state, modifiers);
    }
}

fn keyboard_modifiers(data: ?*anyopaque, keyboard: ?*wl.wl_keyboard, serial: u32, mods_depressed: u32, mods_latched: u32, mods_locked: u32, group: u32) callconv(.c) void {
    _ = keyboard;
    _ = serial;
    _ = group;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    const mods = mods_depressed | mods_latched;
    // Standard XKB modifier indices:
    // bit 0 (0x1)  = Shift
    // bit 1 (0x2)  = Lock (Caps Lock, in mods_locked)
    // bit 2 (0x4)  = Control
    // bit 3 (0x8)  = Mod1 (Alt)
    // bit 6 (0x40) = Mod4 (Super / Meta)
    state.shift_pressed = (mods & (1 << 0)) != 0;
    state.ctrl_pressed = (mods & (1 << 2)) != 0;
    state.alt_pressed = (mods & (1 << 3)) != 0;
    state.meta_pressed = (mods & (1 << 6)) != 0;
    state.caps_lock_active = (mods_locked & (1 << 1)) != 0;
}

fn nowMs() i64 {
    var ts: std.posix.timespec = .{ .sec = 0, .nsec = 0 };
    if (std.posix.system.clock_gettime(.MONOTONIC, &ts) != 0) return 0;
    return @as(i64, ts.sec) * 1000 + @divTrunc(@as(i64, ts.nsec), 1_000_000);
}

fn keyboard_repeat_info(data: ?*anyopaque, keyboard: ?*wl.wl_keyboard, rate: i32, delay: i32) callconv(.c) void {
    _ = keyboard;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    state.repeat_rate = rate;
    state.repeat_delay_ms = @max(delay, 0);
    if (rate <= 0) {
        state.repeat_key = null;
    }
}

const keyboard_listener = wl.wl_keyboard_listener{
    .keymap = keyboard_keymap,
    .enter = keyboard_enter,
    .leave = keyboard_leave,
    .key = keyboard_key,
    .modifiers = keyboard_modifiers,
    .repeat_info = keyboard_repeat_info,
};

fn seat_capabilities(data: ?*anyopaque, seat: ?*wl.wl_seat, capabilities: u32) callconv(.c) void {
    if (data == null or seat == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    const WL_SEAT_CAPABILITY_POINTER: u32 = 1;
    const WL_SEAT_CAPABILITY_KEYBOARD: u32 = 2;

    if ((capabilities & WL_SEAT_CAPABILITY_POINTER) != 0 and state.pointer == null) {
        state.pointer = wl.wl_seat_get_pointer(seat);
        if (state.pointer) |ptr| {
            _ = wl.wl_pointer_add_listener(ptr, &pointer_listener, state);
        }
    } else if ((capabilities & WL_SEAT_CAPABILITY_POINTER) == 0 and state.pointer != null) {
        wl.wl_pointer_release(state.pointer.?);
        state.pointer = null;
    }

    if ((capabilities & WL_SEAT_CAPABILITY_KEYBOARD) != 0 and state.keyboard == null) {
        state.keyboard = wl.wl_seat_get_keyboard(seat);
        if (state.keyboard) |kbd| {
            _ = wl.wl_keyboard_add_listener(kbd, &keyboard_listener, state);
        }
    } else if ((capabilities & WL_SEAT_CAPABILITY_KEYBOARD) == 0 and state.keyboard != null) {
        wl.wl_keyboard_release(state.keyboard.?);
        state.keyboard = null;
        state.repeat_key = null;
        state.shift_pressed = false;
        state.ctrl_pressed = false;
        state.alt_pressed = false;
        state.meta_pressed = false;
    }
}

fn seat_name(data: ?*anyopaque, seat: ?*wl.wl_seat, name: [*c]const u8) callconv(.c) void {
    _ = data;
    _ = seat;
    _ = name;
}

const seat_listener = wl.wl_seat_listener{
    .capabilities = seat_capabilities,
    .name = seat_name,
};

fn registry_global(data: ?*anyopaque, reg: ?*wl.wl_registry, name: u32, interface: [*c]const u8, version: u32) callconv(.c) void {
    if (data == null or reg == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    const iface = std.mem.span(interface);
    if (std.mem.eql(u8, iface, "wl_compositor")) {
        state.compositor = @ptrCast(wl.wl_registry_bind(reg, name, &wl.wl_compositor_interface, 4));
    } else if (std.mem.eql(u8, iface, "wl_subcompositor")) {
        state.subcompositor = @ptrCast(wl.wl_registry_bind(reg, name, &wl.wl_subcompositor_interface, 1));
    } else if (std.mem.eql(u8, iface, "xdg_wm_base")) {
        state.wm_base = @ptrCast(wl.wl_registry_bind(reg, name, &wl.xdg_wm_base_interface, 1));
    } else if (std.mem.eql(u8, iface, "wl_seat")) {
        state.seat = @ptrCast(wl.wl_registry_bind(reg, name, &wl.wl_seat_interface, @min(version, 9)));
        if (state.seat) |seat| {
            _ = wl.wl_seat_add_listener(seat, &seat_listener, state);
        }
    }
}

fn registry_remove(data: ?*anyopaque, reg: ?*wl.wl_registry, name: u32) callconv(.c) void {
    _ = data;
    _ = reg;
    _ = name;
}

const reg_listener = wl.wl_registry_listener{
    .global = registry_global,
    .global_remove = registry_remove,
};

fn xdg_wm_base_ping(data: ?*anyopaque, wm_base: ?*wl.xdg_wm_base, serial: u32) callconv(.c) void {
    _ = data;
    wl.xdg_wm_base_pong(wm_base, serial);
}

const wm_base_listener = wl.xdg_wm_base_listener{
    .ping = xdg_wm_base_ping,
};

fn xdg_surface_configure(data: ?*anyopaque, xdg_surface: ?*wl.xdg_surface, serial: u32) callconv(.c) void {
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    wl.xdg_surface_ack_configure(xdg_surface, serial);
    if (state.configured) {
        // Complete the xdg-shell configure transaction even when width/height are unchanged
        // (e.g. activated/deactivated on workspace switch); without commit(), River stalls on timed_out_acked.
        wl.wl_surface_commit(state.surface);
    }
    state.configured = true;
}

const xdg_surface_listener = wl.xdg_surface_listener{
    .configure = xdg_surface_configure,
};

fn xdg_toplevel_configure(data: ?*anyopaque, toplevel: ?*wl.xdg_toplevel, width: i32, height: i32, states: ?*wl.wl_array) callconv(.c) void {
    _ = toplevel;
    _ = states;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    if (width > 0 and height > 0) {
        const uw: u32 = @intCast(width);
        const uh: u32 = @intCast(height);
        if (state.width != uw or state.height != uh) {
            state.width = uw;
            state.height = uh;
            state.resized = true;
        }
    }
}

fn xdg_toplevel_close(data: ?*anyopaque, toplevel: ?*wl.xdg_toplevel) callconv(.c) void {
    _ = toplevel;
    if (data == null) return;
    const state: *WaylandWindowState = @ptrCast(@alignCast(data.?));
    state.should_close = true;
}

const xdg_toplevel_listener = wl.xdg_toplevel_listener{
    .configure = xdg_toplevel_configure,
    .close = xdg_toplevel_close,
};

extern "c" fn getenv(name: [*:0]const u8) callconv(.c) ?[*:0]const u8;

pub fn createWindow(width: u32, height: u32) ?*WaylandWindowState {
    if (builtin.os.tag != .linux) return null;

    const wayland_display = getenv("WAYLAND_DISPLAY");
    if (wayland_display == null) {
        return null;
    }
    const display_str = std.mem.span(wayland_display.?);
    if (display_str.len == 0) {
        return null;
    }

    std.debug.print("[Z-GRAPHICS] createWindow: connecting to Wayland ({s})\n", .{display_str});
    const dpy = wl.wl_display_connect(null) orelse {
        std.debug.print("[Z-GRAPHICS] createWindow: wl_display_connect failed\n", .{});
        return null;
    };

    const state = std.heap.page_allocator.create(WaylandWindowState) catch {
        wl.wl_display_disconnect(dpy);
        return null;
    };

    const reg = wl.wl_display_get_registry(dpy) orelse {
        wl.wl_display_disconnect(dpy);
        std.heap.page_allocator.destroy(state);
        return null;
    };

    state.* = .{
        .display = dpy,
        .registry = reg,
        .compositor = null,
        .subcompositor = null,
        .wm_base = null,
        .surface = undefined,
        .xdg_surface = undefined,
        .toplevel = undefined,
        .configured = false,
        .width = width,
        .height = height,
    };

    _ = wl.wl_registry_add_listener(reg, &reg_listener, state);
    _ = wl.wl_display_roundtrip(dpy);

    if (state.compositor == null or state.wm_base == null) {
        std.debug.print("[Z-GRAPHICS] createWindow: missing wl_compositor or xdg_wm_base\n", .{});
        wl.wl_registry_destroy(reg);
        wl.wl_display_disconnect(dpy);
        std.heap.page_allocator.destroy(state);
        return null;
    }

    _ = wl.xdg_wm_base_add_listener(state.wm_base, &wm_base_listener, state);

    const surface = wl.wl_compositor_create_surface(state.compositor) orelse {
        wl.wl_registry_destroy(reg);
        wl.wl_display_disconnect(dpy);
        std.heap.page_allocator.destroy(state);
        return null;
    };
    state.surface = surface;

    const xdg_surface = wl.xdg_wm_base_get_xdg_surface(state.wm_base, surface) orelse {
        wl.wl_surface_destroy(surface);
        wl.wl_registry_destroy(reg);
        wl.wl_display_disconnect(dpy);
        std.heap.page_allocator.destroy(state);
        return null;
    };
    state.xdg_surface = xdg_surface;
    _ = wl.xdg_surface_add_listener(xdg_surface, &xdg_surface_listener, state);

    const toplevel = wl.xdg_surface_get_toplevel(xdg_surface) orelse {
        wl.xdg_surface_destroy(xdg_surface);
        wl.wl_surface_destroy(surface);
        wl.wl_registry_destroy(reg);
        wl.wl_display_disconnect(dpy);
        std.heap.page_allocator.destroy(state);
        return null;
    };
    state.toplevel = toplevel;
    _ = wl.xdg_toplevel_add_listener(toplevel, &xdg_toplevel_listener, state);

    wl.xdg_toplevel_set_title(toplevel, "Zawra Browser");
    wl.xdg_toplevel_set_app_id(toplevel, "zawra-shell");

    wl.wl_surface_commit(surface);
    var tries: usize = 0;
    while (!state.configured and tries < 20) : (tries += 1) {
        if (wl.wl_display_roundtrip(dpy) < 0) break;
    }

    std.debug.print("[Z-GRAPHICS] createWindow: Wayland window successfully created {}x{} (configured={})\n", .{ width, height, state.configured });
    return state;
}

const VkWaylandSurfaceCreateInfoKHR = extern struct {
    sType: u32 = 1000006000,
    pNext: ?*const anyopaque = null,
    flags: u32 = 0,
    display: ?*anyopaque,
    surface: ?*anyopaque,
};

const PFN_vkCreateWaylandSurfaceKHR = *const fn (
    instance: ?*anyopaque,
    pCreateInfo: *const VkWaylandSurfaceCreateInfoKHR,
    pAllocator: ?*const anyopaque,
    pSurface: *?*anyopaque,
) callconv(.c) i32;

pub fn createVkSurface(
    instance: ?*anyopaque,
    pfn_proc_addr: ?*const anyopaque,
    window: *WaylandWindowState,
    out_surface: *?*anyopaque,
) bool {
    if (pfn_proc_addr == null) return false;
    const getProcAddr: *const fn (?*anyopaque, [*:0]const u8) callconv(.c) ?*anyopaque = @ptrCast(@alignCast(pfn_proc_addr.?));
    const pfnCreateWayland = @as(?PFN_vkCreateWaylandSurfaceKHR, @ptrCast(@alignCast(getProcAddr(instance, "vkCreateWaylandSurfaceKHR")))) orelse {
        std.debug.print("[Z-GRAPHICS] createVkSurface: vkCreateWaylandSurfaceKHR not found\n", .{});
        return false;
    };
    const wayland_info = VkWaylandSurfaceCreateInfoKHR{
        .display = @ptrCast(window.display),
        .surface = @ptrCast(window.surface),
    };
    const res = pfnCreateWayland(instance, &wayland_info, null, out_surface);
    std.debug.print("[Z-GRAPHICS] createVkSurface: vkCreateWaylandSurfaceKHR result={}\n", .{res});
    return res == 0;
}

pub fn destroyWindow(state: *WaylandWindowState) void {
    global_pointer_callback = null;
    global_scroll_callback = null;
    global_keyboard_callback = null;
    if (state.pointer) |p| wl.wl_pointer_release(p);
    if (state.keyboard) |k| wl.wl_keyboard_release(k);
    if (state.seat) |s| wl.wl_seat_release(s);
    wl.xdg_toplevel_destroy(state.toplevel);
    wl.xdg_surface_destroy(state.xdg_surface);
    wl.wl_surface_destroy(state.surface);
    if (state.subcompositor) |sub| wl.wl_subcompositor_destroy(sub);
    if (state.wm_base) |wb| wl.xdg_wm_base_destroy(wb);
    if (state.compositor) |c| wl.wl_compositor_destroy(c);
    wl.wl_registry_destroy(state.registry);
    wl.wl_display_disconnect(state.display);
    std.heap.page_allocator.destroy(state);
}

pub export fn ZG_Wayland_GetDisplay(state: ?*WaylandWindowState) ?*anyopaque {
    if (state) |s| return @ptrCast(s.getWlDisplay());
    return null;
}

pub export fn ZG_Wayland_GetSurface(state: ?*WaylandWindowState) ?*anyopaque {
    if (state) |s| return @ptrCast(s.getWlSurface());
    return null;
}

pub export fn ZG_Wayland_GetSubcompositor(state: ?*WaylandWindowState) ?*anyopaque {
    if (state) |s| {
        if (s.getWlSubcompositor()) |sub| return @ptrCast(sub);
    }
    return null;
}

pub export fn ZG_Wayland_GetCompositor(state: ?*WaylandWindowState) ?*anyopaque {
    if (state) |s| {
        if (s.getWlCompositor()) |comp| return @ptrCast(comp);
    }
    return null;
}

pub fn checkResize(state: *WaylandWindowState, out_w: *u32, out_h: *u32) bool {
    if (state.resized) {
        state.resized = false;
        out_w.* = state.width;
        out_h.* = state.height;
        return true;
    }
    return false;
}

pub fn shouldClose(state: *const WaylandWindowState) bool {
    return state.should_close;
}

pub fn getPollFd(state: *const WaylandWindowState) i32 {
    return @intCast(wl.wl_display_get_fd(state.display));
}

pub fn getNextRepeatTimeoutMs(state: *const WaylandWindowState) i32 {
    if (state.keyboard == null or state.repeat_rate <= 0) return -1;
    const rkey = state.repeat_key orelse return -1;
    if (rkey == 0) return -1;
    const remaining = @max(@as(i64, 0), state.repeat_next_ms - nowMs());
    return @intCast(@min(remaining, @as(i64, std.math.maxInt(i32))));
}

threadlocal var in_repeat_cb: bool = false;

fn tickKeyRepeat(state: *WaylandWindowState) void {
    if (in_repeat_cb) return;
    const rate = state.repeat_rate;
    if (state.keyboard == null or rate <= 0) return;
    const rkey = state.repeat_key orelse return;
    const now = nowMs();
    if (now < state.repeat_next_ms) return;

    const modifiers = buildModifiers(state);

    const interval_ms = @max(@as(i64, 1), @divTrunc(@as(i64, 1000), @as(i64, rate)));
    const next = state.repeat_next_ms + interval_ms;
    state.repeat_next_ms = if (now - next > interval_ms * 2)
        now + interval_ms
    else
        @max(next, now + 1);

    const cb = global_keyboard_callback orelse return;
    in_repeat_cb = true;
    defer in_repeat_cb = false;
    cb(rkey, 1, modifiers);
}

fn flushDisplay(state: *WaylandWindowState) bool {
    const fd = wl.wl_display_get_fd(state.display);
    var attempts: u8 = 0;
    while (true) {
        const rc = wl.wl_display_flush(state.display);
        if (rc >= 0) return true;
        const err_no = std.c.errno(rc);
        if (err_no == .INTR) continue;
        if (err_no == .AGAIN) {
            attempts += 1;
            if (attempts > 4) return true;
            var pfd = wl_pollfd{
                .fd = fd,
                .events = POLLOUT,
                .revents = 0,
            };
            const prc = while (true) {
                const r = poll(@ptrCast(&pfd), 1, 0);
                if (r < 0 and std.c.errno(r) == .INTR) continue;
                break r;
            };
            if (prc > 0 and (pfd.revents & POLLOUT) != 0) {
                continue;
            }
            if (prc < 0) {
                std.debug.print("[Z-GRAPHICS] FATAL: poll(POLLOUT) failed (rc={d})\n", .{prc});
                state.should_close = true;
                return false;
            }
            // Socket send buffer temporarily full; retry on next flush cycle.
            return true;
        }
        const disp_err = wl.wl_display_get_error(state.display);
        std.debug.print("[Z-GRAPHICS] FATAL: wl_display_flush failed (display error={d}, errno={s})\n", .{ disp_err, @tagName(err_no) });
        state.should_close = true;
        return false;
    }
}

pub fn flush(state: *WaylandWindowState) void {
    // Drain queued events FIRST so any xdg_surface_ack_configure / wl_surface_commit /
    // xdg_wm_base_pong emitted by callbacks is flushed to the compositor socket before
    // the caller sleeps in poll().
    if (wl.wl_display_dispatch_pending(state.display) < 0) {
        const err = wl.wl_display_get_error(state.display);
        std.debug.print("[Z-GRAPHICS] FATAL: wl_display_dispatch_pending failed (display error={d})\n", .{err});
        state.should_close = true;
        return;
    }
    tickKeyRepeat(state);
    _ = flushDisplay(state);
}

pub fn dispatchEvents(state: *WaylandWindowState) void {
    while (wl_display_prepare_read(state.display) != 0) {
        if (wl.wl_display_dispatch_pending(state.display) < 0) {
            const err = wl.wl_display_get_error(state.display);
            std.debug.print("[Z-GRAPHICS] FATAL: wl_display_dispatch_pending failed (display error={d})\n", .{err});
            state.should_close = true;
            return;
        }
    }

    if (!flushDisplay(state)) {
        wl_display_cancel_read(state.display);
        return;
    }

    var pfd = wl_pollfd{
        .fd = wl.wl_display_get_fd(state.display),
        .events = POLLIN,
        .revents = 0,
    };
    const ready = while (true) {
        const rc = poll(@ptrCast(&pfd), 1, 0);
        if (rc < 0 and std.c.errno(rc) == .INTR) continue;
        break rc;
    };
    if (ready > 0 and (pfd.revents & POLLIN) != 0) {
        if (wl_display_read_events(state.display) < 0) {
            const err = wl.wl_display_get_error(state.display);
            std.debug.print("[Z-GRAPHICS] FATAL: wl_display_read_events failed (display error={d})\n", .{err});
            state.should_close = true;
            return;
        }
        if (wl.wl_display_dispatch_pending(state.display) < 0) {
            const err = wl.wl_display_get_error(state.display);
            std.debug.print("[Z-GRAPHICS] FATAL: wl_display_dispatch_pending failed (display error={d})\n", .{err});
            state.should_close = true;
            return;
        }
    } else if (ready < 0) {
        wl_display_cancel_read(state.display);
        std.debug.print("[Z-GRAPHICS] FATAL: poll(wl_display) failed (rc={d})\n", .{ready});
        state.should_close = true;
        return;
    } else {
        wl_display_cancel_read(state.display);
    }

    tickKeyRepeat(state);
}

pub fn setChildSurfaceDesync(subsurface: ?*anyopaque) void {
    if (builtin.is_test) return;
    const sub_ptr = subsurface orelse return;
    const sub: *wl.wl_subsurface = @ptrCast(sub_ptr);
    wl.wl_subsurface_set_desync(sub);
}

pub fn setChildSurfacePassthroughInput(compositor: ?*anyopaque, child_surface: ?*anyopaque) void {
    if (builtin.is_test) return;
    const comp_ptr = compositor orelse return;
    const surf_ptr = child_surface orelse return;
    const comp: *wl.wl_compositor = @ptrCast(comp_ptr);
    const surf: *wl.wl_surface = @ptrCast(surf_ptr);
    const region = wl.wl_compositor_create_region(comp) orelse return;
    wl.wl_surface_set_input_region(surf, region);
    wl.wl_surface_commit(surf);
    wl.wl_region_destroy(region);
}

/// Shows and positions a desynchronized child subsurface relative to its parent.
/// When `parent_surface` is null, no parent commit is issued here, so the caller
/// must commit the parent surface for the position update to take effect.
pub fn showChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque, x: i32, y: i32) void {
    if (builtin.is_test) return;
    const sub_ptr = subsurface orelse return;
    const sub: *wl.wl_subsurface = @ptrCast(sub_ptr);
    wl.wl_subsurface_set_desync(sub);
    wl.wl_subsurface_set_position(sub, x, y);
    if (parent_surface) |parent_ptr| {
        const parent: *wl.wl_surface = @ptrCast(parent_ptr);
        wl.wl_subsurface_place_above(sub, parent);
        wl.wl_surface_commit(parent);
    }
}

/// Lowers the child subsurface below `parent_surface` and commits the parent.
/// This does not unmap or release the child buffer; call `detachChildSurface`
/// if the child surface should also be detached.
pub fn hideChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque) void {
    if (builtin.is_test) return;
    const sub_ptr = subsurface orelse return;
    const parent_ptr = parent_surface orelse return;
    const sub: *wl.wl_subsurface = @ptrCast(sub_ptr);
    const parent: *wl.wl_surface = @ptrCast(parent_ptr);
    wl.wl_subsurface_place_below(sub, parent);
    wl.wl_surface_commit(parent);
}

pub fn detachChildSurface(child_surface: ?*anyopaque) void {
    if (builtin.is_test) return;
    const surf_ptr = child_surface orelse return;
    const surf: *wl.wl_surface = @ptrCast(surf_ptr);
    wl.wl_surface_attach(surf, null, 0, 0);
    wl.wl_surface_commit(surf);
}
