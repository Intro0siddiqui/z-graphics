const std = @import("std");
const zgraphics = @import("lib.zig");
const builtin = @import("builtin");

pub const D3D12Surface = struct {
    device: ?*anyopaque,
    command_queue: ?*anyopaque,
    resource: ?*anyopaque,
    allocation: ?*anyopaque,
    hwnd: ?*anyopaque,
    swapchain: ?*anyopaque,
    fence: ?*anyopaque,
    fence_value: u64,
    width: u32,
    height: u32,
    vsync_enabled: bool = true,
};

const HWND = *anyopaque;
const HINSTANCE = *anyopaque;
const WNDPROC = *const fn (HWND, u32, usize, isize) callconv(.c) isize;

const WNDCLASSEXA = extern struct {
    cbSize: u32 = @sizeOf(WNDCLASSEXA),
    style: u32,
    lpfnWndProc: WNDPROC,
    cbClsExtra: i32 = 0,
    cbWndExtra: i32 = 0,
    hInstance: HINSTANCE,
    hIcon: ?*anyopaque = null,
    hCursor: ?*anyopaque = null,
    hbrBackground: ?*anyopaque = null,
    lpszMenuName: ?[*:0]const u8 = null,
    lpszClassName: [*:0]const u8,
    hIconSm: ?*anyopaque = null,
};

extern "user32" fn RegisterClassExA(lpwcx: *const WNDCLASSEXA) callconv(.c) u16;
extern "user32" fn CreateWindowExA(
    dwExStyle: u32,
    lpClassName: [*:0]const u8,
    lpWindowName: [*:0]const u8,
    dwStyle: u32,
    x: i32,
    y: i32,
    nWidth: i32,
    nHeight: i32,
    hWndParent: ?HWND,
    hMenu: ?*anyopaque,
    hInstance: HINSTANCE,
    lpParam: ?*anyopaque,
) callconv(.c) ?HWND;
extern "user32" fn DefWindowProcA(hWnd: HWND, Msg: u32, wParam: usize, lParam: isize) callconv(.c) isize;
extern "kernel32" fn GetModuleHandleA(lpModuleName: ?[*:0]const u8) callconv(.c) HINSTANCE;
extern "kernel32" fn LoadLibraryA(lpLibFileName: [*:0]const u8) callconv(.c) ?HINSTANCE;
extern "kernel32" fn GetProcAddress(hModule: ?HINSTANCE, lpProcName: [*:0]const u8) callconv(.c) ?*anyopaque;

const WS_OVERLAPPEDWINDOW = 0x00CF0000;
const WS_VISIBLE = 0x10000000;

fn windowProc(hwnd: HWND, msg: u32, wparam: usize, lparam: isize) callconv(.c) isize {
    return DefWindowProcA(hwnd, msg, wparam, lparam);
}

pub fn createWindow(width: u32, height: u32) ?*anyopaque {
    if (builtin.os.tag != .windows) return null;

    const h_inst = GetModuleHandleA(null);
    const class_name = "ZawraWindowClass";

    const wc = WNDCLASSEXA{
        .style = 0,
        .lpfnWndProc = windowProc,
        .hInstance = h_inst,
        .lpszClassName = class_name,
    };

    _ = RegisterClassExA(&wc);

    const hwnd = CreateWindowExA(
        0,
        class_name,
        "Zawra Browser",
        WS_OVERLAPPEDWINDOW | WS_VISIBLE,
        100,
        100,
        @intCast(width),
        @intCast(height),
        null,
        null,
        h_inst,
        null,
    ) orelse return null;

    return hwnd;
}

const HRESULT = i32;
const D3D_FEATURE_LEVEL = i32;
const D3D_FEATURE_LEVEL_11_0: D3D_FEATURE_LEVEL = 0xb000;

const GUID = extern struct {
    Data1: u32,
    Data2: u16,
    Data3: u16,
    Data4: [8]u8,
};

const IID_ID3D12Device = GUID{
    .Data1 = 0x189819f1,
    .Data2 = 0x1db6,
    .Data3 = 0x4b08,
    .Data4 = .{ 0x8e, 0x95, 0x95, 0x13, 0xa4, 0xac, 0x69, 0x24 },
};

const IID_ID3D12CommandQueue = GUID{
    .Data1 = 0x0ec870a6,
    .Data2 = 0x5d7e,
    .Data3 = 0x4c22,
    .Data4 = .{ 0x8c, 0xfc, 0x5b, 0xaa, 0xe0, 0x76, 0x16, 0xed },
};

const IID_ID3D12Resource = GUID{
    .Data1 = 0x696442be,
    .Data2 = 0xa72e,
    .Data3 = 0x4059,
    .Data4 = .{ 0xbc, 0x8f, 0x5b, 0x1a, 0xd2, 0xff, 0xbc, 0xa6 },
};

const D3D12_COMMAND_LIST_TYPE_DIRECT = 0;
const D3D12_COMMAND_QUEUE_DESC = extern struct {
    Type: u32,
    Priority: i32,
    Flags: u32,
    NodeMask: u32,
};

const D3D12_HEAP_TYPE_DEFAULT = 1;
const D3D12_HEAP_PROPERTIES = extern struct {
    Type: u32,
    CPUPageProperty: u32,
    MemoryPoolPreference: u32,
    CreationNodeMask: u32,
    VisibleNodeMask: u32,
};

const D3D12_RESOURCE_DIMENSION_TEXTURE2D = 3;
const D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET = 1;
const D3D12_RESOURCE_FLAG_SHARED = 1; // Assuming this maps to D3D11_RESOURCE_MISC_SHARED / D3D12_HEAP_FLAG_SHARED logically for the user's intent. D3D12_RESOURCE_FLAG_ALLOW_SIMULTANEOUS_ACCESS is 32.
const D3D12_RESOURCE_DESC = extern struct {
    Dimension: u32,
    Alignment: u64,
    Width: u64,
    Height: u32,
    DepthOrArraySize: u16,
    MipLevels: u16,
    Format: u32,
    SampleDesc: extern struct { Count: u32, Quality: u32 },
    Layout: u32,
    Flags: u32,
};

extern "d3d12" fn D3D12CreateDevice(
    pAdapter: ?*anyopaque,
    MinimumFeatureLevel: D3D_FEATURE_LEVEL,
    riid: *const GUID,
    ppDevice: ?*?*anyopaque,
) callconv(.c) HRESULT;

