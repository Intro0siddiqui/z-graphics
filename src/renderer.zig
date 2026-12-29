const std = @import("std");
const builtin = @import("builtin");
const zg = @import("lib.zig");
const shaders = @import("shaders");

pub const CompositorState = struct {
    surface: ?zg.ZawraGraphicsHandle,
    pipeline: ?zg.ZawraGraphicsPipeline,
    vertex_buffer: ?zg.ZawraGraphicsBuffer,
    width: u32,
    height: u32,
};

const quad_vertices = [_]f32{
    -1.0, -1.0, 0.0, 1.0,
    1.0,  -1.0, 1.0, 1.0,
    -1.0, 1.0,  0.0, 0.0,
    1.0,  1.0,  1.0, 0.0,
};

pub fn initializeState(surface: ?zg.ZawraGraphicsHandle, width: u32, height: u32) ?*CompositorState {
    if (surface == null) return null;

    const state = std.heap.page_allocator.create(CompositorState) catch return null;
    state.* = .{
        .surface = surface,
        .pipeline = null,
        .vertex_buffer = null,
        .width = width,
        .height = height,
    };

    const vert = shaders.vert;
    const frag = shaders.frag;
    const desc = zg.PipelineDesc{
        .vertex_shader = vert.ptr,
        .vertex_shader_len = vert.len,
        .pixel_shader = frag.ptr,
        .pixel_shader_len = frag.len,
    };

    state.pipeline = zg.ZG_CreatePipeline(surface.?, &desc);

    const vb = zg.ZG_CreateBuffer(surface.?, @sizeOf(@TypeOf(quad_vertices)), zg.BufferType.Vertex);
    state.vertex_buffer = vb;
    if (vb != null) {
        _ = zg.ZG_UploadBuffer(surface.?, vb.?, &quad_vertices, @sizeOf(@TypeOf(quad_vertices)));
    }

    return state;
}

pub fn renderLayer(state: *CompositorState) bool {
    if (state.surface == null or state.pipeline == null or state.vertex_buffer == null) return false;

    const cmd = zg.ZG_BeginCommandBuffer(state.surface.?) orelse return false;

    zg.ZG_CmdBindPipeline(cmd, state.pipeline.?);
    zg.ZG_CmdBindVertexBuffer(cmd, state.vertex_buffer.?, 0);
    zg.ZG_CmdDraw(cmd, 4, 1, 0, 0);

    zg.ZG_SubmitCommandBuffer(state.surface.?, cmd);
    zg.ZG_SwapBuffers(state.surface.?);

    return true;
}

pub fn destroyState(state: *CompositorState) void {
    const surface_opt = state.surface;
    if (state.vertex_buffer != null and surface_opt != null) {
        zg.ZG_DestroyBuffer(surface_opt.?, state.vertex_buffer.?);
    }
    if (state.pipeline != null and surface_opt != null) {
        zg.ZG_DestroyPipeline(surface_opt.?, state.pipeline.?);
    }
    if (surface_opt != null) {
        zg.ZG_DestroySurface(surface_opt.?);
    }
    std.heap.page_allocator.destroy(state);
}

