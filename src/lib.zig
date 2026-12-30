// src/lib.zig: Zawra Graphics OS Abstraction (RHI)
const std = @import("std");
const builtin = @import("builtin");

// Platform-specific backends
const vulkan = if (builtin.os.tag == .linux) @import("vulkan.zig") else struct {};
const macos_metal = if (builtin.os.tag == .macos) @import("macos_metal.zig") else struct {};
const windows_d3d12 = if (builtin.os.tag == .windows) @import("windows_d3d12.zig") else struct {};
const c_abi = @import("vulkan/c_abi.zig");
const compositor = @import("renderer.zig");
pub const platform = @import("platform.zig");
pub const setChildSurfaceDesync = platform.setChildSurfaceDesync;
pub const setChildSurfacePassthroughInput = platform.setChildSurfacePassthroughInput;
pub const showChildSurface = platform.showChildSurface;
pub const hideChildSurface = platform.hideChildSurface;
pub const detachChildSurface = platform.detachChildSurface;
pub const getWindowPollFd = platform.getWindowPollFd;
pub const getNextRepeatTimeoutMs = platform.getNextRepeatTimeoutMs;
pub const setWindowTitle = platform.setWindowTitle;
pub const getWindowScale = platform.getWindowScale;
pub const setWindowScale = platform.setWindowScale;
pub const setWindowUserData = platform.setWindowUserData;
pub const getWindowUserData = platform.getWindowUserData;
pub const setTextInputCallback = platform.setTextInputCallback;
pub const setKeyExCallback = platform.setKeyExCallback;
pub const setImeVisibilityCallback = platform.setImeVisibilityCallback;
pub const requestImeVisibility = platform.requestImeVisibility;
pub const requestFrameCallback = platform.requestFrameCallback;
pub const hasFrameCallbackPending = platform.hasFrameCallbackPending;
pub const consumeFrameReady = platform.consumeFrameReady;
pub const isWindowSuspended = platform.isWindowSuspended;

export fn _force_zgraphics_exports() void {
    _ = compositor.ZG_CompositorInitialize;
    _ = compositor.ZG_CompositorRenderLayer;
    _ = compositor.ZG_CompositorDestroy;
    _ = compositor.ZG_CompositorResize;
    _ = compositor.ZG_CompositorGetSurfaceHandle;
    _ = ZG_ExportSurfaceDMABuf;
    _ = ZG_ImportTextureDMABufMultiPlane;
    _ = ZG_QuerySupportedDMABufFormats;
    _ = ZG_ExportSurfaceSharedHandle;
    _ = ZG_ExportSurfaceFD;
    _ = ZG_ExportSurfaceIOSurface;
    _ = ZG_GetExternalSurfaceKind;
    _ = ZG_ImportTextureSurface;
    _ = ZG_GetWaylandDisplay;
    _ = ZG_GetWaylandSurface;
    _ = ZG_GetWaylandSubcompositor;
    _ = ZG_GetWaylandCompositor;
    _ = ZG_GetWindowPollFd;
    _ = ZG_GetNextRepeatTimeoutMs;
    _ = ZG_RequestFrameCallback;
    _ = ZG_HasFrameCallbackPending;
    _ = ZG_ConsumeFrameReady;
    _ = ZG_IsWindowSuspended;
    _ = ZG_SetWindowTitle;
    _ = ZG_GetWindowScale;
    _ = ZG_SetWindowScale;
    _ = ZG_SetWindowUserData;
    _ = ZG_GetWindowUserData;
    _ = ZG_SetTextInputCallback;
    _ = ZG_SetKeyExCallback;
    _ = ZG_GetWindowBackendKind;
    _ = ZG_GetNativeDisplayHandle;
    _ = ZG_GetNativeSurfaceHandle;
    _ = ZG_SetChildSurfaceDesync;
    _ = ZG_SetChildSurfacePassthroughInput;
    _ = ZG_ShowChildSurface;
    _ = ZG_HideChildSurface;
    _ = ZG_DetachChildSurface;
    _ = ZG_CmdPushConstants;
    _ = ZG_CmdBindIndexBuffer;
    _ = ZG_CmdDrawIndexed;
    _ = ZG_DetachNativeWindow;
    _ = ZG_ReplaceNativeWindow;
    _ = ZG_SetImeVisibilityCallback;
    _ = ZG_RequestImeVisibility;
    _ = ZG_AndroidWrapNativeWindow;
    _ = ZG_AndroidDispatchTouch;
    _ = ZG_AndroidDispatchText;
    _ = ZG_AndroidDispatchKey;
    _ = ZG_GetVulkanContext;
}

/// The internal structure representing a graphics surface.
pub const ZawraGraphicsSurface = if (builtin.os.tag == .linux)
    vulkan.VulkanSurface
else if (builtin.os.tag == .macos)
    macos_metal.MetalSurface
else if (builtin.os.tag == .windows)
    windows_d3d12.D3D12Surface
else
    struct { dummy: u8 };

pub const ZawraGraphicsHandle = *anyopaque;
pub const ZawraGraphicsWindow = ZawraGraphicsHandle;
pub const ZawraGraphicsBuffer = *anyopaque;
pub const ZawraGraphicsCommandBuffer = *anyopaque;
pub const ZawraGraphicsPipeline = *anyopaque;
pub const ZawraGraphicsComputePipeline = *anyopaque;
pub const ZawraGraphicsShaderModule = *anyopaque;

pub const ZawraGraphicsVertexBinding = extern struct {
    binding: u32,
    stride: u32,
    input_rate: u32,
};

pub const ZawraGraphicsVertexAttribute = extern struct {
    location: u32,
    binding: u32,
    format: u32,
    offset: u32,
};

pub const ZawraGraphicsStorageBinding = extern struct {
    binding: u32,
    descriptor_type: u32,
};

pub const BufferType = enum(u32) {
    Vertex = 1,
    Index = 2,
    Uniform = 3,
};

pub const PipelineDesc = extern struct {
    vertex_shader: ?[*]const u8,
    vertex_shader_len: usize,
    pixel_shader: ?[*]const u8,
    pixel_shader_len: usize,
    blend_enable: u32 = 0,
    src_color_blend_factor: u32 = 0,
    dst_color_blend_factor: u32 = 0,
    color_blend_op: u32 = 0,
    src_alpha_blend_factor: u32 = 0,
    dst_alpha_blend_factor: u32 = 0,
    alpha_blend_op: u32 = 0,
};

pub export fn ZG_Initialize() bool {
    return true;
}

/// Creates a graphics surface bound to an optional caller-owned `window`
/// (pass `null` for an offscreen surface).
///
/// Ownership: `window` remains owned by the caller; `ZG_DestroySurface` does
/// not destroy `window`. Call `ZG_DestroyWindow` separately when done.
pub export fn ZG_CreateSurface(window: ?ZawraGraphicsHandle, width: u32, height: u32) ?ZawraGraphicsHandle {
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createSurface(window, width, height));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createSurface(window, width, height));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createSurface(window, width, height));
    return null;
}

/// Destroys a graphics surface created by `ZG_CreateSurface`.
///
/// Ownership & lifetime invariants:
/// - Does NOT destroy the `window` handle passed to `ZG_CreateSurface`; the
///   caller retains ownership and must call `ZG_DestroyWindow` separately.
/// - Parent-outlives-children: all child resources created from this surface
///   (buffers, pipelines, compute pipelines, shader modules, textures,
///   framebuffers, renderbuffers, timer queries, MRT/stencil surfaces) MUST be
///   destroyed before calling `ZG_DestroySurface`.
pub export fn ZG_DestroySurface(handle: ZawraGraphicsHandle) void {
    if (builtin.os.tag == .linux) vulkan.destroySurface(@ptrCast(@alignCast(handle)));
    if (builtin.os.tag == .macos) macos_metal.destroySurface(@ptrCast(@alignCast(handle)));
    if (builtin.os.tag == .windows) windows_d3d12.destroySurface(@ptrCast(@alignCast(handle)));
}

pub const ZawraVulkanContext = extern struct {
    instance: ?*anyopaque = null,
    physical_device: ?*anyopaque = null,
    device: ?*anyopaque = null,
    queue: ?*anyopaque = null,
    graphics_queue_family: u32 = 0,
    api_version: u32 = 0,
    get_instance_proc_addr: ?*const anyopaque = null,
    get_device_proc_addr: ?*const anyopaque = null,
};

comptime {
    if (@sizeOf(*anyopaque) == 8) {
        if (@sizeOf(ZawraVulkanContext) != 56) @compileError("ZawraVulkanContext ABI size mismatch");
        if (@alignOf(ZawraVulkanContext) != 8) @compileError("ZawraVulkanContext ABI alignment mismatch");
        if (@offsetOf(ZawraVulkanContext, "instance") != 0) @compileError("ZawraVulkanContext.instance offset mismatch");
        if (@offsetOf(ZawraVulkanContext, "physical_device") != 8) @compileError("ZawraVulkanContext.physical_device offset mismatch");
        if (@offsetOf(ZawraVulkanContext, "device") != 16) @compileError("ZawraVulkanContext.device offset mismatch");
        if (@offsetOf(ZawraVulkanContext, "queue") != 24) @compileError("ZawraVulkanContext.queue offset mismatch");
        if (@offsetOf(ZawraVulkanContext, "graphics_queue_family") != 32) @compileError("ZawraVulkanContext.graphics_queue_family offset mismatch");
        if (@offsetOf(ZawraVulkanContext, "api_version") != 36) @compileError("ZawraVulkanContext.api_version offset mismatch");
        if (@offsetOf(ZawraVulkanContext, "get_instance_proc_addr") != 40) @compileError("ZawraVulkanContext.get_instance_proc_addr offset mismatch");
        if (@offsetOf(ZawraVulkanContext, "get_device_proc_addr") != 48) @compileError("ZawraVulkanContext.get_device_proc_addr offset mismatch");
    }
}

pub export fn ZG_GetVulkanContext(handle: ?ZawraGraphicsHandle, out_ctx: ?*ZawraVulkanContext) callconv(.c) bool {
    const out = out_ctx orelse return false;
    out.* = .{};
    const h = handle orelse return false;
    if (builtin.os.tag == .linux) {
        return vulkan.getVulkanContext(@ptrCast(@alignCast(h)), out);
    }
    return false;
}

pub export fn ZG_SwapBuffers(handle: ZawraGraphicsHandle) void {
    if (builtin.os.tag == .linux) vulkan.swapBuffers(@ptrCast(@alignCast(handle)));
    if (builtin.os.tag == .macos) macos_metal.swapBuffers(@ptrCast(@alignCast(handle)));
    if (builtin.os.tag == .windows) windows_d3d12.swapBuffers(@ptrCast(@alignCast(handle)));
}

pub export fn ZG_ExportSurfaceFD(handle: ?ZawraGraphicsHandle) i32 {
    if (handle == null) return -1;
    if (builtin.os.tag == .linux) return vulkan.exportSurfaceFD(@ptrCast(@alignCast(handle.?)));
    if (builtin.os.tag == .macos) return macos_metal.exportSurfaceFD(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle.?))));
    if (builtin.os.tag == .windows) return windows_d3d12.exportSurfaceFD(@ptrCast(@alignCast(handle.?)));
    return -1;
}

pub export fn ZawraGraphics_ExportSurfaceFD(handle: ?ZawraGraphicsHandle) i32 {
    return ZG_ExportSurfaceFD(handle);
}

pub export fn ZG_ExportSurfaceIOSurface(handle: ?ZawraGraphicsHandle) ?*anyopaque {
    if (handle == null) return null;
    if (builtin.os.tag == .macos) return macos_metal.exportSurfaceIOSurface(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle.?))));
    return null;
}