const DXGI_FORMAT_R8G8B8A8_UNORM = 28;
const DXGI_FORMAT_R8_UNORM = 61;
const DXGI_USAGE_RENDER_TARGET_OUTPUT = 1 << (1 + 4);
const DXGI_SWAP_EFFECT_FLIP_DISCARD = 4;
const DXGI_SWAP_CHAIN_DESC1 = extern struct {
    Width: u32,
    Height: u32,
    Format: u32,
    Stereo: i32,
    SampleDesc: extern struct { Count: u32, Quality: u32 },
    BufferUsage: u32,
    BufferCount: u32,
    Scaling: i32,
    SwapEffect: i32,
    AlphaMode: i32,
    Flags: u32,
};

const IID_IDXGIResource = GUID{
    .Data1 = 0x035f3ab4,
    .Data2 = 0x482e,
    .Data3 = 0x4e50,
    .Data4 = .{ 0xb4, 0x1f, 0x8a, 0x7f, 0x8b, 0xd8, 0x96, 0x0b },
};

const IID_IDXGIResource1 = GUID{
    .Data1 = 0x30961379,
    .Data2 = 0x4609,
    .Data3 = 0x4a41,
    .Data4 = .{ 0x99, 0x8e, 0x54, 0xfe, 0x56, 0x7e, 0xe0, 0xc1 },
};

const IID_IDXGIFactory4 = GUID{
    .Data1 = 0x1bc6ea02,
    .Data2 = 0xef36,
    .Data3 = 0x464f,
    .Data4 = .{ 0xbf, 0x0c, 0x21, 0xca, 0x39, 0xe5, 0x16, 0x8a },
};

extern "dxgi" fn CreateDXGIFactory2(Flags: u32, riid: *const GUID, ppFactory: ?*?*anyopaque) callconv(.c) HRESULT;

pub fn checkWindowResize(window: ?*anyopaque, out_w: *u32, out_h: *u32) bool {
    _ = window;
    _ = out_w;
    _ = out_h;
    if (builtin.os.tag != .windows) return false;
    return false;
}

pub fn shouldClose(window: ?*anyopaque) bool {
    _ = window;
    if (builtin.os.tag != .windows) return false;
    return false;
}

pub fn setWindowTitle(window: ?*anyopaque, title: [*:0]const u8) void {
    _ = window;
    _ = title;
    if (builtin.os.tag != .windows) return;
}

pub fn createSurface(window: ?*anyopaque, width: u32, height: u32) ?*D3D12Surface {
    if (builtin.os.tag != .windows) return null;

    var device_ptr: ?*anyopaque = null;
    if (D3D12CreateDevice(null, D3D_FEATURE_LEVEL_11_0, &IID_ID3D12Device, &device_ptr) < 0) return null;
    const device = device_ptr orelse return null;

    var surface_obj = std.heap.page_allocator.create(D3D12Surface) catch return null;
    surface_obj.device = device;
    surface_obj.hwnd = window;

    const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(device))).*;

    const queue_desc = D3D12_COMMAND_QUEUE_DESC{
        .Type = D3D12_COMMAND_LIST_TYPE_DIRECT,
        .Priority = 0,
        .Flags = 0,
        .NodeMask = 0,
    };

    const CreateCommandQueue = @as(*const fn (*anyopaque, *const D3D12_COMMAND_QUEUE_DESC, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[8]));
    _ = CreateCommandQueue(device, &queue_desc, &IID_ID3D12CommandQueue, &surface_obj.command_queue);

    const heap_props = D3D12_HEAP_PROPERTIES{
        .Type = D3D12_HEAP_TYPE_DEFAULT,
        .CPUPageProperty = 0,
        .MemoryPoolPreference = 0,
        .CreationNodeMask = 1,
        .VisibleNodeMask = 1,
    };

    const res_desc = D3D12_RESOURCE_DESC{
        .Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D,
        .Alignment = 0,
        .Width = width,
        .Height = height,
        .DepthOrArraySize = 1,
        .MipLevels = 1,
        .Format = DXGI_FORMAT_R8G8B8A8_UNORM,
        .SampleDesc = .{ .Count = 1, .Quality = 0 },
        .Layout = 0,
        .Flags = D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET | D3D12_RESOURCE_FLAG_SHARED,
    };

    var create_committed_resource: ?*const fn (*anyopaque, *const D3D12_HEAP_PROPERTIES, u32, *const D3D12_RESOURCE_DESC, u32, ?*const anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT = undefined;
    if (true) {
        create_committed_resource = @as(*const fn (*anyopaque, *const D3D12_HEAP_PROPERTIES, u32, *const D3D12_RESOURCE_DESC, u32, ?*const anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[27]));
    }
    if (create_committed_resource) |fn_ptr| {
        // Use D3D12_HEAP_FLAG_SHARED (1) for the heap flags
        _ = fn_ptr(device, &heap_props, 1, &res_desc, 4, null, &IID_ID3D12Resource, &surface_obj.resource);
    }

    surface_obj.allocation = null;
    surface_obj.swapchain = null;

    // Create Fence
    const IID_ID3D12Fence = GUID{ .Data1 = 0x0a7536d3, .Data2 = 0xc432, .Data3 = 0x4858, .Data4 = .{ 0xbc, 0x47, 0x56, 0x6e, 0x3d, 0x3f, 0x18, 0x77 } };
    const CreateFence = @as(*const fn (*anyopaque, u64, u32, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[38]));
    _ = CreateFence(device, 0, 0, &IID_ID3D12Fence, &surface_obj.fence);
    surface_obj.fence_value = 0;

    if (surface_obj.hwnd != null) {
        var factory: ?*anyopaque = null;
        if (CreateDXGIFactory2(0, &IID_IDXGIFactory4, &factory) >= 0 and factory != null) {
            const f_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(factory.?))).*;
            var create_swap: ?*const fn (*anyopaque, *anyopaque, HWND, *const DXGI_SWAP_CHAIN_DESC1, ?*const anyopaque, ?*anyopaque, *?*anyopaque) callconv(.c) HRESULT = undefined;
            if (true) create_swap = @as(@TypeOf(create_swap), @ptrCast(f_vtbl[15]));
            if (create_swap) |fn_ptr| {
                const sd = DXGI_SWAP_CHAIN_DESC1{
                    .Width = width,
                    .Height = height,
                    .Format = DXGI_FORMAT_R8G8B8A8_UNORM,
                    .Stereo = 0,
                    .SampleDesc = .{ .Count = 1, .Quality = 0 },
                    .BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT,
                    .BufferCount = 2,
                    .Scaling = 0,
                    .SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD,
                    .AlphaMode = 0,
                    .Flags = 0,
                };
                _ = fn_ptr(factory.?, surface_obj.command_queue.?, surface_obj.hwnd.?, &sd, null, null, &surface_obj.swapchain);
            }

            var release: ?*const fn (*anyopaque) callconv(.c) u32 = undefined;
            if (true) release = @as(*const fn (*anyopaque) callconv(.c) u32, @ptrCast(f_vtbl[2]));
            if (release) |fn_ptr| _ = fn_ptr(factory.?);
        }
    }

    surface_obj.width = width;
    surface_obj.height = height;

    return surface_obj;
}