pub fn resize(state: *CompositorState, new_width: u32, new_height: u32) bool {
    const old_surface = state.surface orelse {
        std.debug.print("[Z-GRAPHICS] CompositorState.resize: cannot resize with null surface ({d}x{d})\n", .{ new_width, new_height });
        return false;
    };
    if (new_width == 0 or new_height == 0) {
        std.debug.print("[Z-GRAPHICS] CompositorState.resize: refusing zero extent {d}x{d}\n", .{ new_width, new_height });
        return false;
    }

    // Only treat the surface as windowed when it actually has a window:
    // forcing this on macOS broke resizing headless (window == null) Metal
    // surfaces by skipping the recreate-surface path below.
    const is_windowed = if (builtin.os.tag == .linux) blk: {
        const vk_surface: *const zg.ZawraGraphicsSurface = @ptrCast(@alignCast(old_surface));
        break :blk vk_surface.window != null;
    } else if (builtin.os.tag == .macos) blk: {
        const metal_surface: *const zg.ZawraGraphicsSurface = @ptrCast(@alignCast(old_surface));
        break :blk metal_surface.window != null;
    } else if (builtin.os.tag == .windows) blk: {
        const d3d_surface: *const zg.ZawraGraphicsSurface = @ptrCast(@alignCast(old_surface));
        break :blk d3d_surface.hwnd != null;
    } else false;

    if (is_windowed) {
        if (builtin.os.tag == .linux or builtin.os.tag == .macos or builtin.os.tag == .windows) {
            if (!zg.recreateSwapchainChecked(old_surface, new_width, new_height)) {
                std.debug.print("[Z-GRAPHICS] CompositorState.resize: recreateSwapchain failed for windowed surface ({d}x{d}); keeping existing surface\n", .{ new_width, new_height });
                return false;
            }
            // Read back the clamped extent the backend/driver actually granted.
            const surf: *const zg.ZawraGraphicsSurface = @ptrCast(@alignCast(old_surface));
            state.width = surf.width;
            state.height = surf.height;
            return true;
        }
        std.debug.print("[Z-GRAPHICS] CompositorState.resize: windowed swapchain resize unsupported on {s} ({d}x{d}); keeping existing surface\n", .{ @tagName(builtin.os.tag), new_width, new_height });
        return false;
    }

    // Headless path (window == null): build replacement surface and resources
    // before tearing down the existing ones so state stays intact on failure.
    const new_surface = zg.ZG_CreateSurface(null, new_width, new_height) orelse {
        std.debug.print("[Z-GRAPHICS] CompositorState.resize: ZG_CreateSurface(null, {d}, {d}) failed; keeping existing headless surface\n", .{ new_width, new_height });
        return false;
    };
    var actual_width = new_width;
    var actual_height = new_height;
    if (builtin.os.tag == .linux or builtin.os.tag == .macos or builtin.os.tag == .windows) {
        // Read back the size the backend actually created the surface at.
        const new_surf: *const zg.ZawraGraphicsSurface = @ptrCast(@alignCast(new_surface));
        if (new_surf.width != 0) actual_width = new_surf.width;
        if (new_surf.height != 0) actual_height = new_surf.height;
    }

    const vert = shaders.vert;
    const frag = shaders.frag;
    const desc = zg.PipelineDesc{
        .vertex_shader = vert.ptr,
        .vertex_shader_len = vert.len,
        .pixel_shader = frag.ptr,
        .pixel_shader_len = frag.len,
    };
    const new_pipeline = zg.ZG_CreatePipeline(new_surface, &desc) orelse {
        std.debug.print("[Z-GRAPHICS] CompositorState.resize: ZG_CreatePipeline failed for headless surface ({d}x{d}); destroying replacement surface\n", .{ actual_width, actual_height });
        zg.ZG_DestroySurface(new_surface);
        return false;
    };

    const new_vb = zg.ZG_CreateBuffer(new_surface, @sizeOf(@TypeOf(quad_vertices)), zg.BufferType.Vertex) orelse {
        std.debug.print("[Z-GRAPHICS] CompositorState.resize: ZG_CreateBuffer failed for headless surface ({d}x{d}); destroying replacement resources\n", .{ actual_width, actual_height });
        zg.ZG_DestroyPipeline(new_surface, new_pipeline);
        zg.ZG_DestroySurface(new_surface);
        return false;
    };
    if (!zg.ZG_UploadBuffer(new_surface, new_vb, &quad_vertices, @sizeOf(@TypeOf(quad_vertices)))) {
        std.debug.print("[Z-GRAPHICS] CompositorState.resize: ZG_UploadBuffer failed for headless surface ({d}x{d}); destroying replacement resources\n", .{ actual_width, actual_height });
        zg.ZG_DestroyBuffer(new_surface, new_vb);
        zg.ZG_DestroyPipeline(new_surface, new_pipeline);
        zg.ZG_DestroySurface(new_surface);
        return false;
    }

    if (state.vertex_buffer) |vb| {
        zg.ZG_DestroyBuffer(old_surface, vb);
    }
    if (state.pipeline) |pipeline| {
        zg.ZG_DestroyPipeline(old_surface, pipeline);
    }
    zg.ZG_DestroySurface(old_surface);

    state.surface = new_surface;
    state.pipeline = new_pipeline;
    state.vertex_buffer = new_vb;
    state.width = actual_width;
    state.height = actual_height;

    return true;
}

// C-FFI Exports for Compositor Integration
pub export fn ZG_CompositorInitialize(surface: ?zg.ZawraGraphicsHandle, width: u32, height: u32) ?*CompositorState {
    return initializeState(surface, width, height);
}

pub export fn ZG_CompositorRenderLayer(state: *CompositorState) bool {
    return renderLayer(state);
}

pub export fn ZG_CompositorDestroy(state: *CompositorState) void {
    destroyState(state);
}

pub export fn ZG_CompositorResize(state: *CompositorState, new_width: u32, new_height: u32) bool {
    return resize(state, new_width, new_height);
}

pub export fn ZG_CompositorGetSurfaceHandle(state: *CompositorState) ?zg.ZawraGraphicsHandle {
    if (state.surface) |s| return s;
    return null;
}

test "resize rejects null surface and zero extents without mutating state" {
    var null_state = CompositorState{
        .surface = null,
        .pipeline = null,
        .vertex_buffer = null,
        .width = 640,
        .height = 480,
    };
    try std.testing.expect(!resize(&null_state, 800, 600));
    try std.testing.expectEqual(@as(u32, 640), null_state.width);
    try std.testing.expectEqual(@as(u32, 480), null_state.height);

    var dummy: u8 = 0;
    var state = CompositorState{
        .surface = @ptrCast(&dummy),
        .pipeline = null,
        .vertex_buffer = null,
        .width = 640,
        .height = 480,
    };
    try std.testing.expect(!resize(&state, 0, 600));
    try std.testing.expect(!resize(&state, 800, 0));
    try std.testing.expectEqual(@as(?zg.ZawraGraphicsHandle, @ptrCast(&dummy)), state.surface);
    try std.testing.expectEqual(@as(u32, 640), state.width);
    try std.testing.expectEqual(@as(u32, 480), state.height);
}

test "windowed resize failure preserves existing surface and dimensions" {
    if (builtin.os.tag != .linux) return;

    var fake_surface: zg.ZawraGraphicsSurface = undefined;
    var fake_window: u8 = 0;
    fake_surface.device = null;
    fake_surface.swapchain = null;
    fake_surface.window = @ptrCast(&fake_window);
    fake_surface.width = 800;
    fake_surface.height = 600;

    const handle: zg.ZawraGraphicsHandle = @ptrCast(&fake_surface);
    var state = CompositorState{
        .surface = handle,
        .pipeline = null,
        .vertex_buffer = null,
        .width = 800,
        .height = 600,
    };

    try std.testing.expect(!resize(&state, 1024, 768));
    try std.testing.expectEqual(@as(?zg.ZawraGraphicsHandle, handle), state.surface);
    try std.testing.expectEqual(@as(u32, 800), state.width);
    try std.testing.expectEqual(@as(u32, 600), state.height);
    try std.testing.expect(fake_surface.window != null);
}