pub export fn ZG_ExportSurfaceSharedHandle(handle: ?ZawraGraphicsHandle) ?*anyopaque {
    if (handle == null) return null;
    if (builtin.os.tag == .windows) return windows_d3d12.exportSurfaceSharedHandle(@ptrCast(@alignCast(handle.?)));
    return null;
}

pub const ZawraGraphicsDMABufInfo = extern struct {
    fd: i32,
    width: u32,
    height: u32,
    stride: u32,
    offset: u32,
    drm_format: u32,
    drm_modifier: u64,
};

pub const DRM_FORMAT_NV12: u32 = 0x3231564E;
pub const DRM_FORMAT_P010: u32 = 0x30313050;

pub const DMABufPlane = extern struct {
    fd: i32,
    offset: u32,
    stride: u32,
    _pad: u32 = 0,
};

pub const ZawraGraphicsDMABufMultiPlaneInfo = extern struct {
    width: u32,
    height: u32,
    drm_format: u32,
    plane_count: u32,
    drm_modifier: u64,
    color_model: u32,
    color_range: u32,
    planes: [4]DMABufPlane,
};

comptime {
    if (@sizeOf(DMABufPlane) != 16) @compileError("DMABufPlane ABI size mismatch");
    if (@sizeOf(ZawraGraphicsDMABufMultiPlaneInfo) != 96) @compileError("ZawraGraphicsDMABufMultiPlaneInfo ABI size mismatch");
    if (@alignOf(ZawraGraphicsDMABufMultiPlaneInfo) != 8) @compileError("ZawraGraphicsDMABufMultiPlaneInfo ABI alignment mismatch");
}

/// Exports the surface's render target as a dma-buf.
///
/// On success `info.fd` is a new file descriptor owned by the caller, who must
/// close() it. The fd is *not* closed by z-graphics.
pub export fn ZG_ExportSurfaceDMABuf(surface: ?ZawraGraphicsHandle, info: *ZawraGraphicsDMABufInfo) bool {
    if (surface == null) return false;
    if (builtin.os.tag == .linux) return vulkan.exportSurfaceDMABuf(@ptrCast(@alignCast(surface.?)), info);
    return false;
}

pub export fn ZG_CreateBuffer(handle: ZawraGraphicsHandle, size: usize, buffer_type: BufferType) ?ZawraGraphicsBuffer {
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createBuffer(@ptrCast(@alignCast(handle)), size, @backingInt(buffer_type)));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createBuffer(@ptrCast(@alignCast(handle)), size, @backingInt(buffer_type)));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createBuffer(@ptrCast(@alignCast(handle)), size, @backingInt(buffer_type)));
    return null;
}

pub export fn ZG_DestroyBuffer(handle: ZawraGraphicsHandle, buffer: ZawraGraphicsBuffer) void {
    if (builtin.os.tag == .linux) vulkan.destroyBuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(buffer)));
    if (builtin.os.tag == .macos) macos_metal.destroyBuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(buffer)));
    if (builtin.os.tag == .windows) windows_d3d12.destroyBuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(buffer)));
}

pub export fn ZG_BeginCommandBuffer(handle: ZawraGraphicsHandle) ?ZawraGraphicsCommandBuffer {
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.beginCommandBuffer(@ptrCast(@alignCast(handle))));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.beginCommandBuffer(@ptrCast(@alignCast(handle))));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.beginCommandBuffer(@ptrCast(@alignCast(handle))));
    return null;
}

pub export fn ZG_CmdClearColor(cmd: ZawraGraphicsCommandBuffer, r: f32, g: f32, b: f32, a: f32) void {
    if (builtin.os.tag == .linux) vulkan.cmdClearColor(@ptrCast(@alignCast(cmd)), r, g, b, a);
    if (builtin.os.tag == .macos) macos_metal.cmdClearColor(@ptrCast(@alignCast(cmd)), r, g, b, a);
    if (builtin.os.tag == .windows) windows_d3d12.cmdClearColor(@ptrCast(@alignCast(cmd)), r, g, b, a);
}

pub export fn ZG_CmdClearAttachments(cmd: ZawraGraphicsCommandBuffer, color: bool, depth: bool, stencil: bool, r: f32, g: f32, b: f32, a: f32) void {
    if (builtin.os.tag == .linux) vulkan.cmdClearAttachments(@ptrCast(@alignCast(cmd)), color, depth, stencil, r, g, b, a);
    if (builtin.os.tag == .macos) macos_metal.cmdClearAttachments(@ptrCast(@alignCast(cmd)), color, depth, stencil, r, g, b, a);
    if (builtin.os.tag == .windows) windows_d3d12.cmdClearAttachments(@ptrCast(@alignCast(cmd)), color, depth, stencil, r, g, b, a);
}

pub export fn ZG_SubmitCommandBuffer(handle: ZawraGraphicsHandle, cmd: ZawraGraphicsCommandBuffer) void {
    if (builtin.os.tag == .linux) vulkan.submitCommandBuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(cmd)));
    if (builtin.os.tag == .macos) macos_metal.submitCommandBuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(cmd)));
    if (builtin.os.tag == .windows) windows_d3d12.submitCommandBuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(cmd)));
}

pub export fn ZG_CreatePipeline(handle: ZawraGraphicsHandle, desc: *const PipelineDesc) ?ZawraGraphicsPipeline {
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createPipeline(@ptrCast(@alignCast(handle)), desc));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createPipeline(@ptrCast(@alignCast(handle)), desc));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createPipeline(@ptrCast(@alignCast(handle)), desc));
    return null;
}

pub export fn ZG_DestroyPipeline(handle: ZawraGraphicsHandle, pipeline: ?ZawraGraphicsPipeline) void {
    if (pipeline == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyPipeline(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(pipeline.?)));
    if (builtin.os.tag == .macos) macos_metal.destroyPipeline(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(pipeline.?)));
    if (builtin.os.tag == .windows) windows_d3d12.destroyPipeline(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(pipeline.?)));
}

/// Binds a graphics pipeline for drawing.
///
/// Vulkan note: pipelines are compiled against one render-pass signature
/// (sample count + attachment formats). If that signature changed since the
/// pipeline was created — notably after `ZG_SetMSAA` swapped the surface
/// render pass, or when binding inside an offscreen framebuffer — the
/// pipeline is transparently rebuilt for the active render pass on first
/// bind (the first such bind may stall on a device idle). Pipelines whose
/// SPIR-V could not be retained cannot be rebuilt; binding one after a
/// signature change is skipped with an error log instead of being UB, so
/// recreate such pipelines after `ZG_SetMSAA` (none of the current Vulkan
/// constructors produce them). Metal/D3D12 pipelines are unaffected.
pub export fn ZG_CmdBindPipeline(cmd: ZawraGraphicsCommandBuffer, pipeline: ZawraGraphicsPipeline) void {
    if (builtin.os.tag == .linux) vulkan.cmdBindPipeline(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(pipeline)));
    if (builtin.os.tag == .macos) macos_metal.cmdBindPipeline(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(pipeline)));
    if (builtin.os.tag == .windows) windows_d3d12.cmdBindPipeline(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(pipeline)));
}

pub export fn ZG_CreateWindow(width: u32, height: u32) ?ZawraGraphicsHandle {
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createWindow(width, height));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createWindow(width, height));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createWindow(width, height));
    return null;
}

pub export fn ZG_DestroyWindow(window: ?ZawraGraphicsHandle) void {
    if (window == null) return;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        const linux_platform = @import("platform/linux.zig");
        linux_platform.destroyWindow(@ptrCast(@alignCast(window)));
    } else if (builtin.os.tag == .linux and builtin.abi.isAndroid()) {
        vulkan.androidDestroyWindow(window);
    }
    if (builtin.os.tag == .macos) macos_metal.destroyWindow(@ptrCast(window));
    if (builtin.os.tag == .windows) windows_d3d12.destroyWindow(@ptrCast(window));
}

pub export fn ZG_Flush(window: ?ZawraGraphicsHandle) void {
    if (builtin.os.tag == .linux) vulkan.flush(@ptrCast(@alignCast(window)));
    if (builtin.os.tag == .macos) macos_metal.flush(@ptrCast(window));
    if (builtin.os.tag == .windows) windows_d3d12.flush(@ptrCast(window));
}

pub export fn ZG_PollEvents(window: ?ZawraGraphicsHandle) void {
    if (builtin.os.tag == .linux) vulkan.pollEvents(@ptrCast(@alignCast(window)));
    if (builtin.os.tag == .macos) macos_metal.dispatchEvents(@ptrCast(window));
    if (builtin.os.tag == .windows) windows_d3d12.pollEvents(@ptrCast(window));
}

pub export fn ZG_CheckWindowResize(window: ?ZawraGraphicsHandle, out_w: *u32, out_h: *u32) bool {
    if (builtin.os.tag == .linux) {
        return vulkan.checkWindowResize(@ptrCast(@alignCast(window)), out_w, out_h);
    }
    if (builtin.os.tag == .macos) {
        return macos_metal.checkWindowResize(window, out_w, out_h);
    }
    if (builtin.os.tag == .windows) {
        return windows_d3d12.checkWindowResize(window, out_w, out_h);
    }
    return false;
}

pub export fn ZG_ShouldClose(window: ?ZawraGraphicsHandle) bool {
    if (builtin.os.tag == .linux) {
        return vulkan.shouldClose(@ptrCast(@alignCast(window)));
    }
    if (builtin.os.tag == .macos) {
        return macos_metal.shouldClose(window);
    }
    if (builtin.os.tag == .windows) {
        return windows_d3d12.shouldClose(window);
    }
    return false;
}

/// Returns the Wayland display file descriptor for polling on desktop Linux,
/// or -1 if `window` is null, headless, or on a non-Wayland backend.
pub export fn ZG_GetWindowPollFd(window: ?ZawraGraphicsHandle) callconv(.c) i32 {
    if (window == null) return -1;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return vulkan.getWindowPollFd(window);
    }
    return -1;
}

/// Returns milliseconds until the next software key repeat event,
/// or -1 if `window` is null, headless, non-Wayland, or no key repeat is active.
pub export fn ZG_GetNextRepeatTimeoutMs(window: ?ZawraGraphicsHandle) callconv(.c) i32 {
    if (window == null) return -1;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return vulkan.getNextRepeatTimeoutMs(window);
    }
    return -1;
}

/// Arms a Wayland `wl_surface.frame` (`wl_callback`) listener on `window`.
/// Does NOT call `wl_surface_commit`; Vulkan WSI commits on `vkQueuePresentKHR`.
/// Returns `false` on non-Wayland backends, null handles, or listener setup failure.
pub export fn ZG_RequestFrameCallback(win: ?*anyopaque) callconv(.c) bool {
    if (win == null) return false;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return vulkan.requestFrameCallback(win);
    }
    return false;
}

/// Returns `true` if a Wayland `wl_surface.frame` callback is currently armed on `window`.
pub export fn ZG_HasFrameCallbackPending(win: ?*anyopaque) callconv(.c) bool {
    if (win == null) return false;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return vulkan.hasFrameCallbackPending(win);
    }
    return false;
}

/// Consumes the frame-ready latch for `window`.
/// Returns `true` when no callback is pending and none is latched, or when the
/// last armed callback has fired. On non-Wayland backends always returns `true`.
pub export fn ZG_ConsumeFrameReady(win: ?*anyopaque) callconv(.c) bool {
    if (win == null) return true;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return vulkan.consumeFrameReady(win);
    }
    return true;
}

/// Returns `true` if the compositor has marked `window` as `XDG_TOPLEVEL_STATE_SUSPENDED`
/// (xdg-shell v6+). Always returns `false` on non-Wayland backends or older compositors.
pub export fn ZG_IsWindowSuspended(win: ?*anyopaque) callconv(.c) bool {
    if (win == null) return false;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return vulkan.isWindowSuspended(win);
    }
    return false;
}