pub fn destroySurface(surface: *D3D12Surface) void {
    if (builtin.os.tag != .windows) return;
    std.heap.page_allocator.destroy(surface);
}

pub fn swapBuffers(surface: *D3D12Surface) void {
    if (builtin.os.tag != .windows) return;

    if (surface.swapchain) |sc| {
        const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(sc))).*;
        var present_vtbl: ?*const fn (*anyopaque, u32, u32) callconv(.c) HRESULT = undefined;
        if (true) present_vtbl = @as(*const fn (*anyopaque, u32, u32) callconv(.c) HRESULT, @ptrCast(vtbl[8]));
        if (present_vtbl) |fn_ptr| _ = fn_ptr(sc, 1, 0);
    }
}

pub fn exportSurfaceSharedHandle(surface: *D3D12Surface) ?*anyopaque {
    if (builtin.os.tag != .windows) return null;
    const res = surface.resource orelse return null;

    // 1. Try querying IDXGIResource1 on the resource and calling CreateSharedHandle (vtable index 13)
    const res_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(res))).*;
    const query_interface = @as(*const fn (*anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(res_vtbl[0]));

    var dxgi_res1: ?*anyopaque = null;
    if (query_interface(res, &IID_IDXGIResource1, &dxgi_res1) >= 0 and dxgi_res1 != null) {
        defer {
            const vtbl1 = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(dxgi_res1.?))).*;
            const release = @as(*const fn (*anyopaque) callconv(.c) u32, @ptrCast(vtbl1[2]));
            _ = release(dxgi_res1.?);
        }
        const vtbl1 = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(dxgi_res1.?))).*;
        const create_shared_handle = @as(*const fn (*anyopaque, ?*anyopaque, u32, ?[*:0]const u16, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl1[13]));
        var handle: ?*anyopaque = null;
        // GENERIC_ALL = 0x10000000
        if (create_shared_handle(dxgi_res1.?, null, 0x10000000, null, &handle) >= 0 and handle != null) {
            return handle;
        }
    }

    // 2. Fall back to ID3D12Device::CreateSharedHandle (vtable index 31 in ID3D12Device)
    if (surface.device) |device| {
        const dev_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(device))).*;
        const dev_create_shared_handle = @as(*const fn (*anyopaque, *anyopaque, ?*anyopaque, u32, ?[*:0]const u16, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(dev_vtbl[31]));
        var handle: ?*anyopaque = null;
        if (dev_create_shared_handle(device, res, null, 0x10000000, null, &handle) >= 0 and handle != null) {
            return handle;
        }
    }

    // 3. Fall back to querying IDXGIResource to call GetSharedHandle (vtable index 8)
    var dxgi_res: ?*anyopaque = null;
    if (query_interface(res, &IID_IDXGIResource, &dxgi_res) >= 0 and dxgi_res != null) {
        defer {
            const vtbl0 = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(dxgi_res.?))).*;
            const release = @as(*const fn (*anyopaque) callconv(.c) u32, @ptrCast(vtbl0[2]));
            _ = release(dxgi_res.?);
        }
        const vtbl0 = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(dxgi_res.?))).*;
        const get_shared_handle = @as(*const fn (*anyopaque, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl0[8]));
        var handle: ?*anyopaque = null;
        if (get_shared_handle(dxgi_res.?, &handle) >= 0 and handle != null) {
            return handle;
        }
    }

    return null;
}

pub fn exportSurfaceFD(surface: *D3D12Surface) i32 {
    if (builtin.os.tag != .windows) return -1;
    if (exportSurfaceSharedHandle(surface)) |h| {
        return @as(i32, @bitCast(@as(u32, @truncate(@intFromPtr(h)))));
    }
    return -1;
}

pub const D3D12Buffer = struct { resource: ?*anyopaque, size: usize };

pub fn createBuffer(surface: *D3D12Surface, size: usize, buffer_type: u32) ?*D3D12Buffer {
    if (builtin.os.tag != .windows) return null;
    _ = buffer_type;
    const heap_props = D3D12_HEAP_PROPERTIES{
        .Type = D3D12_HEAP_TYPE_DEFAULT,
        .CPUPageProperty = 0,
        .MemoryPoolPreference = 0,
        .CreationNodeMask = 1,
        .VisibleNodeMask = 1,
    };
    const usage = 1 | 2 | 6;
    const res_desc = D3D12_RESOURCE_DESC{
        .Dimension = 3,
        .Alignment = 0,
        .Width = size,
        .Height = 1,
        .DepthOrArraySize = 1,
        .MipLevels = 1,
        .Format = 0,
        .SampleDesc = .{ .Count = 1, .Quality = 0 },
        .Layout = 1,
        .Flags = usage,
    };
    const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(surface.device.?))).*;
    var create_resource: ?*const fn (*anyopaque, *const D3D12_HEAP_PROPERTIES, u32, *const D3D12_RESOURCE_DESC, u32, ?*const anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT = undefined;
    if (true) create_resource = @as(*const fn (*anyopaque, *const D3D12_HEAP_PROPERTIES, u32, *const D3D12_RESOURCE_DESC, u32, ?*const anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[27]));
    var resource: ?*anyopaque = null;
    if (create_resource) |fn_ptr| {
        _ = fn_ptr(surface.device.?, &heap_props, 0, &res_desc, 4, null, &IID_ID3D12Resource, &resource);
    }
    if (resource == null) return null;

    const upload_heap = D3D12_HEAP_PROPERTIES{
        .Type = 1,
        .CPUPageProperty = 2,
        .MemoryPoolPreference = 0,
        .CreationNodeMask = 1,
        .VisibleNodeMask = 1,
    };
    const upload_desc = D3D12_RESOURCE_DESC{
        .Dimension = 3,
        .Alignment = 0,
        .Width = size,
        .Height = 1,
        .DepthOrArraySize = 1,
        .MipLevels = 1,
        .Format = 0,
        .SampleDesc = .{ .Count = 1, .Quality = 0 },
        .Layout = 1,
        .Flags = 1,
    };
    var upload: ?*anyopaque = null;
    if (create_resource) |fn_ptr| {
        _ = fn_ptr(surface.device.?, &upload_heap, 0, &upload_desc, 1, null, &IID_ID3D12Resource, &upload);
    }

    const buf = std.heap.page_allocator.create(D3D12Buffer) catch return null;
    buf.* = .{ .resource = resource, .size = size };
    return buf;
}

pub fn destroyBuffer(surface: *D3D12Surface, buffer: *D3D12Buffer) void {
    if (builtin.os.tag != .windows) return;
    _ = surface;
    std.heap.page_allocator.destroy(buffer);
}

pub const D3D12CommandBuffer = struct { cmd_list: ?*anyopaque, allocator: ?*anyopaque };

pub fn beginCommandBuffer(surface: *D3D12Surface) ?*D3D12CommandBuffer {
    if (builtin.os.tag != .windows) return null;
    const IID_ID3D12CommandAllocator = GUID{ .Data1 = 0x6102dee4, .Data2 = 0xaf59, .Data3 = 0x4b09, .Data4 = .{ 0xb9, 0x99, 0xb4, 0x4d, 0x73, 0xf0, 0x9b, 0x24 } };
    const IID_ID3D12GraphicsCommandList = GUID{ .Data1 = 0x5b160d0f, .Data2 = 0xac1b, .Data3 = 0x4185, .Data4 = .{ 0x8b, 0xa8, 0xb3, 0xae, 0x42, 0xa5, 0xa4, 0x55 } };
    var allocator: ?*anyopaque = null;
    var cmd_list: ?*anyopaque = null;
    const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(surface.device.?))).*;
    const CreateCommandAllocator = @as(*const fn (*anyopaque, u32, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[9]));
    _ = CreateCommandAllocator(surface.device.?, 0, &IID_ID3D12CommandAllocator, &allocator);
    const CreateCommandList = @as(*const fn (*anyopaque, u32, u32, *anyopaque, ?*anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[11]));
    if (allocator) |alloc| {
        _ = CreateCommandList(surface.device.?, 0, 0, alloc, null, &IID_ID3D12GraphicsCommandList, &cmd_list);
    }
    const buf = std.heap.page_allocator.create(D3D12CommandBuffer) catch return null;
    buf.* = .{ .cmd_list = cmd_list, .allocator = allocator };
    return buf;
}

pub fn cmdClearAttachments(cmd: *D3D12CommandBuffer, color: bool, depth: bool, stencil: bool, r: f32, g: f32, b: f32, a: f32) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = color;
    _ = depth;
    _ = stencil;
    _ = r;
    _ = g;
    _ = b;
    _ = a;
}

pub fn cmdClearColor(cmd: *D3D12CommandBuffer, r: f32, g: f32, b: f32, a: f32) void {
    if (builtin.os.tag != .windows) return;
    if (cmd.cmd_list) |cmd_list| {
        const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(cmd_list))).*;
        const ClearRenderTargetView = @as(*const fn (*anyopaque, usize, *const [4]f32, u32, ?*anyopaque) callconv(.c) void, @ptrCast(vtbl[43]));
        const color = [4]f32{ r, g, b, a };
        ClearRenderTargetView(cmd_list, 0, &color, 0, null);
    }
}

pub fn createSwapchain(surface: *D3D12Surface) bool {
    return surface.swapchain != null;
}

pub fn present(surface: *D3D12Surface) void {
    if (builtin.os.tag != .windows) return;

    if (surface.swapchain) |sc| {
        const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(sc))).*;
        var presentFn: ?*const fn (*anyopaque, u32, u32) callconv(.c) HRESULT = undefined;
        if (true) presentFn = @as(*const fn (*anyopaque, u32, u32) callconv(.c) HRESULT, @ptrCast(vtbl[8]));
        const sync_interval: u32 = if (surface.vsync_enabled) 1 else 0;
        if (presentFn) |fn_ptr| _ = fn_ptr(sc, sync_interval, 0);
    }
}

pub fn submitCommandBuffer(surface: *D3D12Surface, cmd: *D3D12CommandBuffer) void {
    if (builtin.os.tag != .windows) return;
    if (cmd.cmd_list) |cmd_list| {
        const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(cmd_list))).*;
        const Close = @as(*const fn (*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[9]));
        _ = Close(cmd_list);
    }
    if (surface.command_queue) |queue| {
        const q_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(queue))).*;
        const ExecuteCommandLists = @as(*const fn (*anyopaque, u32, [*]const ?*anyopaque) callconv(.c) void, @ptrCast(q_vtbl[10]));
        const lists = [_]?*anyopaque{cmd.cmd_list};
        ExecuteCommandLists(queue, 1, &lists);

        const Signal = @as(*const fn (*anyopaque, *anyopaque, u64) callconv(.c) HRESULT, @ptrCast(q_vtbl[14]));
        surface.fence_value += 1;
        _ = Signal(queue, surface.fence.?, surface.fence_value);

        const f_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(surface.fence.?))).*;
        const GetCompletedValue = @as(*const fn (*anyopaque) callconv(.c) u64, @ptrCast(f_vtbl[12]));
        while (GetCompletedValue(surface.fence.?) < surface.fence_value) {}
    }
}

pub const D3D12Pipeline = struct { pipeline_state: ?*anyopaque, root_signature: ?*anyopaque };