/// Sets the native window title (Wayland `xdg_toplevel_set_title`).
/// No-op on null handles or backends without window title support.
pub export fn ZG_SetWindowTitle(window: ?ZawraGraphicsWindow, title: [*:0]const u8) callconv(.c) void {
    if (window == null) return;
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        vulkan.setWindowTitle(window, title);
    } else if (builtin.os.tag == .macos) {
        macos_metal.setWindowTitle(window, title);
    } else if (builtin.os.tag == .windows) {
        windows_d3d12.setWindowTitle(window, title);
    }
}

/// Returns the current per-window DPI scale factor (`>= 1.0` default `1.0`).
/// Updated from Wayland `wl_output.scale` / `wl_surface.enter` (and
/// `wl_surface.preferred_buffer_scale` when supported by headers).
pub export fn ZG_GetWindowScale(window: ?ZawraGraphicsWindow) callconv(.c) f32 {
    if (window == null) return 1.0;
    if (builtin.os.tag == .linux) return vulkan.getWindowScale(window);
    if (builtin.os.tag == .macos) return macos_metal.getWindowScale(window);
    if (builtin.os.tag == .windows) return windows_d3d12.getWindowScale(window);
    return 1.0;
}

/// Overrides the stored per-window DPI scale factor when `scale > 0.0`.
pub export fn ZG_SetWindowScale(window: ?ZawraGraphicsWindow, scale: f32) callconv(.c) void {
    if (window == null) return;
    if (builtin.os.tag == .linux) vulkan.setWindowScale(window, scale);
    if (builtin.os.tag == .macos) macos_metal.setWindowScale(window, scale);
    if (builtin.os.tag == .windows) windows_d3d12.setWindowScale(window, scale);
}

/// Associates an opaque caller-owned pointer with `window`.
pub export fn ZG_SetWindowUserData(window: ?ZawraGraphicsWindow, user_data: ?*anyopaque) callconv(.c) void {
    if (window == null) return;
    if (builtin.os.tag == .linux) vulkan.setWindowUserData(window, user_data);
    if (builtin.os.tag == .macos) macos_metal.setWindowUserData(window, user_data);
    if (builtin.os.tag == .windows) windows_d3d12.setWindowUserData(window, user_data);
}

/// Retrieves the opaque caller-owned pointer associated with `window`.
pub export fn ZG_GetWindowUserData(window: ?ZawraGraphicsWindow) callconv(.c) ?*anyopaque {
    if (window == null) return null;
    if (builtin.os.tag == .linux) return vulkan.getWindowUserData(window);
    if (builtin.os.tag == .macos) return macos_metal.getWindowUserData(window);
    if (builtin.os.tag == .windows) return windows_d3d12.getWindowUserData(window);
    return null;
}

/// Registers a per-window UTF-8 text input callback (invoked on key press/repeat
/// on Wayland when `libxkbcommon.so.0` is available, or via `ZG_AndroidDispatchText` on Android).
pub export fn ZG_SetTextInputCallback(
    window: ?ZawraGraphicsWindow,
    cb: ?*const fn (text: [*]const u8, len: u32, user_data: ?*anyopaque) callconv(.c) void,
) callconv(.c) void {
    if (window == null) return;
    if (builtin.os.tag == .linux) vulkan.setTextInputCallback(window, cb);
    if (builtin.os.tag == .macos) macos_metal.setTextInputCallback(window, cb);
    if (builtin.os.tag == .windows) windows_d3d12.setTextInputCallback(window, cb);
}

/// Registers a per-window extended key callback receiving scancode, XKB keysym
/// (falls back to raw scancode when `libxkbcommon.so.0` is unavailable), state,
/// modifiers, and the window's `user_data`.
pub export fn ZG_SetKeyExCallback(
    window: ?ZawraGraphicsWindow,
    cb: ?*const fn (scancode: u32, keysym: u32, state: u32, modifiers: u32, user_data: ?*anyopaque) callconv(.c) void,
) callconv(.c) void {
    if (window == null) return;
    if (builtin.os.tag == .linux) vulkan.setKeyExCallback(window, cb);
    if (builtin.os.tag == .macos) macos_metal.setKeyExCallback(window, cb);
    if (builtin.os.tag == .windows) windows_d3d12.setKeyExCallback(window, cb);
}

/// Registers a per-window IME visibility callback (invoked when the UI requests
/// showing or hiding the on-screen soft keyboard on Android).
pub export fn ZG_SetImeVisibilityCallback(
    window: ?ZawraGraphicsWindow,
    cb: ?*const fn (visible: bool, user_data: ?*anyopaque) callconv(.c) void,
) callconv(.c) void {
    if (window == null) return;
    if (builtin.os.tag == .linux) {
        vulkan.setImeVisibilityCallback(window, cb);
    }
}

/// Requests showing (`visible == true`) or hiding (`visible == false`) the platform
/// soft keyboard / IME for `window`.
pub export fn ZG_RequestImeVisibility(window: ?ZawraGraphicsWindow, visible: bool) callconv(.c) void {
    if (window == null) return;
    if (builtin.os.tag == .linux) {
        vulkan.requestImeVisibility(window, visible);
    }
}

/// Wraps an Android `ANativeWindow*` in a heap-allocated `AndroidWindowState`
/// so `ZG_GetWindowScale`, `ZG_SetWindowUserData`, text/key/IME callbacks, and
/// touch dispatch work identically to desktop windows. Free via `ZG_DestroyWindow`.
pub export fn ZG_AndroidWrapNativeWindow(native_window: ?*anyopaque) callconv(.c) ?ZawraGraphicsWindow {
    if (builtin.os.tag == .linux and builtin.abi.isAndroid()) {
        return vulkan.androidWrapNativeWindow(native_window);
    }
    return null;
}

/// Dispatches an Android touch event (`action`: 0=DOWN, 1=UP, 2=MOVE, 3=CANCEL)
/// into the registered pointer and scroll callbacks (converting vertical drag into
/// scroll deltas).
pub export fn ZG_AndroidDispatchTouch(
    window: ?ZawraGraphicsWindow,
    action: u32,
    x: f32,
    y: f32,
    pointer_cb: ?*const fn (u32, f32, f32, u32, u32) callconv(.c) void,
    scroll_cb: ?*const fn (f32, f32, f64, f64, u32, u32, u32) callconv(.c) void,
) callconv(.c) void {
    if (builtin.os.tag == .linux and builtin.abi.isAndroid()) {
        vulkan.androidDispatchTouch(window, action, x, y, pointer_cb, scroll_cb);
    }
}

/// Dispatches committed UTF-8 text from Android IME / soft keyboard into the
/// window's registered `ZG_SetTextInputCallback`.
pub export fn ZG_AndroidDispatchText(
    window: ?ZawraGraphicsWindow,
    text: [*]const u8,
    len: u32,
) callconv(.c) void {
    if (builtin.os.tag == .linux and builtin.abi.isAndroid()) {
        vulkan.androidDispatchText(window, text, len);
    }
}

/// Dispatches a hardware/soft key event from Android into the window's registered
/// `ZG_SetKeyExCallback`.
pub export fn ZG_AndroidDispatchKey(
    window: ?ZawraGraphicsWindow,
    scancode: u32,
    keysym: u32,
    state: u32,
    modifiers: u32,
) callconv(.c) void {
    if (builtin.os.tag == .linux and builtin.abi.isAndroid()) {
        vulkan.androidDispatchKey(window, scancode, keysym, state, modifiers);
    }
}

pub export fn ZG_GetWaylandDisplay(window: ?ZawraGraphicsHandle) ?*anyopaque {
    if (builtin.os.tag == .linux) return vulkan.getWaylandDisplay(window);
    return null;
}

pub export fn ZG_GetWaylandSurface(window: ?ZawraGraphicsHandle) ?*anyopaque {
    if (builtin.os.tag == .linux) return vulkan.getWaylandSurface(window);
    return null;
}

pub export fn ZG_GetWaylandSubcompositor(window: ?ZawraGraphicsHandle) ?*anyopaque {
    if (builtin.os.tag == .linux) return vulkan.getWaylandSubcompositor(window);
    return null;
}

pub export fn ZG_GetWaylandCompositor(window: ?ZawraGraphicsHandle) ?*anyopaque {
    if (builtin.os.tag == .linux) return vulkan.getWaylandCompositor(window);
    return null;
}

pub const WindowBackendKind = c_abi.WindowBackendKind;

/// Returns the platform-native WindowBackendKind discriminant for this build target.
pub export fn ZG_GetWindowBackendKind() callconv(.c) u32 {
    return switch (builtin.os.tag) {
        .linux => if (builtin.abi.isAndroid())
            @backingInt(WindowBackendKind.android)
        else
            @backingInt(WindowBackendKind.wayland),
        .macos => @backingInt(WindowBackendKind.cocoa),
        .windows => @backingInt(WindowBackendKind.win32),
        else => @backingInt(WindowBackendKind.none),
    };
}

/// Returns the native display handle for `window`.
///
/// On Linux (non-Android), dispatches to `ZG_GetWaylandDisplay`.
/// On Android, macOS, Windows, and other OS targets, logs an explicit
/// unsupported-backend error and returns null until native windowing is wired.
pub export fn ZG_GetNativeDisplayHandle(window: ?ZawraGraphicsHandle) callconv(.c) ?*anyopaque {
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return ZG_GetWaylandDisplay(window);
    }
    if (builtin.os.tag == .linux and builtin.abi.isAndroid()) {
        std.log.err("[Z-GRAPHICS] ZG_GetNativeDisplayHandle: unsupported backend on Android (ANativeWindow display query not yet implemented)", .{});
        return null;
    }
    if (builtin.os.tag == .macos) {
        return macos_metal.getNativeDisplayHandle(window);
    }
    if (builtin.os.tag == .windows) {
        return windows_d3d12.getNativeDisplayHandle(window);
    }
    std.log.err("[Z-GRAPHICS] ZG_GetNativeDisplayHandle: unsupported OS target", .{});
    return null;
}

/// Returns the native surface handle for `window`.
///
/// On Linux (non-Android), dispatches to `ZG_GetWaylandSurface`.
/// On Android, macOS, Windows, and other OS targets, logs an explicit
/// unsupported-backend error and returns null until native windowing is wired.
pub export fn ZG_GetNativeSurfaceHandle(window: ?ZawraGraphicsHandle) callconv(.c) ?*anyopaque {
    if (builtin.os.tag == .linux and !builtin.abi.isAndroid()) {
        return ZG_GetWaylandSurface(window);
    }
    if (builtin.os.tag == .linux and builtin.abi.isAndroid()) {
        return vulkan.androidGetNativeWindow(window);
    }
    if (builtin.os.tag == .macos) {
        return macos_metal.getNativeSurfaceHandle(window);
    }
    if (builtin.os.tag == .windows) {
        return windows_d3d12.getNativeSurfaceHandle(window);
    }
    std.log.err("[Z-GRAPHICS] ZG_GetNativeSurfaceHandle: unsupported OS target", .{});
    return null;
}

pub export fn ZG_SetChildSurfaceDesync(subsurface: ?*anyopaque) void {
    platform.setChildSurfaceDesync(subsurface);
}

pub export fn ZG_SetChildSurfacePassthroughInput(wl_compositor: ?*anyopaque, child_surface: ?*anyopaque) void {
    platform.setChildSurfacePassthroughInput(wl_compositor, child_surface);
}

pub export fn ZG_ShowChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque, x: i32, y: i32) void {
    platform.showChildSurface(subsurface, parent_surface, x, y);
}

pub export fn ZG_HideChildSurface(subsurface: ?*anyopaque, parent_surface: ?*anyopaque) void {
    platform.hideChildSurface(subsurface, parent_surface);
}