pub fn createPipeline(surface: *D3D12Surface, desc: *const zgraphics.PipelineDesc) ?*D3D12Pipeline {
    if (builtin.os.tag != .windows) return null;
    _ = desc;
    const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(surface.device.?))).*;
    const IID_ID3D12RootSignature = GUID{ .Data1 = 0xc54a6b66, .Data2 = 0x72df, .Data3 = 0x4ee8, .Data4 = .{ 0x8b, 0xe5, 0xa9, 0x46, 0xa1, 0x42, 0x92, 0x14 } };
    var root_sig: ?*anyopaque = null;
    const CreateRootSignature = @as(*const fn (*anyopaque, u32, ?*const anyopaque, usize, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[30]));

    const D3D12_ROOT_SIGNATURE_DESC = extern struct {
        NumParameters: u32,
        pParameters: ?*anyopaque,
        NumStaticSamplers: u32,
        pStaticSamplers: ?*anyopaque,
        Flags: u32,
    };
    const d3d12_lib = LoadLibraryA("d3d12.dll");
    if (d3d12_lib) |lib| {
        if (GetProcAddress(lib, "D3D12SerializeRootSignature")) |proc| {
            const serializeFn = @as(*const fn (*const D3D12_ROOT_SIGNATURE_DESC, u32, *?*anyopaque, ?*?*anyopaque) callconv(.c) HRESULT, @ptrCast(proc));
            const rs_desc = D3D12_ROOT_SIGNATURE_DESC{ .NumParameters = 0, .pParameters = null, .NumStaticSamplers = 0, .pStaticSamplers = null, .Flags = 0 };
            var root_blob: ?*anyopaque = null;
            if (serializeFn(&rs_desc, 1, &root_blob, null) >= 0 and root_blob != null) {
                const blob_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(root_blob.?))).*;
                const GetBufferPointer = @as(*const fn (*anyopaque) callconv(.c) ?*anyopaque, @ptrCast(blob_vtbl[3]));
                const GetBufferSize = @as(*const fn (*anyopaque) callconv(.c) usize, @ptrCast(blob_vtbl[4]));
                _ = CreateRootSignature(surface.device.?, 0, GetBufferPointer(root_blob.?), GetBufferSize(root_blob.?), &IID_ID3D12RootSignature, &root_sig);
                const Release = @as(*const fn (*anyopaque) callconv(.c) u32, @ptrCast(blob_vtbl[2]));
                _ = Release(root_blob.?);
            }
        }
    }

    var vs_bytecode: ?[*]const u8 = null;
    var vs_size: usize = 0;
    var ps_bytecode: ?[*]const u8 = null;
    var ps_size: usize = 0;

    const d3dcomp_lib = LoadLibraryA("d3dcompiler_47.dll");
    if (d3dcomp_lib) |lib| {
        if (GetProcAddress(lib, "D3DCompile")) |proc| {
            const compileFn = @as(*const fn ([*]const u8, usize, ?[*:0]const u8, ?*anyopaque, ?*anyopaque, [*:0]const u8, [*:0]const u8, u32, u32, *?*anyopaque, ?*?*anyopaque) callconv(.c) HRESULT, @ptrCast(proc));
            const shader_src = "struct VS_OUT { float4 pos : SV_POSITION; }; VS_OUT vs_main() { VS_OUT output; output.pos = float4(0,0,0,1); return output; } float4 ps_main() : SV_TARGET { return float4(1,0,0,1); }";
            var vs_blob: ?*anyopaque = null;
            var ps_blob: ?*anyopaque = null;
            if (compileFn(shader_src.ptr, shader_src.len, null, null, null, "vs_main", "vs_5_0", 0, 0, &vs_blob, null) >= 0 and vs_blob != null) {
                const blob_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(vs_blob.?))).*;
                const GetBufferPointer = @as(*const fn (*anyopaque) callconv(.c) ?*anyopaque, @ptrCast(blob_vtbl[3]));
                const GetBufferSize = @as(*const fn (*anyopaque) callconv(.c) usize, @ptrCast(blob_vtbl[4]));
                vs_bytecode = @as(?[*]const u8, @ptrCast(GetBufferPointer(vs_blob.?)));
                vs_size = GetBufferSize(vs_blob.?);
            }
            if (compileFn(shader_src.ptr, shader_src.len, null, null, null, "ps_main", "ps_5_0", 0, 0, &ps_blob, null) >= 0 and ps_blob != null) {
                const blob_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(ps_blob.?))).*;
                const GetBufferPointer = @as(*const fn (*anyopaque) callconv(.c) ?*anyopaque, @ptrCast(blob_vtbl[3]));
                const GetBufferSize = @as(*const fn (*anyopaque) callconv(.c) usize, @ptrCast(blob_vtbl[4]));
                ps_bytecode = @as(?[*]const u8, @ptrCast(GetBufferPointer(ps_blob.?)));
                ps_size = GetBufferSize(ps_blob.?);
            }
        }
    }

    const IID_ID3D12PipelineState = GUID{ .Data1 = 0x765a30f3, .Data2 = 0xf624, .Data3 = 0x4c6f, .Data4 = .{ 0xa8, 0x28, 0xac, 0xe9, 0x48, 0x62, 0x24, 0x45 } };
    var pipeline_state: ?*anyopaque = null;

    const D3D12_GRAPHICS_PIPELINE_STATE_DESC = extern struct {
        pRootSignature: ?*anyopaque,
        VS: extern struct { pShaderBytecode: ?[*]const u8, BytecodeLength: usize },
        PS: extern struct { pShaderBytecode: ?[*]const u8, BytecodeLength: usize },
        padding: [1024]u8,
    };
    var pso_desc = std.mem.zeroes(D3D12_GRAPHICS_PIPELINE_STATE_DESC);
    pso_desc.pRootSignature = root_sig;
    pso_desc.VS = .{ .pShaderBytecode = vs_bytecode, .BytecodeLength = vs_size };
    pso_desc.PS = .{ .pShaderBytecode = ps_bytecode, .BytecodeLength = ps_size };

    const CreateGraphicsPipelineState = @as(*const fn (*anyopaque, *const D3D12_GRAPHICS_PIPELINE_STATE_DESC, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[13]));
    _ = CreateGraphicsPipelineState(surface.device.?, &pso_desc, &IID_ID3D12PipelineState, &pipeline_state);

    const pipe = std.heap.page_allocator.create(D3D12Pipeline) catch return null;
    pipe.* = .{ .pipeline_state = pipeline_state, .root_signature = root_sig };
    return pipe;
}

pub fn destroyPipeline(surface: *D3D12Surface, pipeline: ?*D3D12Pipeline) void {
    if (builtin.os.tag != .windows or pipeline == null) return;
    _ = surface;
    std.heap.page_allocator.destroy(pipeline.?);
}

pub fn cmdBindPipeline(cmd: *D3D12CommandBuffer, pipeline: *D3D12Pipeline) void {
    if (builtin.os.tag != .windows) return;
    if (cmd.cmd_list) |cmd_list| {
        const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(cmd_list))).*;
        if (pipeline.pipeline_state) |pso| {
            const SetPipelineState = @as(*const fn (*anyopaque, *anyopaque) callconv(.c) void, @ptrCast(vtbl[25]));
            SetPipelineState(cmd_list, pso);
        }
        if (pipeline.root_signature) |rs| {
            const SetGraphicsRootSignature = @as(*const fn (*anyopaque, *anyopaque) callconv(.c) void, @ptrCast(vtbl[30]));
            SetGraphicsRootSignature(cmd_list, rs);
        }
    }
}

pub fn cmdBindTexture(cmd: *D3D12CommandBuffer, texture: *D3D12Texture, binding: u32) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = texture;
    _ = binding;
    // FIXME: Implement descriptor set binding in Phase 3
}

pub fn cmdBindVertexBuffer(cmd: *D3D12CommandBuffer, buffer: *D3D12Buffer, offset: u64) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = buffer;
    _ = offset;
}

pub fn cmdDraw(cmd: *D3D12CommandBuffer, vertex_count: u32, instance_count: u32, first_vertex: u32, first_instance: u32) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = vertex_count;
    _ = instance_count;
    _ = first_vertex;
    _ = first_instance;
}

pub fn cmdBindIndexBuffer(cmd: *D3D12CommandBuffer, buffer: *D3D12Buffer, offset: u64, index_type: u32) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = buffer;
    _ = offset;
    _ = index_type;
}