pub export fn ZG_DetachChildSurface(child_surface: ?*anyopaque) void {
    platform.detachChildSurface(child_surface);
}

pub const ZawraGraphicsTextureFormat = enum(u32) {
    R8G8B8A8_Unorm = 0,
    YUV420_3Plane = 1,
    NV12_2Plane = 2,
    P010_10bit = 3,
    R8_Unorm = 4,
    B8G8R8A8_Unorm = 5,
};

pub const ZawraGraphicsTextureDesc = extern struct {
    format: ZawraGraphicsTextureFormat,
    width: u32,
    height: u32,
    external_handle: ?*anyopaque,
};

pub const ZawraGraphicsTexture = *anyopaque;

pub export fn ZG_CreateTexture(handle: ZawraGraphicsHandle, desc: *const ZawraGraphicsTextureDesc) ?ZawraGraphicsTexture {
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createTexture(@ptrCast(@alignCast(handle)), desc));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createTexture(@ptrCast(@alignCast(handle)), desc));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createTexture(@ptrCast(@alignCast(handle)), desc));
    return null;
}

pub export fn ZG_DestroyTexture(handle: ZawraGraphicsHandle, texture: ?ZawraGraphicsTexture) void {
    if (texture == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyTexture(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(texture.?)));
    if (builtin.os.tag == .macos) macos_metal.destroyTexture(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(texture.?)));
    if (builtin.os.tag == .windows) windows_d3d12.destroyTexture(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(texture.?)));
}

pub export fn ZG_SetTextureParams(
    handle: ZawraGraphicsHandle,
    texture: ZawraGraphicsTexture,
    minFilter: u32,
    magFilter: u32,
    wrapS: u32,
    wrapT: u32,
) bool {
    if (builtin.os.tag == .linux) return vulkan.setTextureParams(
        @ptrCast(@alignCast(handle)),
        @ptrCast(@alignCast(texture)),
        minFilter,
        magFilter,
        wrapS,
        wrapT,
    );
    if (builtin.os.tag == .macos) return macos_metal.setTextureParams(
        @ptrCast(@alignCast(handle)),
        @ptrCast(@alignCast(texture)),
        minFilter,
        magFilter,
        wrapS,
        wrapT,
    );
    if (builtin.os.tag == .windows) return windows_d3d12.setTextureParams(
        @ptrCast(@alignCast(handle)),
        @ptrCast(@alignCast(texture)),
        minFilter,
        magFilter,
        wrapS,
        wrapT,
    );
    return false;
}

pub export fn ZG_UploadTexture(handle: ZawraGraphicsHandle, texture: ZawraGraphicsTexture, data: ?*const anyopaque, dataLen: usize) bool {
    if (builtin.os.tag == .linux) return vulkan.uploadTexture(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(texture)), data, dataLen);
    if (builtin.os.tag == .macos) return macos_metal.uploadTexture(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle))), @as(*macos_metal.MetalTexture, @ptrCast(@alignCast(texture))), data, dataLen);
    if (builtin.os.tag == .windows) return windows_d3d12.uploadTexture(@as(*windows_d3d12.D3D12Surface, @ptrCast(@alignCast(handle))), texture, data, dataLen);
    return false;
}

pub export fn ZG_UploadTextureRegion(
    surface_ptr: ?*anyopaque,
    texture_ptr: ?*anyopaque,
    x: i32,
    y: u32,
    width: u32,
    height: u32,
    data: ?[*]const u8,
    data_len: u64,
    row_stride: u32,
    src_offset_x: u32,
    src_offset_y: u32,
) bool {
    if (surface_ptr == null or texture_ptr == null or data == null or data_len == 0) return false;
    if (builtin.os.tag == .linux) {
        const surface: *vulkan.VulkanSurface = @ptrCast(@alignCast(surface_ptr.?));
        const tex: *vulkan.VulkanTexture = @ptrCast(@alignCast(texture_ptr.?));
        const data_slice: []const u8 = data.?[0..@intCast(data_len)];
        return vulkan.uploadTextureRegion(surface, tex, x, y, width, height, data_slice, row_stride, src_offset_x, src_offset_y);
    }
    if (builtin.os.tag == .macos) {
        const surface: *macos_metal.MetalSurface = @ptrCast(@alignCast(surface_ptr.?));
        const tex: *macos_metal.MetalTexture = @ptrCast(@alignCast(texture_ptr.?));
        const data_slice: []const u8 = data.?[0..@intCast(data_len)];
        return macos_metal.uploadTextureRegion(surface, tex, x, y, width, height, data_slice, row_stride, src_offset_x, src_offset_y);
    }
    if (builtin.os.tag == .windows) {
        const surface: *windows_d3d12.D3D12Surface = @ptrCast(@alignCast(surface_ptr.?));
        const data_slice: []const u8 = data.?[0..@intCast(data_len)];
        return windows_d3d12.uploadTextureRegion(surface, texture_ptr, x, y, width, height, data_slice, row_stride, src_offset_x, src_offset_y);
    }
    return false;
}

pub export fn ZG_ReadbackTexture(handle: ?ZawraGraphicsHandle, texture: ZawraGraphicsTexture, out_buf: ?[*]u8, len: usize) bool {
    if (handle == null) return false;
    if (builtin.os.tag == .linux) return vulkan.readbackTexture(@ptrCast(@alignCast(handle.?)), @ptrCast(@alignCast(texture)), out_buf, len);
    if (builtin.os.tag == .macos) return macos_metal.readbackTexture(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle.?))), @as(*macos_metal.MetalTexture, @ptrCast(@alignCast(texture))), out_buf, len);
    if (builtin.os.tag == .windows) return windows_d3d12.readbackTexture(@as(*windows_d3d12.D3D12Surface, @ptrCast(@alignCast(handle.?))), texture, out_buf, len);
    return false;
}

/// Imports an fd that is already usable by this device (opaque fd, or a
/// linear dma-buf). Prefer ZG_ImportTextureDMABuf when stride/offset/modifier
/// metadata is available.
///
/// Ownership: `fd` stays owned by the caller on both success and failure
/// (on Linux/Vulkan the fd is duplicated internally before importing).
pub export fn ZG_ImportTextureFD(handle: ?ZawraGraphicsHandle, fd: i32, desc: *const ZawraGraphicsTextureDesc) ?ZawraGraphicsTexture {
    if (handle == null) return null;
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.importTextureFD(@ptrCast(@alignCast(handle.?)), fd, desc));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.importTextureFD(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle.?))), fd, desc));
    return null;
}

/// Imports a dma-buf using explicit format-modifier, stride and offset
/// metadata in ZawraGraphicsDMABufInfo.
///
/// Ownership: unconditionally takes ownership of `info.fd` on Linux —
/// ownership is transferred to Vulkan on success, and `info.fd` is closed
/// on failure.
pub export fn ZG_ImportTextureDMABuf(
    handle: ?ZawraGraphicsHandle,
    info: *const ZawraGraphicsDMABufInfo,
) ?ZawraGraphicsTexture {
    if (handle == null) {
        if (builtin.os.tag == .linux and info.fd >= 0) _ = std.c.close(info.fd);
        return null;
    }
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.importTextureDMABuf(@ptrCast(@alignCast(handle.?)), info));
    return null;
}

/// Imports a single- or multi-plane Linux DMA-BUF (RGBA/BGRA, NV12, or P010)
/// using explicit per-plane FD/offset/stride metadata and YCbCr color space.
///
/// Ownership: unconditionally takes ownership of all unique valid plane FDs on
/// Linux — transferred to Vulkan on success, closed on failure.
pub export fn ZG_ImportTextureDMABufMultiPlane(
    handle: ?ZawraGraphicsHandle,
    info: *const ZawraGraphicsDMABufMultiPlaneInfo,
) ?ZawraGraphicsTexture {
    if (handle == null) {
        if (builtin.os.tag == .linux) {
            const count: usize = @min(@as(usize, info.plane_count), 4);
            vulkan.closeUniquePlaneFds(info.planes[0..count]);
        }
        return null;
    }
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.importTextureDMABufMultiPlane(@ptrCast(@alignCast(handle.?)), info));
    return null;
}

/// Queries Vulkan-supported DRM format/modifier pairs for zero-copy DMA-BUF
/// video import on Linux and writes a NUL-terminated comma-separated list into
/// `out_buf[0..buf_cap]`. Returns bytes written excluding NUL, or 0 if unsupported.
pub export fn ZG_QuerySupportedDMABufFormats(
    handle: ?ZawraGraphicsHandle,
    out_buf: ?[*]u8,
    buf_cap: usize,
) callconv(.c) usize {
    if (out_buf != null and buf_cap > 0) {
        out_buf.?[0] = 0;
    }
    if (handle == null or out_buf == null or buf_cap == 0) return 0;
    if (builtin.os.tag == .linux) {
        return vulkan.querySupportedDMABufFormats(
            @ptrCast(@alignCast(handle.?)),
            out_buf.?[0..buf_cap],
        );
    }
    return 0;
}

pub const ExternalSurfaceKind = c_abi.ExternalSurfaceKind;
pub const ExternalSurfaceHandle = c_abi.ExternalSurfaceHandle;
pub const ExternalSurfaceInfo = c_abi.ExternalSurfaceInfo;

/// Returns the platform-native ExternalSurfaceKind discriminant for this build target.
pub export fn ZG_GetExternalSurfaceKind() callconv(.c) u32 {
    return switch (builtin.os.tag) {
        .linux => @backingInt(ExternalSurfaceKind.linux_dmabuf),
        .macos => @backingInt(ExternalSurfaceKind.macos_iosurface),
        .windows => @backingInt(ExternalSurfaceKind.windows_handle),
        else => @backingInt(ExternalSurfaceKind.none),
    };
}

/// Imports a platform-neutral external surface descriptor as a texture.
///
/// On Linux, dispatches `linux_dmabuf` surfaces to `ZG_ImportTextureDMABuf`
/// (taking ownership of `info.handle.fd`: transferred on success, closed on failure).
/// On macOS/Windows (and mismatched surface kinds), logs an explicit unsupported-backend
/// error and returns null.
pub export fn ZG_ImportTextureSurface(
    handle: ?ZawraGraphicsHandle,
    info: ?*const ExternalSurfaceInfo,
) callconv(.c) ?ZawraGraphicsTexture {
    if (info == null) {
        std.log.err("[Z-GRAPHICS] ZG_ImportTextureSurface: info is null", .{});
        return null;
    }
    const surface_info = info.?;
    if (builtin.os.tag == .linux) {
        if (surface_info.kind != .linux_dmabuf) {
            std.log.err("[Z-GRAPHICS] ZG_ImportTextureSurface: unsupported surface kind {d} on Linux (expected linux_dmabuf=1)", .{@backingInt(surface_info.kind)});
            return null;
        }
        const dmabuf_info = ZawraGraphicsDMABufInfo{
            .fd = surface_info.handle.fd,
            .width = surface_info.width,
            .height = surface_info.height,
            .stride = surface_info.stride,
            .offset = surface_info.offset,
            .drm_format = surface_info.format,
            .drm_modifier = surface_info.modifier,
        };
        return ZG_ImportTextureDMABuf(handle, &dmabuf_info);
    }
    if (builtin.os.tag == .macos) {
        std.log.err("[Z-GRAPHICS] ZG_ImportTextureSurface: unsupported backend on macOS (Metal IOSurface import not yet implemented, kind={d})", .{@backingInt(surface_info.kind)});
        return null;
    }
    if (builtin.os.tag == .windows) {
        std.log.err("[Z-GRAPHICS] ZG_ImportTextureSurface: unsupported backend on Windows (D3D12 NT HANDLE import not yet implemented, kind={d})", .{@backingInt(surface_info.kind)});
        return null;
    }
    std.log.err("[Z-GRAPHICS] ZG_ImportTextureSurface: unsupported OS target (kind={d})", .{@backingInt(surface_info.kind)});
    return null;
}

// Single-instance global WPE texture state (one active browser view).
pub var global_wpe_texture: ?ZawraGraphicsTexture = null;
pub var global_wpe_texture_setter: ?*const fn (?ZawraGraphicsTexture) callconv(.c) void = null;

pub export fn ZG_RegisterWpeTextureSetter(cb: ?*const fn (?ZawraGraphicsTexture) callconv(.c) void) void {
    global_wpe_texture_setter = cb;
}

pub export fn ZG_GetWpeTexture() ?ZawraGraphicsTexture {
    return global_wpe_texture;
}

pub export fn ZG_SetWpeTexture(texture: ?ZawraGraphicsTexture) void {
    global_wpe_texture = texture;
    if (global_wpe_texture_setter) |setter| {
        setter(texture);
    }
}

pub export fn ZG_BindWpeDMABuf(surface: ?ZawraGraphicsHandle, fd: i32, width: u32, height: u32) bool {
    if (surface == null or fd < 0 or width == 0 or height == 0) return false;

    const info = ZawraGraphicsDMABufInfo{
        .fd = fd,
        .width = width,
        .height = height,
        .stride = width * 4,
        .offset = 0,
        .drm_format = 0,
        .drm_modifier = 0,
    };

    const texture = ZG_ImportTextureDMABuf(surface, &info);
    if (texture == null) {
        return false;
    }

    ZG_SetWpeTexture(texture);
    return true;
}

pub export fn ZawraGraphics_BindWpeDMABuf(surface: ?ZawraGraphicsHandle, fd: i32, width: u32, height: u32) bool {
    return ZG_BindWpeDMABuf(surface, fd, width, height);
}

// ── WebKit Navigation & Input FFI Hooks (Single-Instance Contract) ───────────────
// These globals assume a single active browser/shell instance per process.

pub var global_load_url_handler: ?*const fn (url_ptr: [*]const u8, url_len: usize) callconv(.c) void = null;

pub export fn Zawra_SetLoadURLCallback(cb: ?*const fn (url_ptr: [*]const u8, url_len: usize) callconv(.c) void) void {
    global_load_url_handler = cb;
}

pub fn Zawra_LoadURL(url_ptr: [*]const u8, url_len: usize) void {
    if (global_load_url_handler) |cb| {
        cb(url_ptr, url_len);
    } else {
        std.debug.print("[Z-GRAPHICS] Zawra_LoadURL: {s}\n", .{url_ptr[0..@min(url_len, 8192)]});
    }
}

pub var global_wpe_pointer_handler: ?*const fn (u32, f64, f64, u32, u32) callconv(.c) void = null;
pub var global_wpe_keyboard_handler: ?*const fn (u32, u32, u32) callconv(.c) void = null;

pub export fn Zawra_SetPointerEventHandler(cb: ?*const fn (u32, f64, f64, u32, u32) callconv(.c) void) void {
    global_wpe_pointer_handler = cb;
}

pub export fn Zawra_SetKeyboardEventHandler(cb: ?*const fn (u32, u32, u32) callconv(.c) void) void {
    global_wpe_keyboard_handler = cb;
}

pub fn wpe_view_event_pointer(event_type: u32, local_x: f64, local_y: f64, button: u32, state: u32) void {
    if (global_wpe_pointer_handler) |cb| {
        cb(event_type, local_x, local_y, button, state);
    }
}

pub fn wpe_view_event_keyboard(key: u32, state: u32, modifiers: u32) void {
    if (global_wpe_keyboard_handler) |cb| {
        cb(key, state, modifiers);
    }
}

// ── BrowserDB History Integration Hooks ──────────────────────────────────────────

pub var global_get_recent_history_fn: ?*const fn (limit: u32, out_json_buf: [*]u8, out_max_len: usize) callconv(.c) usize = null;

pub export fn Zawra_SetGetRecentHistoryFn(cb: ?*const fn (limit: u32, out_json_buf: [*]u8, out_max_len: usize) callconv(.c) usize) void {
    global_get_recent_history_fn = cb;
}

pub fn Zawra_GetRecentHistory(limit: u32, out_json_buf: [*]u8, out_max_len: usize) usize {
    if (global_get_recent_history_fn) |cb| {
        return cb(limit, out_json_buf, out_max_len);
    }
    return 0;
}

// ── Platform Event Routing (Single-Window Contract) ──────────────────────────────
// Callbacks registered here are process-global and assume a single active window.
// `ZG_DestroyWindow` clears both callbacks to prevent stale invocations after
// window teardown; callers may also pass `null` explicitly.

/// Registers the process-global pointer event callback (single-window contract).
pub export fn ZG_SetPointerCallback(cb: ?*const fn (u32, f32, f32, u32, u32) callconv(.c) void) void {
    if (builtin.os.tag == .linux) {
        vulkan.setPointerCallback(cb);
    } else if (builtin.os.tag == .macos) {
        macos_metal.setPointerCallback(cb);
    } else if (builtin.os.tag == .windows) {
        windows_d3d12.setPointerCallback(cb);
    }
}

/// Registers the process-global scroll event callback (single-window contract).
pub export fn ZG_SetScrollCallback(cb: ?*const fn (f32, f32, f64, f64, u32, u32, u32) callconv(.c) void) void {
    if (builtin.os.tag == .linux) {
        vulkan.setScrollCallback(cb);
    } else if (builtin.os.tag == .macos) {
        macos_metal.setScrollCallback(cb);
    } else if (builtin.os.tag == .windows) {
        windows_d3d12.setScrollCallback(cb);
    }
}

/// Registers the process-global keyboard event callback (single-window contract).
pub export fn ZG_SetKeyboardCallback(cb: ?*const fn (u32, u32, u32) callconv(.c) void) void {
    if (builtin.os.tag == .linux) {
        vulkan.setKeyboardCallback(cb);
    } else if (builtin.os.tag == .macos) {
        macos_metal.setKeyboardCallback(cb);
    } else if (builtin.os.tag == .windows) {
        windows_d3d12.setKeyboardCallback(cb);
    }
}

pub export fn ZG_CreateSwapchain(handle: ZawraGraphicsHandle) bool {
    if (builtin.os.tag == .linux) return true;
    if (builtin.os.tag == .macos) return macos_metal.createSwapchain(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle))));
    if (builtin.os.tag == .windows) return windows_d3d12.createSwapchain(@as(*windows_d3d12.D3D12Surface, @ptrCast(@alignCast(handle))));
    return false;
}

pub export fn ZG_Present(handle: ZawraGraphicsHandle) void {
    if (builtin.os.tag == .linux) vulkan.present(@ptrCast(@alignCast(handle)));
    if (builtin.os.tag == .macos) macos_metal.present(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle))));
    if (builtin.os.tag == .windows) windows_d3d12.present(@as(*windows_d3d12.D3D12Surface, @ptrCast(@alignCast(handle))));
}

pub export fn ZG_UploadBuffer(handle: ZawraGraphicsHandle, buffer: ZawraGraphicsBuffer, data: ?*const anyopaque, dataLen: usize) bool {
    if (builtin.os.tag == .linux) return vulkan.uploadBuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(buffer)), data, dataLen);
    if (builtin.os.tag == .macos) return macos_metal.uploadBuffer(@ptrCast(@alignCast(buffer)), data, dataLen);
    if (builtin.os.tag == .windows) return windows_d3d12.uploadBuffer(@ptrCast(@alignCast(buffer)), data, dataLen);
    return false;
}

pub export fn ZG_GetBufferSize(buffer: ZawraGraphicsBuffer) usize {
    if (builtin.os.tag == .linux) return vulkan.getBufferSize(@ptrCast(@alignCast(buffer)));
    if (builtin.os.tag == .macos) return macos_metal.getBufferSize(@ptrCast(@alignCast(buffer)));
    if (builtin.os.tag == .windows) return windows_d3d12.getBufferSize(@ptrCast(@alignCast(buffer)));
    return 0;
}

pub export fn ZG_CmdBindVertexBuffer(cmd: ZawraGraphicsCommandBuffer, buffer: ZawraGraphicsBuffer, offset: usize) void {
    if (builtin.os.tag == .linux) vulkan.cmdBindVertexBuffer(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(buffer)), offset);
    if (builtin.os.tag == .macos) macos_metal.cmdBindVertexBuffer(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(buffer)), offset);
    if (builtin.os.tag == .windows) windows_d3d12.cmdBindVertexBuffer(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(buffer)), offset);
}

pub export fn ZG_BindTexture(cmd: ZawraGraphicsCommandBuffer, texture: ZawraGraphicsTexture, binding: u32) void {
    if (builtin.os.tag == .linux) vulkan.cmdBindTexture(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(texture)), binding);
    if (builtin.os.tag == .macos) macos_metal.cmdBindTexture(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(texture)), binding);
    if (builtin.os.tag == .windows) windows_d3d12.cmdBindTexture(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(texture)), binding);
}

pub export fn ZG_CmdDraw(cmd: ZawraGraphicsCommandBuffer, vertex_count: u32, instance_count: u32, first_vertex: u32, first_instance: u32) void {
    if (builtin.os.tag == .linux) vulkan.cmdDraw(@ptrCast(@alignCast(cmd)), vertex_count, instance_count, first_vertex, first_instance);
    if (builtin.os.tag == .macos) macos_metal.cmdDraw(@ptrCast(@alignCast(cmd)), vertex_count, instance_count, first_vertex, first_instance);
    if (builtin.os.tag == .windows) windows_d3d12.cmdDraw(@ptrCast(@alignCast(cmd)), vertex_count, instance_count, first_vertex, first_instance);
}

pub export fn ZG_CmdCopyTexture(cmd: ZawraGraphicsCommandBuffer, src: ZawraGraphicsTexture, dst: ZawraGraphicsTexture) void {
    if (builtin.os.tag == .linux) vulkan.cmdCopyTexture(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(src)), @ptrCast(@alignCast(dst)));
    if (builtin.os.tag == .macos) macos_metal.cmdCopyTexture(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(src)), @ptrCast(@alignCast(dst)));
    if (builtin.os.tag == .windows) windows_d3d12.cmdCopyTexture(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(src)), @ptrCast(@alignCast(dst)));
}

pub export fn ZG_CmdSetViewport(cmd: ZawraGraphicsCommandBuffer, x: f32, y: f32, width: f32, height: f32, min_depth: f32, max_depth: f32) void {
    if (builtin.os.tag == .linux) vulkan.cmdSetViewport(@ptrCast(@alignCast(cmd)), x, y, width, height, min_depth, max_depth);
    if (builtin.os.tag == .macos) macos_metal.cmdSetViewport(@ptrCast(@alignCast(cmd)), x, y, width, height, min_depth, max_depth);
    if (builtin.os.tag == .windows) windows_d3d12.cmdSetViewport(@ptrCast(@alignCast(cmd)), x, y, width, height, min_depth, max_depth);
}

pub export fn ZG_CmdSetScissor(cmd: ZawraGraphicsCommandBuffer, x: i32, y: i32, width: u32, height: u32) void {
    if (builtin.os.tag == .linux) vulkan.cmdSetScissor(@ptrCast(@alignCast(cmd)), x, y, width, height);
    if (builtin.os.tag == .macos) macos_metal.cmdSetScissor(@ptrCast(@alignCast(cmd)), x, y, width, height);
    if (builtin.os.tag == .windows) windows_d3d12.cmdSetScissor(@ptrCast(@alignCast(cmd)), x, y, width, height);
}