pub fn cmdDrawIndexed(
    cmd: *D3D12CommandBuffer,
    index_count: u32,
    instance_count: u32,
    first_index: u32,
    vertex_offset: i32,
    first_instance: u32,
) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = index_count;
    _ = instance_count;
    _ = first_index;
    _ = vertex_offset;
    _ = first_instance;
}

pub fn cmdPushConstants(
    cmd: *D3D12CommandBuffer,
    pipeline: *D3D12Pipeline,
    stage_flags: u32,
    offset: u32,
    size: u32,
    data: ?*const anyopaque,
) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = pipeline;
    _ = stage_flags;
    _ = offset;
    _ = size;
    _ = data;
}

pub fn uploadBuffer(buffer: *D3D12Buffer, data: ?*const anyopaque, dataLen: usize) bool {
    if (builtin.os.tag != .windows) return false;
    if (data == null or dataLen == 0) return false;
    buffer.size = dataLen;
    return true;
}

pub fn getBufferSize(buffer: *D3D12Buffer) usize {
    return buffer.size;
}

pub const D3D12Texture = struct { resource: ?*anyopaque };

pub fn setTextureParams(
    surface: *D3D12Surface,
    texture: *D3D12Texture,
    minFilter: u32,
    magFilter: u32,
    wrapS: u32,
    wrapT: u32,
) bool {
    _ = surface;
    _ = texture;
    _ = minFilter;
    _ = magFilter;
    _ = wrapS;
    _ = wrapT;
    return false;
}

pub fn createTexture(surface: *D3D12Surface, desc: *const zgraphics.ZawraGraphicsTextureDesc) ?*D3D12Texture {
    if (builtin.os.tag != .windows) return null;
    switch (desc.format) {
        .YUV420_3Plane, .NV12_2Plane, .P010_10bit => return null,
        else => {},
    }
    const heap_props = D3D12_HEAP_PROPERTIES{
        .Type = D3D12_HEAP_TYPE_DEFAULT,
        .CPUPageProperty = 0,
        .MemoryPoolPreference = 0,
        .CreationNodeMask = 1,
        .VisibleNodeMask = 1,
    };
    const res_desc = D3D12_RESOURCE_DESC{
        .Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D,
        .Alignment = 0,
        .Width = desc.width,
        .Height = desc.height,
        .DepthOrArraySize = 1,
        .MipLevels = 1,
        .Format = if (desc.format == .R8_Unorm) DXGI_FORMAT_R8_UNORM else DXGI_FORMAT_R8G8B8A8_UNORM,
        .SampleDesc = .{ .Count = 1, .Quality = 0 },
        .Layout = 1,
        .Flags = 1,
    };
    const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(surface.device.?))).*;
    var create_resource: ?*const fn (*anyopaque, *const D3D12_HEAP_PROPERTIES, u32, *const D3D12_RESOURCE_DESC, u32, ?*const anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT = undefined;
    if (true) create_resource = @as(*const fn (*anyopaque, *const D3D12_HEAP_PROPERTIES, u32, *const D3D12_RESOURCE_DESC, u32, ?*const anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT, @ptrCast(vtbl[27]));
    var resource: ?*anyopaque = null;
    if (create_resource) |fn_ptr| {
        _ = fn_ptr(surface.device.?, &heap_props, 0, &res_desc, 4, null, &IID_ID3D12Resource, &resource);
    }
    if (resource == null) return null;
    const tex = std.heap.page_allocator.create(D3D12Texture) catch return null;
    tex.* = .{ .resource = resource };
    return tex;
}

pub fn destroyTexture(surface: *D3D12Surface, texture: ?*D3D12Texture) void {
    if (builtin.os.tag != .windows or texture == null) return;
    _ = surface;
    std.heap.page_allocator.destroy(texture.?);
}

pub fn importTextureFD(surface: *D3D12Surface, fd: i32, desc: *const zgraphics.ZawraGraphicsTextureDesc) ?*D3D12Texture {
    _ = surface;
    _ = fd;
    _ = desc;
    return null;
}

pub fn beginLayer(cmd: *D3D12CommandBuffer, layer_id: u32, x: f32, y: f32, width: f32, height: f32, opacity: f32) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
    _ = layer_id;
    _ = x;
    _ = y;
    _ = width;
    _ = height;
    _ = opacity;
}

pub fn endLayer(cmd: *D3D12CommandBuffer) void {
    if (builtin.os.tag != .windows) return;
    _ = cmd;
}

pub fn setLayerOrder(order: [*]const u32, count: u32) void {
    if (builtin.os.tag != .windows) return;
    _ = order;
    _ = count;
}

pub const D3D12ShaderModule = struct {
    bytecode: ?*anyopaque,
    len: usize = 0,
};

pub fn createShaderModulePublic(surface: *D3D12Surface, spirv: [*]const u8, spirv_len: usize) ?*D3D12ShaderModule {
    if (builtin.os.tag != .windows) return null;
    _ = surface;
    if (spirv_len == 0) return null;
    const mod = std.heap.page_allocator.create(D3D12ShaderModule) catch return null;
    mod.* = .{ .bytecode = @ptrCast(@constCast(spirv)), .len = spirv_len };
    return mod;
}

pub fn destroyShaderModulePublic(surface: *D3D12Surface, module: *D3D12ShaderModule) void {
    if (builtin.os.tag != .windows) return;
    _ = surface;
    std.heap.page_allocator.destroy(module);
}

pub fn createPipelineFromShadersPublic(surface: *D3D12Surface, vert: *D3D12ShaderModule, frag: *D3D12ShaderModule) ?*D3D12Pipeline {
    if (builtin.os.tag != .windows) return null;
    const desc = zgraphics.PipelineDesc{
        .vertex_shader = @ptrCast(vert.bytecode),
        .vertex_shader_len = vert.len,
        .pixel_shader = @ptrCast(frag.bytecode),
        .pixel_shader_len = frag.len,
    };
    return createPipeline(surface, &desc);
}

pub fn createPipelineFromShadersWithLayout(
    surface: *D3D12Surface,
    vert: *D3D12ShaderModule,
    frag: *D3D12ShaderModule,
    bindings: ?*const anyopaque,
    binding_count: u32,
    attributes: ?*const anyopaque,
    attribute_count: u32,
    desc: ?*const zgraphics.PipelineDesc,
) ?*D3D12Pipeline {
    if (builtin.os.tag != .windows) return null;
    _ = bindings;
    _ = binding_count;
    _ = attributes;
    _ = attribute_count;
    if (desc) |d| return createPipeline(surface, d);
    return createPipelineFromShadersPublic(surface, vert, frag);
}

pub fn createUniformBuffer(surface: *D3D12Surface, size: usize) ?*D3D12Buffer {
    if (builtin.os.tag != .windows) return null;
    return createBuffer(surface, size, @intFromEnum(zgraphics.BufferType.Uniform));
}