pub export fn ZG_BeginLayer(cmd: ZawraGraphicsCommandBuffer, layer_id: u32, x: f32, y: f32, width: f32, height: f32, opacity: f32) void {
    if (builtin.os.tag == .linux) vulkan.beginLayer(@ptrCast(@alignCast(cmd)), layer_id, x, y, width, height, opacity);
    if (builtin.os.tag == .macos) macos_metal.beginLayer(@ptrCast(@alignCast(cmd)), layer_id, x, y, width, height, opacity);
    if (builtin.os.tag == .windows) windows_d3d12.beginLayer(@ptrCast(@alignCast(cmd)), layer_id, x, y, width, height, opacity);
}

pub export fn ZG_EndLayer(cmd: ZawraGraphicsCommandBuffer) void {
    if (builtin.os.tag == .linux) vulkan.endLayer(@ptrCast(@alignCast(cmd)));
    if (builtin.os.tag == .macos) macos_metal.endLayer(@ptrCast(@alignCast(cmd)));
    if (builtin.os.tag == .windows) windows_d3d12.endLayer(@ptrCast(@alignCast(cmd)));
}

pub export fn ZG_SetLayerOrder(order: [*]const u32, count: u32) void {
    if (builtin.os.tag == .linux) vulkan.setLayerOrder(order, count);
    if (builtin.os.tag == .macos) macos_metal.setLayerOrder(order, count);
    if (builtin.os.tag == .windows) windows_d3d12.setLayerOrder(order, count);
}

pub export fn ZG_CreateShaderModule(handle: ?ZawraGraphicsHandle, spirv: ?[*]const u8, spirv_len: usize) ?ZawraGraphicsShaderModule {
    if (handle == null or spirv == null) return null;
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createShaderModulePublic(@ptrCast(@alignCast(handle.?)), spirv.?, spirv_len));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createShaderModulePublic(@ptrCast(@alignCast(handle.?)), spirv.?, spirv_len));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createShaderModulePublic(@ptrCast(@alignCast(handle.?)), spirv.?, spirv_len));
    return null;
}

pub export fn ZG_DestroyShaderModule(handle: ?ZawraGraphicsHandle, module: ?ZawraGraphicsShaderModule) void {
    if (handle == null or module == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyShaderModulePublic(@ptrCast(@alignCast(handle.?)), @ptrCast(@alignCast(module.?)));
    if (builtin.os.tag == .macos) macos_metal.destroyShaderModulePublic(@ptrCast(@alignCast(handle.?)), @ptrCast(@alignCast(module.?)));
    if (builtin.os.tag == .windows) windows_d3d12.destroyShaderModulePublic(@ptrCast(@alignCast(handle.?)), @ptrCast(@alignCast(module.?)));
}

pub export fn ZG_CreatePipelineFromShaders(handle: ?ZawraGraphicsHandle, vert: ?ZawraGraphicsShaderModule, frag: ?ZawraGraphicsShaderModule) ?ZawraGraphicsPipeline {
    if (handle == null or vert == null or frag == null) return null;

    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createPipelineFromShadersPublic(@ptrCast(@alignCast(handle.?)), @ptrCast(@alignCast(vert.?)), @ptrCast(@alignCast(frag.?)), null));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createPipelineFromShadersPublic(@ptrCast(@alignCast(handle.?)), @ptrCast(@alignCast(vert.?)), @ptrCast(@alignCast(frag.?))));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createPipelineFromShadersPublic(@ptrCast(@alignCast(handle.?)), @ptrCast(@alignCast(vert.?)), @ptrCast(@alignCast(frag.?))));
    return null;
}

pub export fn ZG_CreateUniformBuffer(surface: ?ZawraGraphicsHandle, size: usize) ?ZawraGraphicsBuffer {
    if (surface == null) return null;
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createUniformBuffer(@ptrCast(@alignCast(surface.?)), size));
    if (builtin.os.tag == .macos) return @ptrCast(macos_metal.createUniformBuffer(@ptrCast(@alignCast(surface.?)), size));
    if (builtin.os.tag == .windows) return @ptrCast(windows_d3d12.createUniformBuffer(@ptrCast(@alignCast(surface.?)), size));
    return null;
}

pub export fn ZG_UploadUniformBuffer(surface: ?ZawraGraphicsHandle, buffer: ?ZawraGraphicsBuffer, data: ?[*]const u8, len: usize) bool {
    if (surface == null or buffer == null) return false;
    if (builtin.os.tag == .linux) return vulkan.uploadUniformBuffer(@ptrCast(@alignCast(surface.?)), @ptrCast(@alignCast(buffer.?)), data, len);
    if (builtin.os.tag == .macos) return macos_metal.uploadUniformBuffer(@ptrCast(@alignCast(surface.?)), @ptrCast(@alignCast(buffer.?)), data, len);
    if (builtin.os.tag == .windows) return windows_d3d12.uploadUniformBuffer(@ptrCast(@alignCast(surface.?)), @ptrCast(@alignCast(buffer.?)), data, len);
    return false;
}

pub export fn ZG_BindUniformBuffer(cmd: ?ZawraGraphicsCommandBuffer, buffer: ?ZawraGraphicsBuffer, binding: u32, offset: u64) void {
    if (cmd == null or buffer == null) return;
    if (builtin.os.tag == .linux) vulkan.cmdBindUniformBuffer(@ptrCast(@alignCast(cmd.?)), @ptrCast(@alignCast(buffer.?)), binding, offset);
    if (builtin.os.tag == .macos) macos_metal.cmdBindUniformBuffer(@ptrCast(@alignCast(cmd.?)), @ptrCast(@alignCast(buffer.?)), binding, offset);
    if (builtin.os.tag == .windows) windows_d3d12.cmdBindUniformBuffer(@ptrCast(@alignCast(cmd.?)), @ptrCast(@alignCast(buffer.?)), binding, offset);
}

pub export fn ZG_SetVSync(handle: ZawraGraphicsHandle, enabled: bool) void {
    if (builtin.os.tag == .linux) {
        const surface: *vulkan.VulkanSurface = @ptrCast(@alignCast(handle));
        if (enabled) {
            vulkan.setPresentMode(surface, 2); // VK_PRESENT_MODE_FIFO_KHR
        } else {
            vulkan.setPresentMode(surface, 0); // VK_PRESENT_MODE_IMMEDIATE_KHR
        }
    } else if (builtin.os.tag == .windows) {
        const surface: *windows_d3d12.D3D12Surface = @ptrCast(@alignCast(handle));
        windows_d3d12.setVSync(surface, enabled);
    }
}

pub fn recreateSwapchainChecked(handle: ZawraGraphicsHandle, width: u32, height: u32) bool {
    if (builtin.os.tag == .linux) {
        const surface: *vulkan.VulkanSurface = @ptrCast(@alignCast(handle));
        return vulkan.recreateSwapchain(surface, width, height);
    } else if (builtin.os.tag == .macos) {
        const surface: *macos_metal.MetalSurface = @ptrCast(@alignCast(handle));
        macos_metal.recreateSwapchain(surface, width, height);
        return true;
    } else if (builtin.os.tag == .windows) {
        const surface: *windows_d3d12.D3D12Surface = @ptrCast(@alignCast(handle));
        return windows_d3d12.recreateSwapchain(surface, width, height);
    }
    return false;
}

pub export fn ZG_RecreateSwapchain(handle: ZawraGraphicsHandle, width: u32, height: u32) bool {
    return recreateSwapchainChecked(handle, width, height);
}

/// Detaches the native window (e.g. Android `ANativeWindow` on `onSurfaceDestroyed`)
/// without destroying the Vulkan device, pipelines, buffers, or textures.
pub export fn ZG_DetachNativeWindow(handle: ?ZawraGraphicsHandle) callconv(.c) void {
    if (handle == null) return;
    if (builtin.os.tag == .linux) {
        vulkan.detachNativeWindow(@ptrCast(@alignCast(handle.?)));
    }
}

/// Replaces the native window (e.g. Android `ANativeWindow` on `onSurfaceCreated`
/// after backgrounding) while preserving the existing Vulkan device and GPU resources.
pub export fn ZG_ReplaceNativeWindow(
    handle: ?ZawraGraphicsHandle,
    new_window: ?*anyopaque,
    width: u32,
    height: u32,
) callconv(.c) bool {
    if (handle == null) return false;
    if (builtin.os.tag == .linux) {
        return vulkan.replaceNativeWindow(@ptrCast(@alignCast(handle.?)), new_window, width, height);
    }
    return false;
}

/// Changes the surface MSAA sample count, recreating the surface render
/// pass/framebuffer (Linux/Vulkan only; returns false elsewhere).
///
/// Existing pipelines do not need to be recreated by the caller: they were
/// compiled against the old render pass/sample count, and `ZG_CmdBindPipeline`
/// lazily rebuilds them for the new signature on first bind (see there).
pub export fn ZG_SetMSAA(handle: ZawraGraphicsHandle, samples: u32) bool {
    if (builtin.os.tag == .linux) {
        const surface: *vulkan.VulkanSurface = @ptrCast(@alignCast(handle));
        return vulkan.setMSAA(surface, samples);
    }
    return false;
}

pub export fn ZG_CmdBindVertexBuffers(
    cmd: ZawraGraphicsCommandBuffer,
    first_binding: u32,
    buffers: [*]const ZawraGraphicsBuffer,
    offsets: [*]const u64,
    count: u32,
) void {
    if (builtin.os.tag == .linux) {
        const cmd_buf: *vulkan.VulkanCommandBuffer = @ptrCast(@alignCast(cmd));
        const n = @min(@as(usize, count), 16);
        const buf_slice = @as([*]const *vulkan.VulkanBuffer, @ptrCast(buffers))[0..n];
        vulkan.cmdBindVertexBuffers(cmd_buf, first_binding, buf_slice, offsets[0..n]);
    }
}

pub export fn ZG_CmdDrawInstanced(
    cmd: ZawraGraphicsCommandBuffer,
    vertex_count: u32,
    instance_count: u32,
    first_vertex: u32,
    first_instance: u32,
) void {
    if (builtin.os.tag == .linux) vulkan.cmdDrawInstanced(@ptrCast(@alignCast(cmd)), vertex_count, instance_count, first_vertex, first_instance);
    if (builtin.os.tag == .macos) macos_metal.cmdDraw(@ptrCast(@alignCast(cmd)), vertex_count, instance_count, first_vertex, first_instance);
    if (builtin.os.tag == .windows) windows_d3d12.cmdDraw(@ptrCast(@alignCast(cmd)), vertex_count, instance_count, first_vertex, first_instance);
}

pub export fn ZG_CmdBindIndexBuffer(
    cmd: ZawraGraphicsCommandBuffer,
    buffer: ZawraGraphicsBuffer,
    offset: u64,
    index_type: u32,
) void {
    if (builtin.os.tag == .linux) vulkan.cmdBindIndexBuffer(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(buffer)), offset, index_type);
    if (builtin.os.tag == .macos) macos_metal.cmdBindIndexBuffer(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(buffer)), offset, index_type);
    if (builtin.os.tag == .windows) windows_d3d12.cmdBindIndexBuffer(@ptrCast(@alignCast(cmd)), @ptrCast(@alignCast(buffer)), offset, index_type);
}

pub export fn ZG_CmdDrawIndexed(
    cmd: ZawraGraphicsCommandBuffer,
    index_count: u32,
    instance_count: u32,
    first_index: u32,
    vertex_offset: i32,
    first_instance: u32,
) void {
    if (builtin.os.tag == .linux) vulkan.cmdDrawIndexed(@ptrCast(@alignCast(cmd)), index_count, instance_count, first_index, vertex_offset, first_instance);
    if (builtin.os.tag == .macos) macos_metal.cmdDrawIndexed(@ptrCast(@alignCast(cmd)), index_count, instance_count, first_index, vertex_offset, first_instance);
    if (builtin.os.tag == .windows) windows_d3d12.cmdDrawIndexed(@ptrCast(@alignCast(cmd)), index_count, instance_count, first_index, vertex_offset, first_instance);
}

pub export fn ZG_CmdPushConstants(
    cmd: ZawraGraphicsCommandBuffer,
    pipeline: ZawraGraphicsPipeline,
    stage_flags: u32,
    offset: u32,
    size: u32,
    data: ?*const anyopaque,
) void {
    if (builtin.os.tag == .linux) vulkan.cmdPushConstants(
        @ptrCast(@alignCast(cmd)),
        @ptrCast(@alignCast(pipeline)),
        stage_flags,
        offset,
        size,
        data,
    );
    if (builtin.os.tag == .macos) macos_metal.cmdPushConstants(
        @ptrCast(@alignCast(cmd)),
        @ptrCast(@alignCast(pipeline)),
        stage_flags,
        offset,
        size,
        data,
    );
    if (builtin.os.tag == .windows) windows_d3d12.cmdPushConstants(
        @ptrCast(@alignCast(cmd)),
        @ptrCast(@alignCast(pipeline)),
        stage_flags,
        offset,
        size,
        data,
    );
}

pub export fn ZG_CreatePipelineWithLayoutDesc(
    handle: ?ZawraGraphicsHandle,
    vert: ?ZawraGraphicsShaderModule,
    frag: ?ZawraGraphicsShaderModule,
    bindings: ?[*]const ZawraGraphicsVertexBinding,
    binding_count: u32,
    attributes: ?[*]const ZawraGraphicsVertexAttribute,
    attribute_count: u32,
    desc: ?*const PipelineDesc,
) ?ZawraGraphicsPipeline {
    if (handle == null or vert == null or frag == null) return null;
    if (builtin.os.tag == .linux) {
        const binding_count_clamped = @min(@as(usize, binding_count), 16);
        const attr_count_clamped = @min(@as(usize, attribute_count), 16);
        const binding_slice = if (bindings) |b| @as([]const vulkan.VertexBinding, @ptrCast(b[0..binding_count_clamped])) else null;
        const attr_slice = if (attributes) |a| @as([]const vulkan.VertexAttribute, @ptrCast(a[0..attr_count_clamped])) else null;
        return @ptrCast(vulkan.createPipelineFromShadersWithLayout(
            @ptrCast(@alignCast(handle.?)),
            @ptrCast(@alignCast(vert.?)),
            @ptrCast(@alignCast(frag.?)),
            binding_slice,
            attr_slice,
            desc,
        ));
    }
    if (builtin.os.tag == .macos) {
        return @ptrCast(macos_metal.createPipelineFromShadersWithLayout(
            @ptrCast(@alignCast(handle.?)),
            @ptrCast(@alignCast(vert.?)),
            @ptrCast(@alignCast(frag.?)),
            if (bindings) |b| @ptrCast(b) else null,
            binding_count,
            if (attributes) |a| @ptrCast(a) else null,
            attribute_count,
            desc,
        ));
    }
    if (builtin.os.tag == .windows) {
        return @ptrCast(windows_d3d12.createPipelineFromShadersWithLayout(
            @ptrCast(@alignCast(handle.?)),
            @ptrCast(@alignCast(vert.?)),
            @ptrCast(@alignCast(frag.?)),
            if (bindings) |b| @ptrCast(b) else null,
            binding_count,
            if (attributes) |a| @ptrCast(a) else null,
            attribute_count,
            desc,
        ));
    }
    return null;
}

pub export fn ZG_CreatePipelineWithLayout(
    handle: ?ZawraGraphicsHandle,
    vert: ?ZawraGraphicsShaderModule,
    frag: ?ZawraGraphicsShaderModule,
    bindings: ?[*]const ZawraGraphicsVertexBinding,
    binding_count: u32,
    attributes: ?[*]const ZawraGraphicsVertexAttribute,
    attribute_count: u32,
) ?ZawraGraphicsPipeline {
    return ZG_CreatePipelineWithLayoutDesc(
        handle,
        vert,
        frag,
        bindings,
        binding_count,
        attributes,
        attribute_count,
        null,
    );
}

pub export fn ZG_CreateComputePipeline(
    surface_handle: ?ZawraGraphicsHandle,
    comp_module: ?ZawraGraphicsShaderModule,
    storage_bindings: ?[*]const ZawraGraphicsStorageBinding,
    binding_count: u32,
) ?ZawraGraphicsComputePipeline {
    if (surface_handle == null or comp_module == null) return null;
    if (builtin.os.tag == .linux) {
        const binding_count_clamped = @min(@as(usize, binding_count), 16);
        const bindings_slice = if (storage_bindings) |b|
            @as([]const vulkan.StorageBinding, @ptrCast(b[0..binding_count_clamped]))
        else
            &[0]vulkan.StorageBinding{};
        return @ptrCast(vulkan.createComputePipeline(
            @ptrCast(@alignCast(surface_handle.?)),
            @as(*vulkan.VulkanShaderModule, @ptrCast(@alignCast(comp_module.?))).module,
            bindings_slice,
        ));
    }
    return null;
}

pub export fn ZG_DestroyComputePipeline(
    surface_handle: ?ZawraGraphicsHandle,
    pipeline: ?ZawraGraphicsComputePipeline,
) void {
    if (surface_handle == null or pipeline == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyComputePipeline(
        @ptrCast(@alignCast(surface_handle.?)),
        @ptrCast(@alignCast(pipeline.?)),
    );
}

pub export fn ZG_BindComputePipeline(
    cmd_handle: ?ZawraGraphicsCommandBuffer,
    pipeline: ?ZawraGraphicsComputePipeline,
) void {
    if (cmd_handle == null or pipeline == null) return;
    if (builtin.os.tag == .linux) vulkan.cmdBindComputePipeline(
        @ptrCast(@alignCast(cmd_handle.?)),
        @ptrCast(@alignCast(pipeline.?)),
    );
}

pub export fn ZG_CmdDispatch(
    cmd_handle: ?ZawraGraphicsCommandBuffer,
    x: u32,
    y: u32,
    z: u32,
) void {
    if (cmd_handle == null) return;
    if (builtin.os.tag == .linux) vulkan.cmdDispatch(
        @ptrCast(@alignCast(cmd_handle.?)),
        x,
        y,
        z,
    );
}

pub export fn ZG_CreateStorageBuffer(
    surface_handle: ?ZawraGraphicsHandle,
    size: u32,
) ?ZawraGraphicsBuffer {
    if (surface_handle == null) return null;
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createStorageBuffer(
        @ptrCast(@alignCast(surface_handle.?)),
        size,
    ));
    return null;
}

pub export fn ZG_BindStorageBuffer(
    cmd_handle: ?ZawraGraphicsCommandBuffer,
    pipeline: ?ZawraGraphicsComputePipeline,
    buffer: ?ZawraGraphicsBuffer,
    binding: u32,
) void {
    if (cmd_handle == null or pipeline == null or buffer == null) return;
    if (builtin.os.tag == .linux) vulkan.bindStorageBuffer(
        @ptrCast(@alignCast(cmd_handle.?)),
        @ptrCast(@alignCast(pipeline.?)),
        @ptrCast(@alignCast(buffer.?)),
        binding,
    );
}

pub export fn ZG_CreateTimerQuery(surface_handle: ?ZawraGraphicsHandle) ?*anyopaque {
    if (surface_handle == null) return null;
    if (builtin.os.tag == .linux) {
        const query = vulkan.createTimerQuery(@ptrCast(@alignCast(surface_handle.?))) orelse return null;
        return @ptrCast(query);
    }
    return null;
}