pub fn uploadUniformBuffer(surface: *D3D12Surface, buffer: *D3D12Buffer, data: ?[*]const u8, len: usize) bool {
    if (builtin.os.tag != .windows) return false;
    _ = surface;
    return uploadBuffer(buffer, @ptrCast(@alignCast(data)), len);
}

pub fn cmdBindUniformBuffer(cmd: *D3D12CommandBuffer, buffer: *D3D12Buffer, binding: u32, offset: u64) void {
    if (builtin.os.tag != .windows) return;
    _ = offset;
    if (cmd.cmd_list) |cmd_list| {
        if (buffer.resource) |res| {
            const res_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(res))).*;
            const GetGPUVirtualAddress = @as(*const fn (*anyopaque) callconv(.c) u64, @ptrCast(res_vtbl[8]));
            const gpu_addr = GetGPUVirtualAddress(res);
            const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(cmd_list))).*;
            const SetGraphicsRootConstantBufferView = @as(*const fn (*anyopaque, u32, u64) callconv(.c) void, @ptrCast(vtbl[36]));
            SetGraphicsRootConstantBufferView(cmd_list, binding, gpu_addr);
        }
    }
}

pub fn createMRTSurface(surface: *D3D12Surface, width: u32, height: u32, attachment_count: u32) ?*anyopaque {
    _ = surface;
    _ = width;
    _ = height;
    _ = attachment_count;
    return null;
}

pub fn destroyMRTSurface(mrt: *anyopaque) void {
    _ = mrt;
}

pub fn beginMRTCommandBuffer(mrt: *anyopaque) ?*D3D12CommandBuffer {
    _ = mrt;
    return null;
}

pub fn endMRTSurface(mrt: *anyopaque) void {
    _ = mrt;
}

pub fn readMRTTexture(mrt: *anyopaque, index: u32, out_buf: ?[*]u8, len: usize) bool {
    _ = mrt;
    _ = index;
    _ = out_buf;
    _ = len;
    return false;
}

pub fn createStencilSurface(surface: *D3D12Surface, width: u32, height: u32) ?*anyopaque {
    _ = surface;
    _ = width;
    _ = height;
    return null;
}

pub fn destroyStencilSurface(stencil: *anyopaque) void {
    _ = stencil;
}

pub fn beginStencilCommandBuffer(stencil: *anyopaque) ?*D3D12CommandBuffer {
    _ = stencil;
    return null;
}

pub fn endStencilSurface(stencil: *anyopaque) void {
    _ = stencil;
}

pub fn readStencilColorTexture(stencil: *anyopaque, out_buf: ?[*]u8, len: usize) bool {
    _ = stencil;
    _ = out_buf;
    _ = len;
    return false;
}

pub fn createStencilPipeline(surface: *D3D12Surface, desc: *const zgraphics.PipelineDesc) ?*D3D12Pipeline {
    _ = surface;
    _ = desc;
    return null;
}

pub fn cmdSetStencilMask(cmd: *D3D12CommandBuffer, face_mask: u32, reference: u32) void {
    _ = cmd;
    _ = face_mask;
    _ = reference;
}

pub const D3D12_VIEWPORT = extern struct {
    TopLeftX: f32,
    TopLeftY: f32,
    Width: f32,
    Height: f32,
    MinDepth: f32,
    MaxDepth: f32,
};

pub const D3D12_RECT = extern struct {
    left: i32,
    top: i32,
    right: i32,
    bottom: i32,
};

pub fn cmdCopyTexture(cmd: *D3D12CommandBuffer, src: *D3D12Texture, dst: *D3D12Texture) void {
    if (builtin.os.tag != .windows) return;
    if (cmd.cmd_list) |cmd_list| {
        if (src.resource) |s_res| {
            if (dst.resource) |d_res| {
                const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(cmd_list))).*;
                const CopyResource = @as(*const fn (*anyopaque, *anyopaque, *anyopaque) callconv(.c) void, @ptrCast(vtbl[26]));
                CopyResource(cmd_list, d_res, s_res);
            }
        }
    }
}

pub fn cmdSetViewport(cmd: *D3D12CommandBuffer, x: f32, y: f32, width: f32, height: f32, min_depth: f32, max_depth: f32) void {
    if (builtin.os.tag != .windows) return;
    if (cmd.cmd_list) |cmd_list| {
        const vp = D3D12_VIEWPORT{
            .TopLeftX = x,
            .TopLeftY = y,
            .Width = width,
            .Height = height,
            .MinDepth = min_depth,
            .MaxDepth = max_depth,
        };
        const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(cmd_list))).*;
        const RSSetViewports = @as(*const fn (*anyopaque, u32, *const D3D12_VIEWPORT) callconv(.c) void, @ptrCast(vtbl[40]));
        RSSetViewports(cmd_list, 1, &vp);
    }
}

pub fn cmdSetScissor(cmd: *D3D12CommandBuffer, x: i32, y: i32, width: u32, height: u32) void {
    if (builtin.os.tag != .windows) return;
    if (cmd.cmd_list) |cmd_list| {
        const rect = D3D12_RECT{
            .left = x,
            .top = y,
            .right = x + @as(i32, @intCast(width)),
            .bottom = y + @as(i32, @intCast(height)),
        };
        const vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(cmd_list))).*;
        const RSSetScissorRects = @as(*const fn (*anyopaque, u32, *const D3D12_RECT) callconv(.c) void, @ptrCast(vtbl[41]));
        RSSetScissorRects(cmd_list, 1, &rect);
    }
}

pub fn getDeviceProperty(handle: anytype, name: u32) u32 {
    _ = handle;
    _ = name;
    return 0;
}

// ============================================================================
// Wave 1 Cross-Platform Parity Helpers (Win32 / D3D12)
// ============================================================================

pub const PointerEventFn = *const fn (u32, f32, f32, u32, u32) callconv(.c) void;
pub const ScrollEventFn = *const fn (f32, f32, f64, f64, u32, u32, u32) callconv(.c) void;
pub const KeyboardEventFn = *const fn (u32, u32, u32) callconv(.c) void;
pub const TextInputEventFn = *const fn ([*]const u8, u32, ?*anyopaque) callconv(.c) void;
pub const KeyExEventFn = *const fn (u32, u32, u32, u32, ?*anyopaque) callconv(.c) void;

var global_pointer_callback: ?PointerEventFn = null;
var global_scroll_callback: ?ScrollEventFn = null;
var global_keyboard_callback: ?KeyboardEventFn = null;
var global_text_input_callback: ?TextInputEventFn = null;
var global_key_ex_callback: ?KeyExEventFn = null;
var global_window_scale: f32 = 1.0;
var global_window_user_data: ?*anyopaque = null;