pub export fn ZG_DestroyTimerQuery(surface_handle: ?ZawraGraphicsHandle, query: ?*anyopaque) void {
    if (surface_handle == null or query == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyTimerQuery(
        @ptrCast(@alignCast(surface_handle.?)),
        @ptrCast(@alignCast(query.?)),
    );
}

pub export fn ZG_CmdWriteTimestampBegin(cmd: ZawraGraphicsCommandBuffer, query: ?*anyopaque) void {
    if (query == null) return;
    if (builtin.os.tag == .linux) {
        const c_cmd: *vulkan.VulkanCommandBuffer = @ptrCast(@alignCast(cmd));
        const q: *vulkan.VulkanTimerQuery = @ptrCast(@alignCast(query.?));
        vulkan.cmdResetQueryPool(c_cmd, q);
    }
}

pub export fn ZG_CmdWriteTimestampEnd(cmd: ZawraGraphicsCommandBuffer, query: ?*anyopaque) void {
    if (query == null) return;
    if (builtin.os.tag == .linux) {
        const c_cmd: *vulkan.VulkanCommandBuffer = @ptrCast(@alignCast(cmd));
        const q: *vulkan.VulkanTimerQuery = @ptrCast(@alignCast(query.?));
        vulkan.cmdWriteTimestampEnd(c_cmd, q);
    }
}

pub export fn ZG_GetTimerQueryNs(surface_handle: ?ZawraGraphicsHandle, query: ?*anyopaque) f64 {
    if (surface_handle == null or query == null) return -1.0;
    if (builtin.os.tag == .linux) {
        const result = vulkan.getTimerQueryResults(
            @ptrCast(@alignCast(surface_handle.?)),
            @ptrCast(@alignCast(query.?)),
        );
        return result orelse -1.0;
    }
    return -1.0;
}

pub const ZawraGraphicsMRTSurface = *anyopaque;
pub const ZawraGraphicsStencilSurface = *anyopaque;

pub export fn ZG_CreateMRTSurface(handle: ZawraGraphicsHandle, width: u32, height: u32, attachment_count: u32) ?ZawraGraphicsMRTSurface {
    if (builtin.os.tag == .linux) {
        const result = vulkan.createMRTSurface(@ptrCast(@alignCast(handle)), width, height, attachment_count);
        if (result) |r| return @ptrCast(r);
    }
    return null;
}

pub export fn ZG_DestroyMRTSurface(mrt_handle: ?ZawraGraphicsMRTSurface) void {
    if (mrt_handle == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyMRTSurface(@ptrCast(@alignCast(mrt_handle.?)));
}

pub export fn ZG_BeginMRTCommandBuffer(handle: ZawraGraphicsHandle, mrt_handle: ZawraGraphicsMRTSurface) ?ZawraGraphicsCommandBuffer {
    _ = handle;
    if (builtin.os.tag == .linux) {
        const mrt: *vulkan.MRTSurface = @ptrCast(@alignCast(mrt_handle));
        const result = vulkan.beginMRTCommandBuffer(mrt);
        if (result) |r| return @ptrCast(r);
    }
    return null;
}

pub export fn ZG_EndMRTSurface(mrt_handle: ZawraGraphicsMRTSurface) void {
    if (builtin.os.tag == .linux) {
        const mrt: *vulkan.MRTSurface = @ptrCast(@alignCast(mrt_handle));
        vulkan.endMRTSurface(mrt);
    }
}

pub export fn ZG_ReadMRTTexture(mrt_handle: ZawraGraphicsMRTSurface, index: u32, out_buf: ?[*]u8, len: usize) bool {
    if (builtin.os.tag == .linux) {
        const mrt: *vulkan.MRTSurface = @ptrCast(@alignCast(mrt_handle));
        return vulkan.readMRTTexture(mrt, index, out_buf, len);
    }
    return false;
}

pub export fn ZG_CreateStencilSurface(handle: ZawraGraphicsHandle, width: u32, height: u32) ?ZawraGraphicsStencilSurface {
    if (builtin.os.tag == .linux) {
        const result = vulkan.createStencilSurface(@ptrCast(@alignCast(handle)), width, height);
        if (result) |r| return @ptrCast(r);
    }
    return null;
}

pub export fn ZG_DestroyStencilSurface(stencil_handle: ?ZawraGraphicsStencilSurface) void {
    if (stencil_handle == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyStencilSurface(@ptrCast(@alignCast(stencil_handle.?)));
}

pub export fn ZG_BeginStencilCommandBuffer(stencil_handle: ZawraGraphicsStencilSurface) ?ZawraGraphicsCommandBuffer {
    if (builtin.os.tag == .linux) {
        const stencil: *vulkan.StencilSurface = @ptrCast(@alignCast(stencil_handle));
        const result = vulkan.beginStencilCommandBuffer(stencil);
        if (result) |r| return @ptrCast(r);
    }
    return null;
}

pub export fn ZG_EndStencilSurface(stencil_handle: ZawraGraphicsStencilSurface) void {
    if (builtin.os.tag == .linux) {
        const stencil: *vulkan.StencilSurface = @ptrCast(@alignCast(stencil_handle));
        vulkan.endStencilSurface(stencil);
    }
}

pub export fn ZG_ReadStencilColorTexture(stencil_handle: ZawraGraphicsStencilSurface, out_buf: ?[*]u8, len: usize) bool {
    if (builtin.os.tag == .linux) {
        const stencil: *vulkan.StencilSurface = @ptrCast(@alignCast(stencil_handle));
        return vulkan.readStencilColorTexture(stencil, out_buf, len);
    }
    return false;
}

pub export fn ZG_CreateStencilPipeline(handle: ?ZawraGraphicsHandle, desc: *const PipelineDesc) ?ZawraGraphicsPipeline {
    if (handle == null) return null;
    if (builtin.os.tag == .linux) return @ptrCast(vulkan.createStencilPipeline(@ptrCast(@alignCast(handle.?)), desc));
    return null;
}

pub export fn ZG_CmdSetStencilMask(cmd: ZawraGraphicsCommandBuffer, compare_op: u32, reference: u32, compare_mask: u32, write_mask: u32, fail_op: u32, depth_fail_op: u32, pass_op: u32) void {
    _ = compare_op;
    _ = fail_op;
    _ = depth_fail_op;
    _ = pass_op;
    if (builtin.os.tag == .linux) {
        const c_cmd: *vulkan.VulkanCommandBuffer = @ptrCast(@alignCast(cmd));
        vulkan.cmdSetStencilMask(c_cmd, vulkan.VK_STENCIL_FACE_FRONT_AND_BACK, reference, compare_mask, write_mask);
    }
}

pub export fn ZG_BindStencilWritePipeline(stencil_handle: ZawraGraphicsStencilSurface, cmd: ZawraGraphicsCommandBuffer) void {
    if (builtin.os.tag == .linux) {
        const stencil: *vulkan.StencilSurface = @ptrCast(@alignCast(stencil_handle));
        const c_cmd: *vulkan.VulkanCommandBuffer = @ptrCast(@alignCast(cmd));
        vulkan.cmdBindStencilPipeline(c_cmd, stencil.write_pipeline, stencil.write_pipeline_layout, stencil.descriptor_set);
    }
}

pub export fn ZG_BindStencilTestPipeline(stencil_handle: ZawraGraphicsStencilSurface, cmd: ZawraGraphicsCommandBuffer) void {
    if (builtin.os.tag == .linux) {
        const stencil: *vulkan.StencilSurface = @ptrCast(@alignCast(stencil_handle));
        const c_cmd: *vulkan.VulkanCommandBuffer = @ptrCast(@alignCast(cmd));
        vulkan.cmdBindStencilPipeline(c_cmd, stencil.test_pipeline, stencil.test_pipeline_layout, stencil.descriptor_set);
    }
}

pub export fn ZG_GetDeviceProperty(handle: ZawraGraphicsHandle, name: u32) u32 {
    if (builtin.os.tag == .linux) return vulkan.getDeviceProperty(@ptrCast(@alignCast(handle)), name);
    if (builtin.os.tag == .macos) return macos_metal.getDeviceProperty(@as(*macos_metal.MetalSurface, @ptrCast(@alignCast(handle))), name);
    if (builtin.os.tag == .windows) return windows_d3d12.getDeviceProperty(@as(*windows_d3d12.D3D12Surface, @ptrCast(@alignCast(handle))), name);
    return 0;
}

pub const ZawraGraphicsRenderbuffer = *anyopaque;
pub const ZawraGraphicsFramebuffer = *anyopaque;

pub export fn ZG_CreateRenderbuffer(handle: ZawraGraphicsHandle, format: u32, width: u32, height: u32) ?ZawraGraphicsRenderbuffer {
    if (builtin.os.tag == .linux) {
        const result = vulkan.createRenderbuffer(@ptrCast(@alignCast(handle)), format, width, height);
        if (result) |r| return @ptrCast(r);
    }
    return null;
}

pub export fn ZG_DestroyRenderbuffer(handle: ZawraGraphicsHandle, renderbuffer: ?ZawraGraphicsRenderbuffer) void {
    if (renderbuffer == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyRenderbuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(renderbuffer.?)));
}

pub export fn ZG_CreateFramebuffer(
    handle: ZawraGraphicsHandle,
    color_texture: ?ZawraGraphicsTexture,
    width: u32,
    height: u32,
    depth_stencil_rb: ?ZawraGraphicsRenderbuffer,
) ?ZawraGraphicsFramebuffer {
    if (builtin.os.tag == .linux) {
        const result = vulkan.createFramebuffer(
            @ptrCast(@alignCast(handle)),
            if (color_texture) |t| @ptrCast(@alignCast(t)) else null,
            width,
            height,
            if (depth_stencil_rb) |rb| @ptrCast(@alignCast(rb)) else null,
        );
        if (result) |r| return @ptrCast(r);
    }
    return null;
}

pub export fn ZG_DestroyFramebuffer(handle: ZawraGraphicsHandle, framebuffer: ?ZawraGraphicsFramebuffer) void {
    if (framebuffer == null) return;
    if (builtin.os.tag == .linux) vulkan.destroyFramebuffer(@ptrCast(@alignCast(handle)), @ptrCast(@alignCast(framebuffer.?)));
}

pub export fn ZG_CmdBindFramebuffer(handle: ZawraGraphicsHandle, cmd: ZawraGraphicsCommandBuffer, framebuffer: ZawraGraphicsFramebuffer) void {
    if (builtin.os.tag == .linux) {
        vulkan.cmdBindFramebuffer(
            @ptrCast(@alignCast(handle)),
            @ptrCast(@alignCast(cmd)),
            @ptrCast(@alignCast(framebuffer)),
        );
    }
}

pub export fn ZG_FramebufferAttachTexture(
    handle: ZawraGraphicsHandle,
    framebuffer: ZawraGraphicsFramebuffer,
    attachment: u32,
    texture: ZawraGraphicsTexture,
    mip_level: u32,
) bool {
    if (builtin.os.tag == .linux) {
        return vulkan.framebufferAttachTexture(
            @ptrCast(@alignCast(handle)),
            @ptrCast(@alignCast(framebuffer)),
            attachment,
            @ptrCast(@alignCast(texture)),
            mip_level,
        );
    }
    return false;
}

pub export fn ZG_FramebufferAttachRenderbuffer(
    handle: ZawraGraphicsHandle,
    framebuffer: ZawraGraphicsFramebuffer,
    attachment: u32,
    renderbuffer: ZawraGraphicsRenderbuffer,
) bool {
    if (builtin.os.tag == .linux) {
        return vulkan.framebufferAttachRenderbuffer(
            @ptrCast(@alignCast(handle)),
            @ptrCast(@alignCast(framebuffer)),
            attachment,
            @ptrCast(@alignCast(renderbuffer)),
        );
    }
    return false;
}

test "ZG_GetExternalSurfaceKind matches target OS" {
    const expected: u32 = switch (builtin.os.tag) {
        .linux => @backingInt(ExternalSurfaceKind.linux_dmabuf),
        .macos => @backingInt(ExternalSurfaceKind.macos_iosurface),
        .windows => @backingInt(ExternalSurfaceKind.windows_handle),
        else => @backingInt(ExternalSurfaceKind.none),
    };
    try std.testing.expectEqual(expected, ZG_GetExternalSurfaceKind());
}

test "ExternalSurfaceInfo layout matches C ABI expectations" {
    try std.testing.expectEqual(@as(usize, 0), @offsetOf(ExternalSurfaceInfo, "kind"));
    try std.testing.expectEqual(@as(usize, 4), @offsetOf(ExternalSurfaceInfo, "width"));
    try std.testing.expectEqual(@as(usize, 8), @offsetOf(ExternalSurfaceInfo, "height"));
    try std.testing.expectEqual(@as(usize, 12), @offsetOf(ExternalSurfaceInfo, "stride"));
    try std.testing.expectEqual(@as(usize, 16), @offsetOf(ExternalSurfaceInfo, "offset"));
    try std.testing.expectEqual(@as(usize, 20), @offsetOf(ExternalSurfaceInfo, "format"));
    try std.testing.expectEqual(@as(usize, 24), @offsetOf(ExternalSurfaceInfo, "modifier"));
    try std.testing.expectEqual(@as(usize, 32), @offsetOf(ExternalSurfaceInfo, "handle"));
    try std.testing.expectEqual(@as(usize, 40), @sizeOf(ExternalSurfaceInfo));
}

test "ZG_GetWindowBackendKind matches target OS and ABI" {
    const expected: u32 = switch (builtin.os.tag) {
        .linux => if (builtin.abi.isAndroid())
            @backingInt(WindowBackendKind.android)
        else
            @backingInt(WindowBackendKind.wayland),
        .macos => @backingInt(WindowBackendKind.cocoa),
        .windows => @backingInt(WindowBackendKind.win32),
        else => @backingInt(WindowBackendKind.none),
    };
    try std.testing.expectEqual(expected, ZG_GetWindowBackendKind());
}

test "WindowBackendKind enum values re-exported from lib.zig" {
    try std.testing.expectEqual(@as(u32, 0), @backingInt(WindowBackendKind.none));
    try std.testing.expectEqual(@as(u32, 1), @backingInt(WindowBackendKind.wayland));
    try std.testing.expectEqual(@as(u32, 2), @backingInt(WindowBackendKind.x11));
    try std.testing.expectEqual(@as(u32, 3), @backingInt(WindowBackendKind.cocoa));
    try std.testing.expectEqual(@as(u32, 4), @backingInt(WindowBackendKind.win32));
    try std.testing.expectEqual(@as(u32, 5), @backingInt(WindowBackendKind.android));
}

test "ZawraVulkanContext layout matches C ABI expectations" {
    if (@sizeOf(*anyopaque) == 8) {
        try std.testing.expectEqual(@as(usize, 0), @offsetOf(ZawraVulkanContext, "instance"));
        try std.testing.expectEqual(@as(usize, 8), @offsetOf(ZawraVulkanContext, "physical_device"));
        try std.testing.expectEqual(@as(usize, 16), @offsetOf(ZawraVulkanContext, "device"));
        try std.testing.expectEqual(@as(usize, 24), @offsetOf(ZawraVulkanContext, "queue"));
        try std.testing.expectEqual(@as(usize, 32), @offsetOf(ZawraVulkanContext, "graphics_queue_family"));
        try std.testing.expectEqual(@as(usize, 36), @offsetOf(ZawraVulkanContext, "api_version"));
        try std.testing.expectEqual(@as(usize, 40), @offsetOf(ZawraVulkanContext, "get_instance_proc_addr"));
        try std.testing.expectEqual(@as(usize, 48), @offsetOf(ZawraVulkanContext, "get_device_proc_addr"));
        try std.testing.expectEqual(@as(usize, 8), @alignOf(ZawraVulkanContext));
        try std.testing.expectEqual(@as(usize, 56), @sizeOf(ZawraVulkanContext));
    }
}