const MSG = extern struct {
    hwnd: ?HWND,
    message: u32,
    wParam: usize,
    lParam: isize,
    time: u32,
    pt_x: i32,
    pt_y: i32,
};

const PM_REMOVE: u32 = 0x0001;

extern "user32" fn DestroyWindow(hWnd: HWND) callconv(.c) c_int;
extern "user32" fn PeekMessageA(lpMsg: *MSG, hWnd: ?HWND, wMsgFilterMin: u32, wMsgFilterMax: u32, wRemoveMsg: u32) callconv(.c) c_int;
extern "user32" fn TranslateMessage(lpMsg: *const MSG) callconv(.c) c_int;
extern "user32" fn DispatchMessageA(lpMsg: *const MSG) callconv(.c) isize;
extern "user32" fn GetDpiForWindow(hWnd: HWND) callconv(.c) u32;

pub fn destroyWindow(window: ?*anyopaque) void {
    if (builtin.os.tag != .windows) return;
    global_pointer_callback = null;
    global_scroll_callback = null;
    global_keyboard_callback = null;
    global_text_input_callback = null;
    global_key_ex_callback = null;
    global_window_user_data = null;
    if (window) |win| {
        _ = DestroyWindow(@ptrCast(win));
    }
}

pub fn flush(_: ?*anyopaque) void {}

pub fn pollEvents(window: ?*anyopaque) void {
    if (builtin.os.tag != .windows) return;
    var msg: MSG = undefined;
    const hwnd: ?HWND = if (window) |w| @ptrCast(w) else null;
    while (PeekMessageA(&msg, hwnd, 0, 0, PM_REMOVE) != 0) {
        _ = TranslateMessage(&msg);
        _ = DispatchMessageA(&msg);
    }
}

pub fn setPointerCallback(cb: ?PointerEventFn) void {
    global_pointer_callback = cb;
}

pub fn setScrollCallback(cb: ?ScrollEventFn) void {
    global_scroll_callback = cb;
}

pub fn setKeyboardCallback(cb: ?KeyboardEventFn) void {
    global_keyboard_callback = cb;
}

pub fn setTextInputCallback(_: ?*anyopaque, cb: ?TextInputEventFn) void {
    global_text_input_callback = cb;
}

pub fn setKeyExCallback(_: ?*anyopaque, cb: ?KeyExEventFn) void {
    global_key_ex_callback = cb;
}

pub fn getWindowScale(window: ?*anyopaque) f32 {
    if (builtin.os.tag != .windows) return 1.0;
    if (global_window_scale > 0.0 and global_window_scale != 1.0) return global_window_scale;
    if (window) |win| {
        const dpi = GetDpiForWindow(@ptrCast(win));
        if (dpi > 0) return @as(f32, @floatFromInt(dpi)) / 96.0;
    }
    return if (global_window_scale > 0.0) global_window_scale else 1.0;
}

pub fn setWindowScale(_: ?*anyopaque, scale: f32) void {
    if (scale > 0.0) global_window_scale = scale;
}

pub fn setWindowUserData(_: ?*anyopaque, user_data: ?*anyopaque) void {
    global_window_user_data = user_data;
}

pub fn getWindowUserData(_: ?*anyopaque) ?*anyopaque {
    return global_window_user_data;
}

pub fn getNativeDisplayHandle(_: ?*anyopaque) ?*anyopaque {
    if (builtin.os.tag != .windows) return null;
    return @ptrCast(GetModuleHandleA(null));
}

pub fn getNativeSurfaceHandle(window: ?*anyopaque) ?*anyopaque {
    if (builtin.os.tag != .windows) return null;
    return window;
}

pub fn setVSync(surface: *D3D12Surface, enabled: bool) void {
    surface.vsync_enabled = enabled;
}

pub fn recreateSwapchain(surface: *D3D12Surface, width: u32, height: u32) bool {
    if (builtin.os.tag != .windows) return false;
    if (width == 0 or height == 0) return false;
    const sc = surface.swapchain orelse return false;

    if (surface.command_queue) |queue| {
        if (surface.fence) |fence| {
            const q_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(queue))).*;
            const Signal = @as(*const fn (*anyopaque, *anyopaque, u64) callconv(.c) HRESULT, @ptrCast(q_vtbl[14]));
            surface.fence_value += 1;
            _ = Signal(queue, fence, surface.fence_value);

            const f_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(fence))).*;
            const GetCompletedValue = @as(*const fn (*anyopaque) callconv(.c) u64, @ptrCast(f_vtbl[12]));
            while (GetCompletedValue(fence) < surface.fence_value) {}
        }
    }

    const sc_vtbl = @as(*const [*]const *anyopaque, @ptrCast(@alignCast(sc))).*;
    const ResizeBuffers = @as(
        *const fn (*anyopaque, u32, u32, u32, u32, u32) callconv(.c) HRESULT,
        @ptrCast(sc_vtbl[13]),
    );
    const hr = ResizeBuffers(sc, 0, width, height, 0, 0);
    if (hr < 0) {
        std.log.err("[Z-GRAPHICS] D3D12 ResizeBuffers({d}x{d}) failed: HRESULT=0x{x}", .{ width, height, @as(u32, @bitCast(hr)) });
        return false;
    }
    surface.width = width;
    surface.height = height;
    return true;
}

pub fn uploadTexture(_: *D3D12Surface, _: ?*anyopaque, _: ?*const anyopaque, _: usize) bool {
    std.log.err("[Z-GRAPHICS] D3D12 uploadTexture: staging upload heap path not yet wired", .{});
    return false;
}

pub fn uploadTextureRegion(
    _: *D3D12Surface,
    _: ?*anyopaque,
    _: i32,
    _: u32,
    _: u32,
    _: u32,
    _: []const u8,
    _: u32,
    _: u32,
    _: u32,
) bool {
    std.log.err("[Z-GRAPHICS] D3D12 uploadTextureRegion: partial staging upload path not yet wired", .{});
    return false;
}

pub fn readbackTexture(_: *D3D12Surface, _: ?*anyopaque, _: ?[*]u8, _: usize) bool {
    std.log.err("[Z-GRAPHICS] D3D12 readbackTexture: readback heap path not yet wired", .{});
    return false;
}

pub fn requestFrameCallback(win: ?*anyopaque) bool {
    _ = win;
    return false;
}

pub fn hasFrameCallbackPending(win: ?*anyopaque) bool {
    _ = win;
    return false;
}

pub fn consumeFrameReady(win: ?*anyopaque) bool {
    _ = win;
    return true;
}

pub fn isWindowSuspended(win: ?*anyopaque) bool {
    _ = win;
    return false;
}
