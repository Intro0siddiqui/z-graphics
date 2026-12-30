const std = @import("std");
const zgraphics = @import("../lib.zig");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_types = @import("types.zig");
const waitFenceIfPending = mod_types.waitFenceIfPending;
const createOffscreenFramebuffer = mod_types.createOffscreenFramebuffer;
const createMainRenderPass = mod_types.createMainRenderPass;
const createCommandPoolBundle = mod_types.createCommandPoolBundle;
const VulkanSurface = mod_types.VulkanSurface;
const MAX_SWAPCHAIN_IMAGES = mod_types.MAX_SWAPCHAIN_IMAGES;
const MAX_YCBCR_CONFIGS = mod_types.MAX_YCBCR_CONFIGS;
const YcbcrKey = mod_types.YcbcrKey;
const YcbcrEntry = mod_types.YcbcrEntry;
const LayerPushConstants = mod_types.LayerPushConstants;
const destroyOffscreenImage = mod_types.destroyOffscreenImage;
const createMsaaTargets = mod_types.createMsaaTargets;
const getMaxMSAASamples = mod_types.getMaxMSAASamples;
const MsaaTargets = mod_types.MsaaTargets;
const destroyMsaaTargets = mod_types.destroyMsaaTargets;
const OffscreenImage = mod_types.OffscreenImage;
const platform = mod_types.platform;
const is_android = mod_types.is_android;
const createOffscreenImage = mod_types.createOffscreenImage;

const VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR: u32 = 0x00000001;

/// Picks a valid swapchain preTransform from surface capabilities.
/// Uses `caps.currentTransform` when supported (preserving Android
/// portrait/landscape orientation), falling back safely to
/// `VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR` if the driver reports an
/// unsupported or zero transform bit.
pub fn choosePreTransform(caps: c.VkSurfaceCapabilitiesKHR) u32 {
    if (caps.currentTransform != 0 and (caps.supportedTransforms & caps.currentTransform) != 0) {
        return caps.currentTransform;
    }
    if ((caps.supportedTransforms & VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR) != 0) {
        return VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR;
    }
    return if (caps.currentTransform != 0) caps.currentTransform else VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR;
}

pub const SurfaceFormatChoice = struct {
    format: c.VkFormat,
    color_space: u32,
};
/// Picks a usable format/color-space pair instead of blindly assuming
/// VK_FORMAT_B8G8R8A8_UNORM is present.
pub fn chooseSurfaceFormat(physical_device: c.VkPhysicalDevice, surface: c.VkSurfaceKHR) ?SurfaceFormatChoice {
    var count: u32 = 0;
    if (c.vkGetPhysicalDeviceSurfaceFormatsKHR(physical_device, surface, &count, null) != c.VK_SUCCESS) return null;
    if (count == 0) return null;

    const formats = std.heap.page_allocator.alloc(c.VkSurfaceFormatKHR, count) catch return null;
    defer std.heap.page_allocator.free(formats);

    var filled = count;
    if (c.vkGetPhysicalDeviceSurfaceFormatsKHR(physical_device, surface, &filled, formats.ptr) != c.VK_SUCCESS) return null;
    if (filled == 0) return null;

    // A lone VK_FORMAT_UNDEFINED entry means "any format is accepted".
    if (filled == 1 and formats[0].format == c.VK_FORMAT_UNDEFINED) {
        return .{ .format = c.VK_FORMAT_B8G8R8A8_UNORM, .color_space = c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR };
    }

    const preferred = [_]c.VkFormat{ c.VK_FORMAT_B8G8R8A8_UNORM, c.VK_FORMAT_R8G8B8A8_UNORM };
    for (preferred) |want| {
        for (formats[0..filled]) |entry| {
            if (entry.format == want and entry.colorSpace == c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) {
                return .{ .format = entry.format, .color_space = entry.colorSpace };
            }
        }
    }
    for (formats[0..filled]) |entry| {
        if (entry.format != c.VK_FORMAT_UNDEFINED and entry.colorSpace == c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) {
            return .{ .format = entry.format, .color_space = entry.colorSpace };
        }
    }
    return .{ .format = formats[0].format, .color_space = formats[0].colorSpace };
}

pub fn chooseCompositeAlpha(supported: u32) u32 {
    const candidates = [_]u32{
        c.VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
        c.VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR,
        c.VK_COMPOSITE_ALPHA_POST_MULTIPLIED_BIT_KHR,
        c.VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR,
    };
    for (candidates) |candidate| {
        if (supported & candidate != 0) return candidate;
    }
    return c.VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
}

/// Returns the image count to request, or null when the driver's minimum does
/// not fit into MAX_SWAPCHAIN_IMAGES.
pub fn chooseSwapchainImageCount(caps: c.VkSurfaceCapabilitiesKHR) ?u32 {
    const requested = @max(caps.minImageCount, 2);
    if (caps.maxImageCount != 0 and requested > caps.maxImageCount) return null;
    if (requested > MAX_SWAPCHAIN_IMAGES) return null;
    return requested;
}

/// Queries whether the driver can export/import an image with the given handle
/// type. Returns the VkExternalMemoryFeatureFlags, or null when the entry point
/// is unavailable (or on Android, where desktop DRM/dma-buf probing is skipped).
pub fn probeExternalImageExport(
    instance: c.VkInstance,
    physical_device: c.VkPhysicalDevice,
    handle_type: u32,
    tiling: u32,
    drm_modifier: ?u64,
) ?u32 {
    if (is_android) return null;
    const pfn = @as(?c.PFN_vkGetPhysicalDeviceExternalImageFormatPropertiesKHR, @ptrCast(@alignCast(c.vkGetInstanceProcAddr(instance, "vkGetPhysicalDeviceExternalImageFormatPropertiesKHR")))) orelse
        @as(?c.PFN_vkGetPhysicalDeviceExternalImageFormatPropertiesKHR, @ptrCast(@alignCast(c.vkGetInstanceProcAddr(instance, "vkGetPhysicalDeviceExternalImageFormatProperties"))));
    if (pfn == null) return null;

    var modifier_info = std.mem.zeroInit(c.VkPhysicalDeviceImageDrmFormatModifierInfoEXT, .{
        .drmFormatModifier = drm_modifier orelse c.DRM_FORMAT_MOD_LINEAR,
        .sharingMode = 0, // VK_SHARING_MODE_EXCLUSIVE
    });
    const image_info = std.mem.zeroInit(c.VkPhysicalDeviceImageFormatInfo2, .{
        .pNext = if (drm_modifier != null) @as(?*const anyopaque, @ptrCast(&modifier_info)) else null,
        .format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .tiling = tiling,
        .usage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT,
    });
    const external_info = std.mem.zeroInit(c.VkPhysicalDeviceExternalImageFormatInfo, .{ .handleType = handle_type });
    var props = std.mem.zeroInit(c.VkExternalImageFormatProperties, .{});
    if (pfn.?(physical_device, &image_info, &external_info, &props) != c.VK_SUCCESS) return null;
    return props.externalMemoryProperties.externalMemoryFeatures;
}

pub fn getDeviceProperty(handle: *VulkanSurface, name: u32) u32 {
    if (name == 0) { // MAX_TEXTURE_SIZE
        var props: c.VkPhysicalDeviceProperties = std.mem.zeroes(c.VkPhysicalDeviceProperties);
        c.vkGetPhysicalDeviceProperties(handle.physical_device, &props);
        return props.limits.maxImageDimension2D;
    }
    if (name == 1) return 1; // NPOT_SUPPORT
    if (name == 2) return 1; // UNPACK_SUBIMAGE_SUPPORT
    return 0;
}

pub fn getVulkanContext(surface: *VulkanSurface, out_ctx: *zgraphics.ZawraVulkanContext) bool {
    out_ctx.* = .{};
    if (surface.instance == null or surface.physical_device == null or surface.device == null or surface.graphics_queue == null) {
        std.debug.print(
            "[Z-GRAPHICS] getVulkanContext: incomplete Vulkan handles (instance={any}, physical_device={any}, device={any}, queue={any})\n",
            .{ surface.instance, surface.physical_device, surface.device, surface.graphics_queue },
        );
        return false;
    }
    out_ctx.* = .{
        .instance = surface.instance,
        .physical_device = surface.physical_device,
        .device = surface.device,
        .queue = surface.graphics_queue,
        .graphics_queue_family = surface.graphics_queue_family,
        .api_version = surface.api_version,
        .get_instance_proc_addr = @ptrCast(&c.vkGetInstanceProcAddr),
        .get_device_proc_addr = @ptrCast(&c.vkGetDeviceProcAddr),
    };
    return true;
}

pub fn createSurface(window: ?*anyopaque, width: u32, height: u32) ?*VulkanSurface {
    // A zero extent can never produce a valid image/swapchain. The windowed
    // path below clamps against the surface capabilities, but the headless
    // (window == null) path skips that clamping and would otherwise pass a
    // zero extent straight to vkCreateImage. Fail before any Vulkan call.
    if (width == 0 or height == 0) {
        std.debug.print("[Z-GRAPHICS] createSurface: refusing zero extent {}x{}\n", .{ width, height });
        return null;
    }
    if (builtin.os.tag != .linux) return null;
    return blk: {
        const instance_extension_sets = if (is_android)
            [_][]const [*:0]const u8{
                // Preferred: Android surface + headless
                &.{ "VK_KHR_surface", "VK_KHR_android_surface", "VK_EXT_headless_surface" },
                // Standard Android surface
                &.{ "VK_KHR_surface", "VK_KHR_android_surface" },
                // Bare surface
                &.{"VK_KHR_surface"},
            }
        else
            [_][]const [*:0]const u8{
                // Preferred: Wayland + headless + external memory + properties2
                &.{ "VK_KHR_surface", "VK_KHR_wayland_surface", "VK_EXT_headless_surface", "VK_KHR_external_memory_capabilities", "VK_KHR_get_physical_device_properties2" },
                // Wayland + headless + external memory (Vulkan 1.1+ core properties2)
                &.{ "VK_KHR_surface", "VK_KHR_wayland_surface", "VK_EXT_headless_surface", "VK_KHR_external_memory_capabilities" },
                // Headless + external memory + properties2
                &.{ "VK_KHR_surface", "VK_EXT_headless_surface", "VK_KHR_external_memory_capabilities", "VK_KHR_get_physical_device_properties2" },
                // Headless + external memory
                &.{ "VK_KHR_surface", "VK_EXT_headless_surface", "VK_KHR_external_memory_capabilities" },
                // Minimal headless
                &.{ "VK_KHR_surface", "VK_EXT_headless_surface" },
                // Bare surface
                &.{"VK_KHR_surface"},
            };

        const api_versions = [_]u32{ c.VK_MAKE_VERSION(1, 1, 0), c.VK_API_VERSION_1_0 };
        var instance: c.VkInstance = null;
        var selected_api_version: u32 = 0;
        outer: for (api_versions) |api_ver| {
            const app_info = std.mem.zeroInit(c.VkApplicationInfo, .{
                .sType = c.VK_STRUCTURE_TYPE_APPLICATION_INFO,
                .pApplicationName = "Zawra",
                .applicationVersion = c.VK_MAKE_VERSION(1, 0, 0),
                .pEngineName = "Zawra",
                .engineVersion = c.VK_MAKE_VERSION(1, 0, 0),
                .apiVersion = api_ver,
            });
            for (instance_extension_sets) |extension_set| {
                const create_info = c.VkInstanceCreateInfo{
                    .sType = c.VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
                    .pNext = null,
                    .flags = 0,
                    .pApplicationInfo = &app_info,
                    .enabledLayerCount = 0,
                    .ppEnabledLayerNames = null,
                    .enabledExtensionCount = @intCast(extension_set.len),
                    .ppEnabledExtensionNames = @ptrCast(extension_set.ptr),
                };
                if (c.vkCreateInstance(&create_info, null, &instance) == c.VK_SUCCESS) {
                    selected_api_version = api_ver;
                    if (api_ver == c.VK_API_VERSION_1_0) {
                        std.debug.print("[Z-GRAPHICS] createSurface: Vulkan 1.1 instance creation failed; fell back to Vulkan 1.0\n", .{});
                    }
                    break :outer;
                }
            }
        }
        if (instance == null) break :blk null;

        var device_count: u32 = 0;
        _ = c.vkEnumeratePhysicalDevices(instance, &device_count, null);
        if (device_count == 0) {
            c.vkDestroyInstance(instance, null);
            break :blk null;
        }

        const devices = std.heap.page_allocator.alloc(c.VkPhysicalDevice, device_count) catch {
            c.vkDestroyInstance(instance, null);
            break :blk null;
        };
        defer std.heap.page_allocator.free(devices);
        _ = c.vkEnumeratePhysicalDevices(instance, &device_count, devices.ptr);
        const physical_device = devices[0];

        const max_msaa = getMaxMSAASamples(physical_device);
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createSurface: max MSAA samples={}\n", .{max_msaa});

        var queue_family_count: u32 = 0;
        c.vkGetPhysicalDeviceQueueFamilyProperties(physical_device, &queue_family_count, null);
        const queue_families = std.heap.page_allocator.alloc(c.VkQueueFamilyProperties, queue_family_count) catch {
            c.vkDestroyInstance(instance, null);
            break :blk null;
        };
        defer std.heap.page_allocator.free(queue_families);
        c.vkGetPhysicalDeviceQueueFamilyProperties(physical_device, &queue_family_count, queue_families.ptr);

        var graphics_family: ?u32 = null;
        for (queue_families, 0..) |family, i| {
            if ((family.queueFlags & c.VK_QUEUE_GRAPHICS_BIT) != 0) {
                graphics_family = @intCast(i);
                break;
            }
        }
        if (graphics_family == null) {
            c.vkDestroyInstance(instance, null);
            break :blk null;
        }

        const queue_priority: f32 = 1.0;
        const queue_create_info = std.mem.zeroInit(c.VkDeviceQueueCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
            .queueFamilyIndex = graphics_family.?,
            .queueCount = 1,
            .pQueuePriorities = &queue_priority,
        });

        var supported_features = std.mem.zeroInit(c.VkPhysicalDeviceFeatures, .{});
        c.vkGetPhysicalDeviceFeatures(physical_device, &supported_features);
        var device_features = std.mem.zeroInit(c.VkPhysicalDeviceFeatures, .{});
        const sample_rate_shading_enabled = supported_features.sampleRateShading != 0;
        if (sample_rate_shading_enabled) device_features.sampleRateShading = 1;
        var ycbcr_features = c.VkPhysicalDeviceSamplerYcbcrConversionFeatures{
            .samplerYcbcrConversion = 1,
        };
        const device_extensions = [_][*:0]const u8{
            "VK_KHR_external_memory",
            "VK_KHR_external_memory_fd",
            "VK_EXT_external_memory_dma_buf",
            "VK_KHR_external_fence",
            "VK_KHR_external_fence_fd",
            "VK_KHR_image_format_list",
            "VK_EXT_image_drm_format_modifier",
            "VK_KHR_swapchain",
            "VK_KHR_sampler_ycbcr_conversion",
        };

        const device_create_info = c.VkDeviceCreateInfo{
            .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
            .pNext = &ycbcr_features,
            .flags = 0,
            .queueCreateInfoCount = 1,
            .pQueueCreateInfos = @as([*]const c.VkDeviceQueueCreateInfo, @ptrCast(&queue_create_info)),
            .enabledLayerCount = 0,
            .ppEnabledLayerNames = null,
            .enabledExtensionCount = device_extensions.len,
            .ppEnabledExtensionNames = @ptrCast(&device_extensions),
            .pEnabledFeatures = &device_features,
        };

        var device: c.VkDevice = null;
        var external_memory_enabled = false;
        var dmabuf_enabled = false;
        var drm_modifier_enabled = false;
        var ycbcr_enabled = false;

        // Tier 1-3: Desktop Linux external memory / DMA-BUF / DRM format modifier extensions.
        // Skipped on Android, which does not use desktop DRM modifiers or dma-buf fd export.
        if (!is_android and c.vkCreateDevice(physical_device, &device_create_info, null, &device) == c.VK_SUCCESS) {
            external_memory_enabled = true;
            dmabuf_enabled = true;
            drm_modifier_enabled = true;
            ycbcr_enabled = true;
        } else {
            var desktop_tier_matched = false;
            if (!is_android) {
                // Tier 2: Fallback without VK_EXT_image_drm_format_modifier (uses VK_IMAGE_TILING_LINEAR for offscreen surfaces)
                if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createSurface: Tier 1 failed, trying fallback without drm_format_modifier\n", .{});
                const fallback_dmabuf_extensions = [_][*:0]const u8{
                    "VK_KHR_external_memory",
                    "VK_KHR_external_memory_fd",
                    "VK_EXT_external_memory_dma_buf",
                    "VK_KHR_swapchain",
                    "VK_KHR_sampler_ycbcr_conversion",
                };
                const fallback_dmabuf_create_info = std.mem.zeroInit(c.VkDeviceCreateInfo, .{
                    .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
                    .pNext = &ycbcr_features,
                    .queueCreateInfoCount = 1,
                    .pQueueCreateInfos = @as([*]const c.VkDeviceQueueCreateInfo, @ptrCast(&queue_create_info)),
                    .pEnabledFeatures = &device_features,
                    .enabledExtensionCount = fallback_dmabuf_extensions.len,
                    .ppEnabledExtensionNames = @as([*]const [*:0]const u8, @ptrCast(&fallback_dmabuf_extensions)),
                });
                if (c.vkCreateDevice(physical_device, &fallback_dmabuf_create_info, null, &device) == c.VK_SUCCESS) {
                    external_memory_enabled = true;
                    dmabuf_enabled = true;
                    drm_modifier_enabled = false;
                    ycbcr_enabled = true;
                    desktop_tier_matched = true;
                } else {
                    // Tier 3: OPAQUE_FD external memory only (e.g. NVIDIA, which
                    // does not advertise VK_EXT_external_memory_dma_buf).
                    if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createSurface: Tier 2 failed, trying opaque-fd external memory\n", .{});
                    const opaque_fd_extensions = [_][*:0]const u8{
                        "VK_KHR_external_memory",
                        "VK_KHR_external_memory_fd",
                        "VK_KHR_swapchain",
                        "VK_KHR_sampler_ycbcr_conversion",
                    };
                    const opaque_fd_create_info = std.mem.zeroInit(c.VkDeviceCreateInfo, .{
                        .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
                        .pNext = &ycbcr_features,
                        .queueCreateInfoCount = 1,
                        .pQueueCreateInfos = @as([*]const c.VkDeviceQueueCreateInfo, @ptrCast(&queue_create_info)),
                        .pEnabledFeatures = &device_features,
                        .enabledExtensionCount = opaque_fd_extensions.len,
                        .ppEnabledExtensionNames = @as([*]const [*:0]const u8, @ptrCast(&opaque_fd_extensions)),
                    });
                    if (c.vkCreateDevice(physical_device, &opaque_fd_create_info, null, &device) == c.VK_SUCCESS) {
                        external_memory_enabled = true;
                        dmabuf_enabled = false;
                        drm_modifier_enabled = false;
                        ycbcr_enabled = true;
                        desktop_tier_matched = true;
                    }
                }
            }
            if (!desktop_tier_matched) {
                // Tier 4: Swapchain + YCbCr only (no external memory)
                if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createSurface: trying swapchain + ycbcr\n", .{});
                const ycbcr_extensions = [_][*:0]const u8{
                    "VK_KHR_swapchain",
                    "VK_KHR_sampler_ycbcr_conversion",
                };
                const ycbcr_create_info = std.mem.zeroInit(c.VkDeviceCreateInfo, .{
                    .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
                    .pNext = &ycbcr_features,
                    .queueCreateInfoCount = 1,
                    .pQueueCreateInfos = @as([*]const c.VkDeviceQueueCreateInfo, @ptrCast(&queue_create_info)),
                    .pEnabledFeatures = &device_features,
                    .enabledExtensionCount = ycbcr_extensions.len,
                    .ppEnabledExtensionNames = @as([*]const [*:0]const u8, @ptrCast(&ycbcr_extensions)),
                });
                if (c.vkCreateDevice(physical_device, &ycbcr_create_info, null, &device) == c.VK_SUCCESS) {
                    ycbcr_enabled = true;
                } else {
                    // Tier 5: No extensions
                    if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createSurface: Tier 4 failed, trying no extensions\n", .{});
                    const fallback_create_info = std.mem.zeroInit(c.VkDeviceCreateInfo, .{
                        .sType = c.VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
                        .queueCreateInfoCount = 1,
                        .pQueueCreateInfos = @as([*]const c.VkDeviceQueueCreateInfo, @ptrCast(&queue_create_info)),
                        .pEnabledFeatures = &device_features,
                        .enabledExtensionCount = 0,
                        .ppEnabledExtensionNames = null,
                    });
                    if (c.vkCreateDevice(physical_device, &fallback_create_info, null, &device) != c.VK_SUCCESS) {
                        c.vkDestroyInstance(instance, null);
                        break :blk null;
                    }
                }
            }
        }
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createSurface: external_memory={}, dmabuf={}, drm_modifier={}, ycbcr={}\n", .{ external_memory_enabled, dmabuf_enabled, drm_modifier_enabled, ycbcr_enabled });

        var graphics_queue: c.VkQueue = null;
        c.vkGetDeviceQueue(device, graphics_family.?, 0, &graphics_queue);

        var surface: c.VkSurfaceKHR = null;
        if (window) |w| {
            const ok = platform.createVkSurface(instance, @ptrCast(&c.vkGetInstanceProcAddr), w, &surface);
            if (!ok) {
                std.debug.print("[Z-GRAPHICS] createSurface: platform.createVkSurface failed\n", .{});
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                break :blk null;
            }
        } else {
            std.debug.print("[Z-GRAPHICS] createSurface: no window provided, headless mode\n", .{});
        }

        // Resolve the presentation extent before creating the offscreen image so
        // that the render target and the swapchain always agree on size.
        var surface_width = width;
        var surface_height = height;
        var swapchain_format: c.VkFormat = c.VK_FORMAT_B8G8R8A8_UNORM;
        var swapchain_color_space: u32 = c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR;
        var composite_alpha: u32 = c.VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
        var requested_image_count: u32 = 2;
        if (window != null) {
            var caps: c.VkSurfaceCapabilitiesKHR = undefined;
            if (c.vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physical_device, surface, &caps) != c.VK_SUCCESS) {
                std.debug.print("[Z-GRAPHICS] createSurface: vkGetPhysicalDeviceSurfaceCapabilitiesKHR failed\n", .{});
                if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                break :blk null;
            }
            if (caps.currentExtent.width != std.math.maxInt(u32)) {
                surface_width = caps.currentExtent.width;
                surface_height = caps.currentExtent.height;
            }
            surface_width = @max(caps.minImageExtent.width, @min(caps.maxImageExtent.width, surface_width));
            surface_height = @max(caps.minImageExtent.height, @min(caps.maxImageExtent.height, surface_height));

            // Presentation is a blit from the offscreen image into the swapchain.
            if (caps.supportedUsageFlags & c.VK_IMAGE_USAGE_TRANSFER_DST_BIT == 0) {
                std.debug.print("[Z-GRAPHICS] createSurface: swapchain images cannot be blit targets (TRANSFER_DST unsupported)\n", .{});
                if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                break :blk null;
            }
            requested_image_count = chooseSwapchainImageCount(caps) orelse {
                std.debug.print("[Z-GRAPHICS] createSurface: unsupported minImageCount={d} (max={d})\n", .{ caps.minImageCount, MAX_SWAPCHAIN_IMAGES });
                if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                break :blk null;
            };
            composite_alpha = chooseCompositeAlpha(caps.supportedCompositeAlpha);
            if (chooseSurfaceFormat(physical_device, surface)) |choice| {
                swapchain_format = choice.format;
                swapchain_color_space = choice.color_space;
            } else {
                std.debug.print("[Z-GRAPHICS] createSurface: could not negotiate a surface format\n", .{});
                if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                break :blk null;
            }
        }

        const export_handle_type: u32 = if (external_memory_enabled and dmabuf_enabled)
            c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT
        else
            c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_OPAQUE_FD_BIT;

        const offscreen = createOffscreenImage(
            instance,
            physical_device,
            device,
            surface_width,
            surface_height,
            external_memory_enabled,
            dmabuf_enabled,
            export_handle_type,
            &drm_modifier_enabled,
        ) orelse {
            if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
            c.vkDestroyDevice(device, null);
            c.vkDestroyInstance(instance, null);
            break :blk null;
        };
        const image = offscreen.image;
        const image_memory = offscreen.memory;
        const image_view = offscreen.view;

        var surface_msaa_samples: u32 = if (window != null) max_msaa else 1;
        var msaa = MsaaTargets{};
        if (surface_msaa_samples > 1) {
            msaa = createMsaaTargets(physical_device, device, surface_width, surface_height, surface_msaa_samples);
            if (msaa.color_view == null) {
                destroyMsaaTargets(device, &msaa);
                surface_msaa_samples = 1;
            }
            if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createSurface: MSAA samples={}, color_view={any}, depth_view={any}\n", .{ surface_msaa_samples, msaa.color_view, msaa.depth_view });
        }
        const msaa_color_image = msaa.color_image;
        const msaa_color_memory = msaa.color_memory;
        const msaa_color_view = msaa.color_view;
        const msaa_depth_image = msaa.depth_image;
        const msaa_depth_memory = msaa.depth_memory;
        const msaa_depth_view = msaa.depth_view;

        const render_pass = createMainRenderPass(device, surface_msaa_samples);
        if (render_pass == null) {
            destroyMsaaTargets(device, &msaa);
            c.vkDestroyImageView(device, image_view, null);
            c.vkFreeMemory(device, image_memory, null);
            c.vkDestroyImage(device, image, null);
            if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
            c.vkDestroyDevice(device, null);
            c.vkDestroyInstance(instance, null);
            break :blk null;
        }

        const framebuffer = createOffscreenFramebuffer(device, render_pass, image_view, surface_width, surface_height, msaa_color_view, msaa_depth_view);
        if (framebuffer == null) {
            c.vkDestroyRenderPass(device, render_pass, null);
            destroyMsaaTargets(device, &msaa);
            c.vkDestroyImageView(device, image_view, null);
            c.vkFreeMemory(device, image_memory, null);
            c.vkDestroyImage(device, image, null);
            if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
            c.vkDestroyDevice(device, null);
            c.vkDestroyInstance(instance, null);
            break :blk null;
        }

        const fence_info = std.mem.zeroInit(c.VkFenceCreateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = c.VK_FENCE_CREATE_SIGNALED_BIT });
        var fence: c.VkFence = null;
        if (c.vkCreateFence(device, &fence_info, null, &fence) != c.VK_SUCCESS) {
            c.vkDestroyFramebuffer(device, framebuffer, null);
            c.vkDestroyRenderPass(device, render_pass, null);
            destroyMsaaTargets(device, &msaa);
            c.vkDestroyImageView(device, image_view, null);
            c.vkFreeMemory(device, image_memory, null);
            c.vkDestroyImage(device, image, null);
            if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
            c.vkDestroyDevice(device, null);
            c.vkDestroyInstance(instance, null);
            break :blk null;
        }

        var swapchain: c.VkSwapchainKHR = null;
        var selected_present_mode: u32 = c.VK_PRESENT_MODE_MAILBOX_KHR;
        if (window != null) {
            var surface_caps: c.VkSurfaceCapabilitiesKHR = undefined;
            if (c.vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physical_device, surface, &surface_caps) != c.VK_SUCCESS) {
                std.debug.print("[Z-GRAPHICS] createSurface: could not re-read surface capabilities\n", .{});
                c.vkDestroyFence(device, fence, null);
                c.vkDestroyFramebuffer(device, framebuffer, null);
                c.vkDestroyRenderPass(device, render_pass, null);
                destroyMsaaTargets(device, &msaa);
                c.vkDestroyImageView(device, image_view, null);
                c.vkFreeMemory(device, image_memory, null);
                c.vkDestroyImage(device, image, null);
                if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                break :blk null;
            }

            selected_present_mode = choosePresentMode(physical_device, surface, selected_present_mode);

            const swapchain_info = std.mem.zeroInit(c.VkSwapchainCreateInfoKHR, .{
                .sType = 1000001000, // VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR
                .surface = surface,
                .minImageCount = requested_image_count,
                .imageFormat = swapchain_format,
                .imageColorSpace = swapchain_color_space,
                .imageExtent = .{ .width = surface_width, .height = surface_height },
                .imageArrayLayers = 1,
                .imageUsage = c.VK_IMAGE_USAGE_TRANSFER_DST_BIT,
                .imageSharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
                .preTransform = choosePreTransform(surface_caps),
                .compositeAlpha = composite_alpha,
                .presentMode = selected_present_mode,
                .clipped = 1,
                .oldSwapchain = null,
            });

            if (c.vkCreateSwapchainKHR(device, &swapchain_info, null, &swapchain) != c.VK_SUCCESS) {
                std.debug.print("[Z-GRAPHICS] createSurface: vkCreateSwapchainKHR failed (format={d}, colorSpace={d})\n", .{ swapchain_format, swapchain_color_space });
                c.vkDestroyFence(device, fence, null);
                c.vkDestroyFramebuffer(device, framebuffer, null);
                c.vkDestroyRenderPass(device, render_pass, null);
                destroyMsaaTargets(device, &msaa);
                c.vkDestroyImageView(device, image_view, null);
                c.vkFreeMemory(device, image_memory, null);
                c.vkDestroyImage(device, image, null);
                if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                break :blk null;
            } else {
                std.debug.print("[Z-GRAPHICS] createSurface: swapchain created format={d} colorSpace={d} {}x{}\n", .{ swapchain_format, swapchain_color_space, surface_width, surface_height });
            }
        }

        const pool_sizes = [_]c.VkDescriptorPoolSize{
            .{ .type = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 100 },
            .{ .type = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 100 },
            .{ .type = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 100 },
        };
        const pool_info = std.mem.zeroInit(c.VkDescriptorPoolCreateInfo, .{
            .sType = 33, // VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO
            .flags = c.VK_DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET_BIT, // 0x1 (0x2 was UPDATE_AFTER_BIND_BIT)
            .maxSets = 100,
            .poolSizeCount = pool_sizes.len,
            .pPoolSizes = &pool_sizes,
        });
        var descriptor_pool: c.VkDescriptorPool = null;
        if (c.vkCreateDescriptorPool(device, &pool_info, null, &descriptor_pool) != c.VK_SUCCESS) {
            std.debug.print("[Z-GRAPHICS] createSurface: Warning - failed to create descriptor pool\n", .{});
        }

        const render_bundle = createCommandPoolBundle(device, graphics_family.?);
        const render_pool = render_bundle.pool;
        const render_cmd = render_bundle.cmd;
        const transfer_bundle = createCommandPoolBundle(device, graphics_family.?);
        const transfer_pool = transfer_bundle.pool;
        const transfer_cmd = transfer_bundle.cmd;

        const surface_obj = std.heap.page_allocator.create(VulkanSurface) catch {
            if (render_pool != null) c.vkDestroyCommandPool(device, render_pool, null);
            if (transfer_pool != null) c.vkDestroyCommandPool(device, transfer_pool, null);
            if (descriptor_pool != null) c.vkDestroyDescriptorPool(device, descriptor_pool, null);
            if (swapchain != null) c.vkDestroySwapchainKHR(device, swapchain, null);
            c.vkDestroyFence(device, fence, null);
            c.vkDestroyFramebuffer(device, framebuffer, null);
            c.vkDestroyRenderPass(device, render_pass, null);
            destroyMsaaTargets(device, &msaa);
            c.vkDestroyImageView(device, image_view, null);
            c.vkFreeMemory(device, image_memory, null);
            c.vkDestroyImage(device, image, null);
            if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
            c.vkDestroyDevice(device, null);
            c.vkDestroyInstance(instance, null);
            break :blk null;
        };

        var swapchain_images: [MAX_SWAPCHAIN_IMAGES]c.VkImage = @splat(null);
        var image_count: u32 = 0;
        var image_available_semaphore: c.VkSemaphore = null;
        var render_finished_semaphores: [MAX_SWAPCHAIN_IMAGES]c.VkSemaphore = @splat(null);

        if (swapchain != null) {
            _ = c.vkGetSwapchainImagesKHR(device, swapchain, &image_count, null);
            if (image_count > MAX_SWAPCHAIN_IMAGES) {
                std.debug.print("[Z-GRAPHICS] createSurface: swapchain reported {d} images, limit is {d}\n", .{ image_count, MAX_SWAPCHAIN_IMAGES });
                image_count = MAX_SWAPCHAIN_IMAGES;
            }
            _ = c.vkGetSwapchainImagesKHR(device, swapchain, &image_count, @ptrCast(&swapchain_images));

            // Swapchain images are only blit destinations now, so no image views
            // or framebuffers are needed for them.
            const sema_info = std.mem.zeroInit(c.VkSemaphoreCreateInfo, .{ .sType = 9 });
            const avail_res = c.vkCreateSemaphore(device, &sema_info, null, &image_available_semaphore);
            var finish_res: c.VkResult = avail_res;
            if (avail_res == c.VK_SUCCESS) {
                var si: u32 = 0;
                while (si < image_count) : (si += 1) {
                    finish_res = c.vkCreateSemaphore(device, &sema_info, null, &render_finished_semaphores[si]);
                    if (finish_res != c.VK_SUCCESS) break;
                }
            }
            if (avail_res != c.VK_SUCCESS or finish_res != c.VK_SUCCESS) {
                std.debug.print("[Z-GRAPHICS] createSurface: vkCreateSemaphore failed (avail={d}, finish={d})\n", .{ avail_res, finish_res });
                for (render_finished_semaphores) |sem| {
                    if (sem != null) c.vkDestroySemaphore(device, sem, null);
                }
                if (image_available_semaphore != null) c.vkDestroySemaphore(device, image_available_semaphore, null);
                if (render_pool != null) c.vkDestroyCommandPool(device, render_pool, null);
                if (transfer_pool != null) c.vkDestroyCommandPool(device, transfer_pool, null);
                if (descriptor_pool != null) c.vkDestroyDescriptorPool(device, descriptor_pool, null);
                c.vkDestroySwapchainKHR(device, swapchain, null);
                c.vkDestroyFence(device, fence, null);
                c.vkDestroyFramebuffer(device, framebuffer, null);
                c.vkDestroyRenderPass(device, render_pass, null);
                destroyMsaaTargets(device, &msaa);
                c.vkDestroyImageView(device, image_view, null);
                c.vkFreeMemory(device, image_memory, null);
                c.vkDestroyImage(device, image, null);
                if (surface != null) c.vkDestroySurfaceKHR(instance, surface, null);
                c.vkDestroyDevice(device, null);
                c.vkDestroyInstance(instance, null);
                std.heap.page_allocator.destroy(surface_obj);
                break :blk null;
            }
        }

        var drm_modifier: u64 = c.DRM_FORMAT_MOD_LINEAR;
        if (drm_modifier_enabled) {
            const pfnGetImageDrmModifierProps = @as(?c.PFN_vkGetImageDrmFormatModifierPropertiesEXT, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(device, "vkGetImageDrmFormatModifierPropertiesEXT"))));
            if (pfnGetImageDrmModifierProps) |getProps| {
                var mod_props = std.mem.zeroInit(c.VkImageDrmFormatModifierPropertiesEXT, .{
                    .sType = c.VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_PROPERTIES_EXT,
                });
                if (getProps(device, image, &mod_props) == c.VK_SUCCESS) {
                    drm_modifier = mod_props.drmFormatModifier;
                }
            }
        }

        surface_obj.* = .{
            .instance = instance,
            .physical_device = physical_device,
            .device = device,
            .graphics_queue = graphics_queue,
            .queue_family = graphics_family.?,
            .graphics_queue_family = graphics_family.?,
            .api_version = selected_api_version,
            .surface = surface,
            .image = image,
            .image_memory = image_memory,
            .image_view = image_view,
            .render_pass = render_pass,
            .framebuffer = framebuffer,
            .fence = fence,
            .swapchain = swapchain,
            .swapchain_images = swapchain_images,
            .swapchain_format = swapchain_format,
            .swapchain_color_space = swapchain_color_space,
            .present_mode = selected_present_mode,
            .image_available_semaphore = @ptrCast(image_available_semaphore),
            .render_finished_semaphores = render_finished_semaphores,
            .image_count = image_count,
            .image_index = 0,
            .external_memory_enabled = external_memory_enabled,
            .dmabuf_enabled = dmabuf_enabled,
            .export_handle_type = export_handle_type,
            .drm_modifier_enabled = drm_modifier_enabled,
            .drm_modifier = drm_modifier,
            .format = c.VK_FORMAT_R8G8B8A8_UNORM,
            .ycbcr_enabled = ycbcr_enabled,
            .sample_rate_shading_enabled = sample_rate_shading_enabled,
            .window = window,
            .width = surface_width,
            .height = surface_height,
            .descriptor_pool = descriptor_pool,
            .render_pool = render_pool,
            .render_cmd = render_cmd,
            .transfer_pool = transfer_pool,
            .transfer_cmd = transfer_cmd,
            .current_cmd = .{ .cmd = null, .pool = null, .surface = undefined, .render_pass_began = false },
            .msaa_samples = surface_msaa_samples,
            .msaa_color_image = msaa_color_image,
            .msaa_color_memory = msaa_color_memory,
            .msaa_color_view = msaa_color_view,
            .msaa_depth_image = msaa_depth_image,
            .msaa_depth_memory = msaa_depth_memory,
            .msaa_depth_view = msaa_depth_view,
        };
        surface_obj.current_cmd.surface = surface_obj;

        break :blk surface_obj;
    };
}

pub fn destroySurface(surface: *VulkanSurface) void {
    if (builtin.os.tag != .linux) return;
    const remaining_children = surface.live_children.load(.acquire);
    if (remaining_children != 0) {
        std.debug.print("[Z-GRAPHICS] ERROR: destroySurface called with {d} live child objects; caller must destroy all child resources before destroying the surface\n", .{remaining_children});
    }
    // Nothing may still be in flight when objects are destroyed.
    if (surface.device != null) _ = c.vkDeviceWaitIdle(surface.device);
    if (surface.swapchain != null) {
        if (surface.image_available_semaphore != null) c.vkDestroySemaphore(surface.device, @ptrCast(surface.image_available_semaphore), null);
        for (&surface.render_finished_semaphores) |*sem| {
            if (sem.* != null) {
                c.vkDestroySemaphore(surface.device, @ptrCast(sem.*), null);
                sem.* = null;
            }
        }
        c.vkDestroySwapchainKHR(surface.device, surface.swapchain, null);
        surface.swapchain = null;
        surface.image_available_semaphore = null;
    } else {
        if (surface.image_available_semaphore != null) {
            c.vkDestroySemaphore(surface.device, @ptrCast(surface.image_available_semaphore), null);
            surface.image_available_semaphore = null;
        }
        for (&surface.render_finished_semaphores) |*sem| {
            if (sem.* != null) {
                c.vkDestroySemaphore(surface.device, @ptrCast(sem.*), null);
                sem.* = null;
            }
        }
    }
    if (surface.msaa_depth_view != null) c.vkDestroyImageView(surface.device, surface.msaa_depth_view, null);
    if (surface.msaa_depth_image != null) c.vkDestroyImage(surface.device, surface.msaa_depth_image, null);
    if (surface.msaa_depth_memory != null) c.vkFreeMemory(surface.device, surface.msaa_depth_memory, null);
    if (surface.msaa_color_view != null) c.vkDestroyImageView(surface.device, surface.msaa_color_view, null);
    if (surface.msaa_color_image != null) c.vkDestroyImage(surface.device, surface.msaa_color_image, null);
    if (surface.msaa_color_memory != null) c.vkFreeMemory(surface.device, surface.msaa_color_memory, null);
    if (surface.framebuffer != null) c.vkDestroyFramebuffer(surface.device, surface.framebuffer, null);
    if (surface.render_pass != null) c.vkDestroyRenderPass(surface.device, surface.render_pass, null);
    if (surface.image_view != null) c.vkDestroyImageView(surface.device, surface.image_view, null);
    if (surface.image != null) c.vkDestroyImage(surface.device, surface.image, null);
    if (surface.image_memory != null) c.vkFreeMemory(surface.device, surface.image_memory, null);
    if (surface.fence != null) c.vkDestroyFence(surface.device, surface.fence, null);
    if (surface.render_pool != null) c.vkDestroyCommandPool(surface.device, surface.render_pool, null);
    if (surface.transfer_pool != null) c.vkDestroyCommandPool(surface.device, surface.transfer_pool, null);
    if (surface.descriptor_pool != null) c.vkDestroyDescriptorPool(surface.device, surface.descriptor_pool, null);
    if (surface.descriptor_set_layout != null) c.vkDestroyDescriptorSetLayout(surface.device, surface.descriptor_set_layout, null);
    destroyYcbcrCache(surface);
    if (surface.surface != null) {
        c.vkDestroySurfaceKHR(surface.instance, surface.surface, null);
        surface.surface = null;
    }
    if (surface.device != null) c.vkDestroyDevice(surface.device, null);
    if (surface.instance != null) c.vkDestroyInstance(surface.instance, null);
    // `surface.window` is owned by the caller and must be destroyed separately via ZG_DestroyWindow.
    std.heap.page_allocator.destroy(surface);
}

/// Detaches the native window (e.g. Android `ANativeWindow` on `onSurfaceDestroyed`
/// / app backgrounding) without tearing down the Vulkan device context.
///
/// Waits for `vkDeviceWaitIdle`, destroys the swapchain framebuffer, swapchain
/// semaphores, `VkSwapchainKHR`, and `VkSurfaceKHR`, and nulls those handles.
/// Note: swapchain images are blit destinations only in z-graphics, so there are
/// no per-swapchain-image views or framebuffers; the offscreen render target
/// (`image` / `image_memory` / `image_view`), `render_pass`, MSAA targets,
/// `VkInstance`, `VkDevice`, `VkQueue`, command pools, descriptor pools,
/// pipelines, vertex buffers, and font atlas textures all remain alive.
pub fn detachNativeWindow(surface: *VulkanSurface) void {
    if (builtin.os.tag != .linux) return;
    if (surface.device != null) {
        _ = c.vkDeviceWaitIdle(surface.device);
        if (surface.framebuffer != null) {
            c.vkDestroyFramebuffer(surface.device, surface.framebuffer, null);
            surface.framebuffer = null;
        }
        if (surface.image_available_semaphore != null) {
            c.vkDestroySemaphore(surface.device, @ptrCast(surface.image_available_semaphore), null);
            surface.image_available_semaphore = null;
        }
        for (&surface.render_finished_semaphores) |*sem| {
            if (sem.* != null) {
                c.vkDestroySemaphore(surface.device, @ptrCast(sem.*), null);
                sem.* = null;
            }
        }
        if (surface.swapchain != null) {
            c.vkDestroySwapchainKHR(surface.device, surface.swapchain, null);
            surface.swapchain = null;
        }
    } else {
        surface.framebuffer = null;
        surface.image_available_semaphore = null;
        surface.render_finished_semaphores = @splat(null);
        surface.swapchain = null;
    }
    surface.swapchain_images = @splat(null);
    surface.image_count = 0;
    surface.image_index = 0;

    if (surface.surface != null) {
        if (surface.instance != null) {
            c.vkDestroySurfaceKHR(surface.instance, surface.surface, null);
        }
        surface.surface = null;
    }
    surface.window = null;
}

/// Replaces the native window (e.g. Android `ANativeWindow` on `onSurfaceCreated`
/// / foreground resume) while preserving the existing `VkInstance`, `VkDevice`,
/// `VkQueue`, command/descriptor pools, pipelines, buffers, and textures.
///
/// Always calls `detachNativeWindow` first. Returns `false` (leaving the surface
/// safely detached) if `new_window` is null, `width`/`height` is zero, or any
/// Vulkan surface/swapchain/framebuffer recreation step fails.
pub fn replaceNativeWindow(surface: *VulkanSurface, new_window: ?*anyopaque, width: u32, height: u32) bool {
    if (builtin.os.tag != .linux) return false;
    if (surface.instance == null or surface.physical_device == null or surface.device == null) return false;

    detachNativeWindow(surface);

    const w = new_window orelse return false;
    if (width == 0 or height == 0) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: refusing zero extent {}x{}\n", .{ width, height });
        return false;
    }

    var new_surface: c.VkSurfaceKHR = null;
    if (!platform.createVkSurface(surface.instance, @ptrCast(&c.vkGetInstanceProcAddr), w, &new_surface) or new_surface == null) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: platform.createVkSurface failed\n", .{});
        return false;
    }

    var caps: c.VkSurfaceCapabilitiesKHR = undefined;
    if (c.vkGetPhysicalDeviceSurfaceCapabilitiesKHR(surface.physical_device, new_surface, &caps) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: vkGetPhysicalDeviceSurfaceCapabilitiesKHR failed\n", .{});
        c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
        return false;
    }

    var surface_width = width;
    var surface_height = height;
    if (caps.currentExtent.width != std.math.maxInt(u32)) {
        surface_width = caps.currentExtent.width;
        surface_height = caps.currentExtent.height;
    }
    surface_width = @max(caps.minImageExtent.width, @min(caps.maxImageExtent.width, surface_width));
    surface_height = @max(caps.minImageExtent.height, @min(caps.maxImageExtent.height, surface_height));

    if (surface_width == 0 or surface_height == 0) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: resolved zero extent {}x{}\n", .{ surface_width, surface_height });
        c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
        return false;
    }

    if (caps.supportedUsageFlags & c.VK_IMAGE_USAGE_TRANSFER_DST_BIT == 0) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: swapchain images cannot be blit targets (TRANSFER_DST unsupported)\n", .{});
        c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
        return false;
    }

    const requested_image_count = chooseSwapchainImageCount(caps) orelse {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: unsupported minImageCount={d} (max={d})\n", .{ caps.minImageCount, MAX_SWAPCHAIN_IMAGES });
        c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
        return false;
    };

    const format_choice = chooseSurfaceFormat(surface.physical_device, new_surface) orelse {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: could not negotiate a surface format\n", .{});
        c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
        return false;
    };

    const swapchain_info = std.mem.zeroInit(c.VkSwapchainCreateInfoKHR, .{
        .sType = 1000001000, // VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR
        .surface = new_surface,
        .minImageCount = requested_image_count,
        .imageFormat = format_choice.format,
        .imageColorSpace = format_choice.color_space,
        .imageExtent = .{ .width = surface_width, .height = surface_height },
        .imageArrayLayers = 1,
        .imageUsage = c.VK_IMAGE_USAGE_TRANSFER_DST_BIT,
        .imageSharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .preTransform = choosePreTransform(caps),
        .compositeAlpha = chooseCompositeAlpha(caps.supportedCompositeAlpha),
        .presentMode = choosePresentMode(surface.physical_device, new_surface, surface.present_mode),
        .clipped = 1,
        .oldSwapchain = null,
    });

    var new_swapchain: c.VkSwapchainKHR = null;
    if (c.vkCreateSwapchainKHR(surface.device, &swapchain_info, null, &new_swapchain) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: vkCreateSwapchainKHR failed (format={d}, colorSpace={d})\n", .{ format_choice.format, format_choice.color_space });
        c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
        return false;
    }

    var swapchain_images: [MAX_SWAPCHAIN_IMAGES]c.VkImage = @splat(null);
    var image_count: u32 = 0;
    _ = c.vkGetSwapchainImagesKHR(surface.device, new_swapchain, &image_count, null);
    if (image_count > MAX_SWAPCHAIN_IMAGES) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: swapchain reported {d} images, limit is {d}\n", .{ image_count, MAX_SWAPCHAIN_IMAGES });
        image_count = MAX_SWAPCHAIN_IMAGES;
    }
    _ = c.vkGetSwapchainImagesKHR(surface.device, new_swapchain, &image_count, @ptrCast(&swapchain_images));

    const sema_info = std.mem.zeroInit(c.VkSemaphoreCreateInfo, .{ .sType = 9 });
    var avail_sema: c.VkSemaphore = null;
    var finish_semas: [MAX_SWAPCHAIN_IMAGES]c.VkSemaphore = @splat(null);
    const avail_res = c.vkCreateSemaphore(surface.device, &sema_info, null, &avail_sema);
    var finish_res: c.VkResult = avail_res;
    if (avail_res == c.VK_SUCCESS) {
        var si: u32 = 0;
        while (si < image_count) : (si += 1) {
            finish_res = c.vkCreateSemaphore(surface.device, &sema_info, null, &finish_semas[si]);
            if (finish_res != c.VK_SUCCESS) break;
        }
    }
    if (avail_res != c.VK_SUCCESS or finish_res != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] replaceNativeWindow: vkCreateSemaphore failed (avail={d}, finish={d})\n", .{ avail_res, finish_res });
        for (finish_semas) |sem| {
            if (sem != null) c.vkDestroySemaphore(surface.device, sem, null);
        }
        if (avail_sema != null) c.vkDestroySemaphore(surface.device, avail_sema, null);
        c.vkDestroySwapchainKHR(surface.device, new_swapchain, null);
        c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
        return false;
    }

    // Reuse existing offscreen image + MSAA targets when dimensions match;
    // otherwise recreate them cleanly before rebuilding the framebuffer.
    const needs_resize = (surface.width != surface_width or surface.height != surface_height or surface.image_view == null);
    if (needs_resize) {
        var drm_modifier_enabled = surface.drm_modifier_enabled;
        const new_offscreen = createOffscreenImage(
            surface.instance,
            surface.physical_device,
            surface.device,
            surface_width,
            surface_height,
            surface.external_memory_enabled,
            surface.dmabuf_enabled,
            surface.export_handle_type,
            &drm_modifier_enabled,
        ) orelse {
            std.debug.print("[Z-GRAPHICS] replaceNativeWindow: failed to recreate offscreen image\n", .{});
            for (finish_semas) |sem| { if (sem != null) c.vkDestroySemaphore(surface.device, sem, null); }
            c.vkDestroySemaphore(surface.device, avail_sema, null);
            c.vkDestroySwapchainKHR(surface.device, new_swapchain, null);
            c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
            return false;
        };

        var new_msaa = MsaaTargets{};
        var new_render_pass = surface.render_pass;
        var new_msaa_samples = surface.msaa_samples;
        if (surface.msaa_samples > 1) {
            new_msaa = createMsaaTargets(surface.physical_device, surface.device, surface_width, surface_height, surface.msaa_samples);
            if (new_msaa.color_view == null or new_msaa.depth_view == null) {
                destroyMsaaTargets(surface.device, &new_msaa);
                const fallback_rp = createMainRenderPass(surface.device, 1);
                if (fallback_rp == null) {
                    var discarded = new_offscreen;
                    destroyOffscreenImage(surface.device, &discarded);
                    for (finish_semas) |sem| { if (sem != null) c.vkDestroySemaphore(surface.device, sem, null); }
                    c.vkDestroySemaphore(surface.device, avail_sema, null);
                    c.vkDestroySwapchainKHR(surface.device, new_swapchain, null);
                    c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
                    return false;
                }
                new_render_pass = fallback_rp;
                new_msaa_samples = 1;
            }
        }

        const new_fb = createOffscreenFramebuffer(
            surface.device,
            new_render_pass,
            new_offscreen.view,
            surface_width,
            surface_height,
            new_msaa.color_view,
            new_msaa.depth_view,
        );
        if (new_fb == null) {
            destroyMsaaTargets(surface.device, &new_msaa);
            if (new_render_pass != null and new_render_pass != surface.render_pass) {
                c.vkDestroyRenderPass(surface.device, new_render_pass, null);
            }
            var discarded = new_offscreen;
            destroyOffscreenImage(surface.device, &discarded);
            for (finish_semas) |sem| { if (sem != null) c.vkDestroySemaphore(surface.device, sem, null); }
            c.vkDestroySemaphore(surface.device, avail_sema, null);
            c.vkDestroySwapchainKHR(surface.device, new_swapchain, null);
            c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
            return false;
        }

        var old_offscreen = OffscreenImage{ .image = surface.image, .memory = surface.image_memory, .view = surface.image_view };
        destroyOffscreenImage(surface.device, &old_offscreen);
        surface.image = new_offscreen.image;
        surface.image_memory = new_offscreen.memory;
        surface.image_view = new_offscreen.view;
        surface.drm_modifier_enabled = drm_modifier_enabled;

        var old_msaa = MsaaTargets{
            .color_image = surface.msaa_color_image,
            .color_memory = surface.msaa_color_memory,
            .color_view = surface.msaa_color_view,
            .depth_image = surface.msaa_depth_image,
            .depth_memory = surface.msaa_depth_memory,
            .depth_view = surface.msaa_depth_view,
        };
        destroyMsaaTargets(surface.device, &old_msaa);
        surface.msaa_color_image = new_msaa.color_image;
        surface.msaa_color_memory = new_msaa.color_memory;
        surface.msaa_color_view = new_msaa.color_view;
        surface.msaa_depth_image = new_msaa.depth_image;
        surface.msaa_depth_memory = new_msaa.depth_memory;
        surface.msaa_depth_view = new_msaa.depth_view;

        if (new_render_pass != surface.render_pass) {
            if (surface.render_pass != null) c.vkDestroyRenderPass(surface.device, surface.render_pass, null);
            surface.render_pass = new_render_pass;
        }
        surface.msaa_samples = new_msaa_samples;
        surface.framebuffer = new_fb;
    } else {
        const new_fb = createOffscreenFramebuffer(
            surface.device,
            surface.render_pass,
            surface.image_view,
            surface_width,
            surface_height,
            surface.msaa_color_view,
            surface.msaa_depth_view,
        );
        if (new_fb == null) {
            std.debug.print("[Z-GRAPHICS] replaceNativeWindow: failed to recreate framebuffer\n", .{});
            for (finish_semas) |sem| { if (sem != null) c.vkDestroySemaphore(surface.device, sem, null); }
            c.vkDestroySemaphore(surface.device, avail_sema, null);
            c.vkDestroySwapchainKHR(surface.device, new_swapchain, null);
            c.vkDestroySurfaceKHR(surface.instance, new_surface, null);
            return false;
        }
        surface.framebuffer = new_fb;
    }

    surface.surface = new_surface;
    surface.swapchain = new_swapchain;
    surface.swapchain_images = swapchain_images;
    surface.swapchain_format = format_choice.format;
    surface.swapchain_color_space = format_choice.color_space;
    surface.image_available_semaphore = @ptrCast(avail_sema);
    surface.render_finished_semaphores = finish_semas;
    surface.image_count = image_count;
    surface.image_index = 0;
    surface.window = w;
    surface.width = surface_width;
    surface.height = surface_height;

    std.debug.print("[Z-GRAPHICS] replaceNativeWindow: {}x{} format={d} image_count={}\n", .{ surface_width, surface_height, format_choice.format, image_count });
    return true;
}

pub fn swapBuffers(surface: *VulkanSurface) void {
    if (builtin.os.tag != .linux) return;
    if (surface.swapchain != null) {
        const wait_semaphore = surface.render_finished_semaphores[surface.image_index];
        var present_info = std.mem.zeroInit(c.VkPresentInfoKHR, .{
            .sType = c.VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,
            .swapchainCount = 1,
            .pSwapchains = @as([*]const c.VkSwapchainKHR, @ptrCast(&surface.swapchain)),
            .pImageIndices = @as([*]const u32, @ptrCast(&surface.image_index)),
        });
        if (surface.swapchain != null) {
            present_info.waitSemaphoreCount = 1;
            present_info.pWaitSemaphores = @as(?*const anyopaque, @ptrCast(&wait_semaphore));
        }
        const present_result = c.vkQueuePresentKHR(surface.graphics_queue, &present_info);
        if (present_result == 1000001003 or present_result == -1000001000) { // VK_SUBOPTIMAL_KHR or VK_ERROR_OUT_OF_DATE_KHR
            _ = recreateSwapchain(surface, surface.width, surface.height);
        }
    }
    platform.dispatchEvents(surface.window);
}

pub fn present(surface: *VulkanSurface) void {
    swapBuffers(surface);
}

pub fn recreateSwapchain(surface: *VulkanSurface, new_width: u32, new_height: u32) bool {
    // Reject a zero extent before any Vulkan call (mirrors createSurface);
    // returning false leaves the existing swapchain/render target untouched.
    if (new_width == 0 or new_height == 0) {
        std.debug.print("[Z-GRAPHICS] recreateSwapchain: refusing zero extent {}x{}\n", .{ new_width, new_height });
        return false;
    }
    if (builtin.os.tag != .linux) return false;
    if (surface.device == null or surface.surface == null or surface.swapchain == null) return false;

    // Everything below destroys objects that may still be referenced by
    // in-flight command buffers, so drain the device first.
    _ = c.vkDeviceWaitIdle(surface.device);

    var surface_caps: c.VkSurfaceCapabilitiesKHR = undefined;
    if (c.vkGetPhysicalDeviceSurfaceCapabilitiesKHR(surface.physical_device, surface.surface, &surface_caps) != c.VK_SUCCESS) return false;

    var width = new_width;
    var height = new_height;
    if (surface_caps.currentExtent.width != std.math.maxInt(u32)) {
        width = surface_caps.currentExtent.width;
        height = surface_caps.currentExtent.height;
    }
    width = @max(surface_caps.minImageExtent.width, @min(surface_caps.maxImageExtent.width, width));
    height = @max(surface_caps.minImageExtent.height, @min(surface_caps.maxImageExtent.height, height));

    // Re-negotiate everything the driver may have changed, instead of assuming
    // the old format/color space/count are still valid.
    const format_choice = chooseSurfaceFormat(surface.physical_device, surface.surface) orelse {
        std.debug.print("[Z-GRAPHICS] recreateSwapchain: could not negotiate a surface format\n", .{});
        return false;
    };
    const image_count_request = chooseSwapchainImageCount(surface_caps) orelse {
        std.debug.print("[Z-GRAPHICS] recreateSwapchain: unsupported minImageCount={d}\n", .{surface_caps.minImageCount});
        return false;
    };
    if (surface_caps.supportedUsageFlags & c.VK_IMAGE_USAGE_TRANSFER_DST_BIT == 0) {
        std.debug.print("[Z-GRAPHICS] recreateSwapchain: TRANSFER_DST no longer supported\n", .{});
        return false;
    }

    const old_swapchain = surface.swapchain;

    const swapchain_info = std.mem.zeroInit(c.VkSwapchainCreateInfoKHR, .{
        .sType = 1000001000,
        .surface = surface.surface,
        .minImageCount = image_count_request,
        .imageFormat = format_choice.format,
        .imageColorSpace = format_choice.color_space,
        .imageExtent = .{ .width = width, .height = height },
        .imageArrayLayers = 1,
        .imageUsage = c.VK_IMAGE_USAGE_TRANSFER_DST_BIT,
        .imageSharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .preTransform = choosePreTransform(surface_caps),
        .compositeAlpha = chooseCompositeAlpha(surface_caps.supportedCompositeAlpha),
        .presentMode = choosePresentMode(surface.physical_device, surface.surface, surface.present_mode),
        .clipped = 1,
        .oldSwapchain = old_swapchain,
    });

    var new_swapchain: c.VkSwapchainKHR = null;
    if (c.vkCreateSwapchainKHR(surface.device, &swapchain_info, null, &new_swapchain) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] recreateSwapchain: vkCreateSwapchainKHR failed\n", .{});
        return false;
    }

    c.vkDestroySwapchainKHR(surface.device, old_swapchain, null);

    surface.swapchain = new_swapchain;
    surface.swapchain_format = format_choice.format;
    surface.swapchain_color_space = format_choice.color_space;
    surface.swapchain_images = @splat(null);

    var new_image_count: u32 = 0;
    _ = c.vkGetSwapchainImagesKHR(surface.device, new_swapchain, &new_image_count, null);
    if (new_image_count > MAX_SWAPCHAIN_IMAGES) {
        std.debug.print("[Z-GRAPHICS] recreateSwapchain: {d} images exceeds limit {d}\n", .{ new_image_count, MAX_SWAPCHAIN_IMAGES });
        new_image_count = MAX_SWAPCHAIN_IMAGES;
    }
    _ = c.vkGetSwapchainImagesKHR(surface.device, new_swapchain, &new_image_count, @ptrCast(&surface.swapchain_images));
    const sema_info = std.mem.zeroInit(c.VkSemaphoreCreateInfo, .{ .sType = 9 });
    var si: u32 = 0;
    while (si < new_image_count) : (si += 1) {
        if (surface.render_finished_semaphores[si] == null) {
            var new_sem: c.VkSemaphore = null;
            const sres = c.vkCreateSemaphore(surface.device, &sema_info, null, &new_sem);
            if (sres != c.VK_SUCCESS) {
                std.debug.print("[Z-GRAPHICS] ERROR: recreateSwapchain: vkCreateSemaphore failed for image {d} result={d}\n", .{ si, sres });
                return false;
            }
            surface.render_finished_semaphores[si] = @ptrCast(new_sem);
        }
    }
    surface.image_count = new_image_count;
    surface.image_index = 0;

    // The render target follows the window size; recreate it and everything
    // that references it. The render pass is size independent unless MSAA
    // falls back to 1x.
    var drm_modifier_enabled = surface.drm_modifier_enabled;
    const new_offscreen = createOffscreenImage(
        surface.instance,
        surface.physical_device,
        surface.device,
        width,
        height,
        surface.external_memory_enabled,
        surface.dmabuf_enabled,
        surface.export_handle_type,
        &drm_modifier_enabled,
    );
    if (new_offscreen) |offscreen| {
        // Build the new MSAA targets (and a 1x fallback render pass if they
        // cannot be created) into locals before destroying anything the
        // surface still references, mirroring the headless path in setMSAA().
        // A failure below then leaves the old framebuffer/render pass/MSAA
        // targets untouched instead of dangling destroyed handles.
        var new_msaa = MsaaTargets{};
        var new_render_pass = surface.render_pass;
        var new_msaa_samples = surface.msaa_samples;
        if (surface.msaa_samples > 1) {
            new_msaa = createMsaaTargets(surface.physical_device, surface.device, width, height, surface.msaa_samples);
            if (new_msaa.color_view == null or new_msaa.depth_view == null) {
                destroyMsaaTargets(surface.device, &new_msaa);
                const fallback_rp = createMainRenderPass(surface.device, 1);
                if (fallback_rp == null) {
                    std.debug.print("[Z-GRAPHICS] recreateSwapchain: fallback 1x render pass creation failed\n", .{});
                    var discarded = offscreen;
                    destroyOffscreenImage(surface.device, &discarded);
                    return false;
                }
                new_render_pass = fallback_rp;
                new_msaa_samples = 1;
            }
        }

        const new_framebuffer = createOffscreenFramebuffer(
            surface.device,
            new_render_pass,
            offscreen.view,
            width,
            height,
            new_msaa.color_view,
            new_msaa.depth_view,
        );
        if (new_framebuffer == null) {
            std.debug.print("[Z-GRAPHICS] recreateSwapchain: could not recreate the offscreen framebuffer\n", .{});
            destroyMsaaTargets(surface.device, &new_msaa);
            if (new_render_pass != null and new_render_pass != surface.render_pass) {
                c.vkDestroyRenderPass(surface.device, new_render_pass, null);
            }
            var discarded = offscreen;
            destroyOffscreenImage(surface.device, &discarded);
            return false;
        }

        // All new resources exist; now destroy the old ones (nulling each
        // handle immediately after destroying it) and swap them in.
        if (surface.framebuffer != null) {
            c.vkDestroyFramebuffer(surface.device, surface.framebuffer, null);
            surface.framebuffer = null;
        }
        var old_offscreen = OffscreenImage{ .image = surface.image, .memory = surface.image_memory, .view = surface.image_view };
        destroyOffscreenImage(surface.device, &old_offscreen);

        surface.image = offscreen.image;
        surface.image_memory = offscreen.memory;
        surface.image_view = offscreen.view;
        surface.drm_modifier_enabled = drm_modifier_enabled;

        var old_msaa = MsaaTargets{
            .color_image = surface.msaa_color_image,
            .color_memory = surface.msaa_color_memory,
            .color_view = surface.msaa_color_view,
            .depth_image = surface.msaa_depth_image,
            .depth_memory = surface.msaa_depth_memory,
            .depth_view = surface.msaa_depth_view,
        };
        destroyMsaaTargets(surface.device, &old_msaa);
        surface.msaa_color_image = null;
        surface.msaa_color_memory = null;
        surface.msaa_color_view = null;
        surface.msaa_depth_image = null;
        surface.msaa_depth_memory = null;
        surface.msaa_depth_view = null;

        if (new_render_pass != surface.render_pass) {
            if (surface.render_pass != null) c.vkDestroyRenderPass(surface.device, surface.render_pass, null);
            surface.render_pass = new_render_pass;
        }
        surface.msaa_samples = new_msaa_samples;
        surface.msaa_color_image = new_msaa.color_image;
        surface.msaa_color_memory = new_msaa.color_memory;
        surface.msaa_color_view = new_msaa.color_view;
        surface.msaa_depth_image = new_msaa.depth_image;
        surface.msaa_depth_memory = new_msaa.depth_memory;
        surface.msaa_depth_view = new_msaa.depth_view;
        surface.framebuffer = new_framebuffer;

        surface.width = width;
        surface.height = height;
    } else {
        std.debug.print("[Z-GRAPHICS] recreateSwapchain: could not recreate the offscreen render target\n", .{});
        return false;
    }

    std.debug.print("[Z-GRAPHICS] recreateSwapchain: {}x{} image_count={}\n", .{ width, height, new_image_count });
    return true;
}

pub fn setMSAA(surface: *VulkanSurface, samples: u32) bool {
    if (builtin.os.tag != .linux) return false;
    if (surface.device == null) return false;

    const requested: u32 = switch (samples) {
        2 => 2,
        4 => 4,
        8 => 8,
        else => 1,
    };
    const max_supported = getMaxMSAASamples(surface.physical_device);
    const clamped: u32 = @min(requested, max_supported);
    if (clamped == surface.msaa_samples) return true;

    _ = c.vkDeviceWaitIdle(surface.device);

    const new_render_pass = createMainRenderPass(surface.device, clamped);
    if (new_render_pass == null) {
        return false;
    }

    if (surface.swapchain != null) {
        const old_rp = surface.render_pass;
        const old_samples = surface.msaa_samples;
        surface.render_pass = new_render_pass;
        surface.msaa_samples = clamped;
        if (!recreateSwapchain(surface, surface.width, surface.height)) {
            // recreateSwapchain builds new resources into locals first, so on
            // failure the old framebuffer/MSAA targets are still valid against
            // old_rp; only the not-yet-committed new_render_pass needs freeing.
            const current_rp = surface.render_pass;
            surface.render_pass = old_rp;
            surface.msaa_samples = old_samples;
            if (current_rp != null and current_rp != old_rp) {
                c.vkDestroyRenderPass(surface.device, current_rp, null);
            }
            return false;
        }
        if (surface.msaa_samples != clamped) {
            // recreateSwapchain silently downgraded to 1x (MSAA target creation
            // failed): the requested sample count was not achieved, so report
            // failure instead of success. Roll back by recreating against the
            // old render pass/samples; if that fails early (old framebuffer
            // still bound to the downgraded 1x pass) or downgrades again
            // (old_rp already destroyed by the fallback), fall back to the
            // consistent downgraded state.
            const downgraded_rp = surface.render_pass;
            surface.render_pass = old_rp;
            surface.msaa_samples = old_samples;
            if (recreateSwapchain(surface, surface.width, surface.height) and surface.msaa_samples == old_samples) {
                if (downgraded_rp != null and downgraded_rp != surface.render_pass) {
                    c.vkDestroyRenderPass(surface.device, downgraded_rp, null);
                }
            } else if (surface.render_pass == old_rp) {
                surface.render_pass = downgraded_rp;
                surface.msaa_samples = 1;
                if (old_rp != null) c.vkDestroyRenderPass(surface.device, old_rp, null);
            } else {
                if (downgraded_rp != null and downgraded_rp != surface.render_pass) {
                    c.vkDestroyRenderPass(surface.device, downgraded_rp, null);
                }
            }
            return false;
        }
        if (old_rp != null and old_rp != surface.render_pass) c.vkDestroyRenderPass(surface.device, old_rp, null);
        return true;
    }

    var new_msaa = MsaaTargets{};
    if (clamped > 1) {
        new_msaa = createMsaaTargets(surface.physical_device, surface.device, surface.width, surface.height, clamped);
        if (new_msaa.color_view == null or new_msaa.depth_view == null) {
            destroyMsaaTargets(surface.device, &new_msaa);
            c.vkDestroyRenderPass(surface.device, new_render_pass, null);
            return false;
        }
    }

    const new_framebuffer = createOffscreenFramebuffer(
        surface.device,
        new_render_pass,
        surface.image_view,
        surface.width,
        surface.height,
        new_msaa.color_view,
        new_msaa.depth_view,
    );
    if (new_framebuffer == null) {
        c.vkDestroyRenderPass(surface.device, new_render_pass, null);
        destroyMsaaTargets(surface.device, &new_msaa);
        return false;
    }

    if (surface.framebuffer != null) {
        c.vkDestroyFramebuffer(surface.device, surface.framebuffer, null);
        surface.framebuffer = null;
    }
    if (surface.render_pass != null) {
        c.vkDestroyRenderPass(surface.device, surface.render_pass, null);
        surface.render_pass = null;
    }
    var old_msaa = MsaaTargets{
        .color_image = surface.msaa_color_image,
        .color_memory = surface.msaa_color_memory,
        .color_view = surface.msaa_color_view,
        .depth_image = surface.msaa_depth_image,
        .depth_memory = surface.msaa_depth_memory,
        .depth_view = surface.msaa_depth_view,
    };
    destroyMsaaTargets(surface.device, &old_msaa);

    surface.msaa_samples = clamped;
    surface.render_pass = new_render_pass;
    surface.framebuffer = new_framebuffer;
    surface.msaa_color_image = new_msaa.color_image;
    surface.msaa_color_memory = new_msaa.color_memory;
    surface.msaa_color_view = new_msaa.color_view;
    surface.msaa_depth_image = new_msaa.depth_image;
    surface.msaa_depth_memory = new_msaa.depth_memory;
    surface.msaa_depth_view = new_msaa.depth_view;
    return true;
}

fn choosePresentMode(physical_device: c.VkPhysicalDevice, surface: c.VkSurfaceKHR, preferred: u32) u32 {
    if (surface == null) return preferred;
    var mode_count: u32 = 0;
    if (c.vkGetPhysicalDeviceSurfacePresentModesKHR(physical_device, surface, &mode_count, null) != c.VK_SUCCESS or mode_count == 0) {
        std.debug.print("[Z-GRAPHICS] choosePresentMode: failed to query present modes, falling back to VK_PRESENT_MODE_FIFO_KHR\n", .{});
        return c.VK_PRESENT_MODE_FIFO_KHR;
    }
    var modes: [16]u32 = undefined;
    var fill_count: u32 = @min(mode_count, @as(u32, modes.len));
    if (c.vkGetPhysicalDeviceSurfacePresentModesKHR(physical_device, surface, &fill_count, @ptrCast(&modes)) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] choosePresentMode: failed to read present modes, falling back to VK_PRESENT_MODE_FIFO_KHR\n", .{});
        return c.VK_PRESENT_MODE_FIFO_KHR;
    }
    for (modes[0..fill_count]) |mode| {
        if (mode == preferred) return preferred;
    }
    std.debug.print("[Z-GRAPHICS] choosePresentMode: preferred presentMode={d} unsupported, falling back to VK_PRESENT_MODE_FIFO_KHR\n", .{preferred});
    return c.VK_PRESENT_MODE_FIFO_KHR;
}

pub fn setPresentMode(surface: *VulkanSurface, mode: u32) void {
    if (builtin.os.tag != .linux) return;
    surface.present_mode = mode;
    _ = recreateSwapchain(surface, surface.width, surface.height);
}

pub fn getSupportedPresentModes(surface: *VulkanSurface, modes: []u32) u32 {
    if (builtin.os.tag != .linux) return 0;
    var mode_count: u32 = 0;
    _ = c.vkGetPhysicalDeviceSurfacePresentModesKHR(surface.physical_device, surface.surface, &mode_count, null);
    if (mode_count == 0) return 0;
    var fill_count = @min(mode_count, @as(u32, @intCast(modes.len)));
    _ = c.vkGetPhysicalDeviceSurfacePresentModesKHR(surface.physical_device, surface.surface, &fill_count, @ptrCast(modes.ptr));
    return fill_count;
}

pub fn exportSurfaceFD(surface: *VulkanSurface) i32 {
    if (builtin.os.tag != .linux or is_android) return -1;
    if (!surface.external_memory_enabled) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceFD: external memory not enabled\n", .{});
        return -1;
    }
    if (surface.device == null or surface.image_memory == null) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceFD: device or image_memory is null\n", .{});
        return -1;
    }
    waitFenceIfPending(surface);

    const pfnGetMemoryFdKHR = @as(?c.PFN_vkGetMemoryFdKHR, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(surface.device, "vkGetMemoryFdKHR"))));
    const getFd = pfnGetMemoryFdKHR orelse {
        std.debug.print("[Z-GRAPHICS] exportSurfaceFD: vkGetMemoryFdKHR not found\n", .{});
        return -1;
    };

    var fd: i32 = -1;
    const get_fd_info = c.VkMemoryGetFdInfoKHR{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_GET_FD_INFO_KHR,
        .pNext = null,
        .memory = surface.image_memory,
        .handleType = surface.export_handle_type,
    };
    const result = getFd(surface.device, &get_fd_info, &fd);
    if (result != c.VK_SUCCESS or fd < 0) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceFD: vkGetMemoryFdKHR failed result={d} handleType=0x{x}\n", .{ result, surface.export_handle_type });
        return -1;
    }

    // The returned descriptor is owned by the caller, who must close() it.
    std.debug.print("[Z-GRAPHICS] exportSurfaceFD: exported fd={d} handleType=0x{x}\n", .{ fd, surface.export_handle_type });
    return fd;
}

pub fn exportSurfaceDMABuf(surface: *VulkanSurface, info: *zgraphics.ZawraGraphicsDMABufInfo) bool {
    if (builtin.os.tag != .linux or is_android) return false;
    if (!surface.dmabuf_enabled) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceDMABuf: dma-buf export not supported by this device\n", .{});
        return false;
    }
    if (surface.device == null or surface.image == null or surface.image_memory == null) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceDMABuf: device, image, or image_memory is null\n", .{});
        return false;
    }

    // Only block when work is actually pending; the fence is normally already
    // signaled because every submit path waits.
    waitFenceIfPending(surface);

    const pfnGetMemoryFdKHR = @as(?c.PFN_vkGetMemoryFdKHR, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(surface.device, "vkGetMemoryFdKHR"))));
    const getFd = pfnGetMemoryFdKHR orelse {
        std.debug.print("[Z-GRAPHICS] exportSurfaceDMABuf: vkGetMemoryFdKHR not found\n", .{});
        return false;
    };

    var fd: i32 = -1;
    const get_fd_info = c.VkMemoryGetFdInfoKHR{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_GET_FD_INFO_KHR,
        .pNext = null,
        .memory = surface.image_memory,
        .handleType = surface.export_handle_type,
    };
    const result = getFd(surface.device, &get_fd_info, &fd);
    if (result != c.VK_SUCCESS or fd < 0) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceDMABuf: vkGetMemoryFdKHR failed result={d} handleType=0x{x}\n", .{ result, surface.export_handle_type });
        return false;
    }

    // A DRM-format-modifier image may only be queried with a memory-plane
    // aspect (VUID-vkGetImageSubresourceLayout-format-08886); a linear image
    // uses the color aspect.
    const aspect: u32 = if (surface.drm_modifier_enabled)
        c.VK_IMAGE_ASPECT_MEMORY_PLANE_0_BIT_EXT
    else
        c.VK_IMAGE_ASPECT_COLOR_BIT;
    const subresource = c.VkImageSubresource{ .aspectMask = aspect, .mipLevel = 0, .arrayLayer = 0 };

    var layout = std.mem.zeroInit(c.VkSubresourceLayout, .{});
    c.vkGetImageSubresourceLayout(surface.device, surface.image, &subresource, &layout);
    if (layout.rowPitch == 0) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceDMABuf: unusable subresource layout (rowPitch=0)\n", .{});
        _ = std.c.close(fd);
        return false;
    }
    if (layout.rowPitch > std.math.maxInt(u32) or layout.offset > std.math.maxInt(u32)) {
        std.debug.print("[Z-GRAPHICS] exportSurfaceDMABuf: layout does not fit in u32 (rowPitch={d}, offset={d})\n", .{ layout.rowPitch, layout.offset });
        _ = std.c.close(fd);
        return false;
    }

    // DRM FourCC byte order:
    // VK_FORMAT_R8G8B8A8_UNORM -> DRM_FORMAT_ABGR8888
    // VK_FORMAT_B8G8R8A8_UNORM -> DRM_FORMAT_ARGB8888
    const drm_format: u32 = switch (surface.format) {
        c.VK_FORMAT_B8G8R8A8_UNORM => c.DRM_FORMAT_ARGB8888,
        else => c.DRM_FORMAT_ABGR8888,
    };

    info.* = .{
        .fd = fd,
        .width = surface.width,
        .height = surface.height,
        .stride = @intCast(layout.rowPitch),
        .offset = @intCast(layout.offset),
        .drm_format = drm_format,
        .drm_modifier = if (surface.drm_modifier_enabled) surface.drm_modifier else c.DRM_FORMAT_MOD_LINEAR,
    };

    std.debug.print("[Z-GRAPHICS] exportSurfaceDMABuf: exported fd={d} {}x{} stride={d} offset={d} format=0x{x} modifier=0x{x}\n", .{
        fd, surface.width, surface.height, info.stride, info.offset, drm_format, info.drm_modifier,
    });
    return true;
}

fn appendDMABufToken(out_buf: []u8, pos: *usize, token: []const u8) bool {
    if (out_buf.len == 0) return false;
    const need_comma: usize = if (pos.* > 0) 1 else 0;
    // Reserve 1 byte for trailing NUL terminator
    if (pos.* + need_comma + token.len + 1 > out_buf.len) return false;
    if (need_comma == 1) {
        out_buf[pos.*] = ',';
        pos.* += 1;
    }
    @memcpy(out_buf[pos.* .. pos.* + token.len], token);
    pos.* += token.len;
    out_buf[pos.*] = 0;
    return true;
}

/// Queries Vulkan-supported DRM format/modifier pairs for zero-copy DMA-BUF
/// video import on Linux and writes a NUL-terminated comma-separated list
/// (e.g. "NV12:0x0,NV12:0x...,P010:0x...,NV12,P010,AR24,XR24") into `out_buf`.
///
/// 100% vendor-neutral: queries the active VkPhysicalDevice via
/// `VK_EXT_image_drm_format_modifier` (`vkGetPhysicalDeviceFormatProperties2`).
/// Returns bytes written excluding trailing NUL, or 0 if unsupported.
pub fn querySupportedDMABufFormats(surface: *VulkanSurface, out_buf: []u8) usize {
    if (builtin.os.tag != .linux or is_android) return 0;
    if (out_buf.len == 0) return 0;
    out_buf[0] = 0;

    if (!surface.dmabuf_enabled or !surface.drm_modifier_enabled) {
        std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: unavailable (dmabuf_enabled={} drm_modifier_enabled={})\n", .{ surface.dmabuf_enabled, surface.drm_modifier_enabled });
        return 0;
    }

    const raw_fn = c.vkGetInstanceProcAddr(surface.instance, "vkGetPhysicalDeviceFormatProperties2") orelse
        c.vkGetInstanceProcAddr(surface.instance, "vkGetPhysicalDeviceFormatProperties2KHR") orelse {
        std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: vkGetPhysicalDeviceFormatProperties2 unavailable\n", .{});
        return 0;
    };
    const getFormatProps2: c.PFN_vkGetPhysicalDeviceFormatProperties2 = @ptrCast(@alignCast(raw_fn));

    const ProbeSpec = struct {
        vk_format: c.VkFormat,
        required_planes: u32,
        is_ycbcr: bool,
        fourccs: []const []const u8,
    };

    const specs = [_]ProbeSpec{
        .{
            .vk_format = c.VK_FORMAT_G8_B8R8_2PLANE_420_UNORM,
            .required_planes = 2,
            .is_ycbcr = true,
            .fourccs = &.{"NV12"},
        },
        .{
            .vk_format = c.VK_FORMAT_G10X6_B10X6R10X6_2PLANE_420_UNORM_3PACK16,
            .required_planes = 2,
            .is_ycbcr = true,
            .fourccs = &.{"P010"},
        },
        .{
            .vk_format = c.VK_FORMAT_B8G8R8A8_UNORM,
            .required_planes = 1,
            .is_ycbcr = false,
            .fourccs = &.{ "AR24", "XR24" },
        },
    };

    var pos: usize = 0;
    var any_supported = [_]bool{ false, false, false };
    var mod_stack: [64]c.VkDrmFormatModifierPropertiesEXT = undefined;
    var tok_buf: [48]u8 = undefined;

    for (specs, 0..) |spec, spec_idx| {
        if (spec.is_ycbcr and !surface.ycbcr_enabled) {
            std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: skipping {s} (vk_format={d}): ycbcr_enabled=false\n", .{ spec.fourccs[0], spec.vk_format });
            continue;
        }

        var mod_list = c.VkDrmFormatModifierPropertiesListEXT{
            .drmFormatModifierCount = 0,
            .pDrmFormatModifierProperties = null,
        };
        var fmt_props = c.VkFormatProperties2{
            .pNext = &mod_list,
        };
        getFormatProps2(surface.physical_device, spec.vk_format, &fmt_props);

        if (mod_list.drmFormatModifierCount == 0) {
            std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: {s} (vk_format={d}) returned 0 DRM modifiers\n", .{ spec.fourccs[0], spec.vk_format });
            continue;
        }
        if (mod_list.drmFormatModifierCount > mod_stack.len) {
            std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: driver reported {d} modifiers for format {d}, truncating to {d}\n", .{ mod_list.drmFormatModifierCount, spec.vk_format, mod_stack.len });
        }
        const count: usize = @min(@as(usize, mod_list.drmFormatModifierCount), mod_stack.len);
        mod_list.drmFormatModifierCount = @intCast(count);
        mod_list.pDrmFormatModifierProperties = &mod_stack;
        getFormatProps2(surface.physical_device, spec.vk_format, &fmt_props);
        const actual_count: usize = @min(@as(usize, mod_list.drmFormatModifierCount), count);

        var matched_for_spec: usize = 0;
        var rej_invalid: usize = 0;
        var rej_planes: usize = 0;
        var rej_sampled: usize = 0;
        var rej_chroma: usize = 0;
        for (mod_stack[0..actual_count]) |mp| {
            if (mp.drmFormatModifier == c.DRM_FORMAT_MOD_INVALID) {
                rej_invalid += 1;
                continue;
            }
            if (mp.drmFormatModifierPlaneCount != spec.required_planes) {
                rej_planes += 1;
                continue;
            }
            if ((mp.drmFormatModifierTilingFeatures & c.VK_FORMAT_FEATURE_SAMPLED_IMAGE_BIT) == 0) {
                rej_sampled += 1;
                continue;
            }
            if (spec.is_ycbcr) {
                const chroma_mask = c.VK_FORMAT_FEATURE_MIDPOINT_CHROMA_SAMPLES_BIT | c.VK_FORMAT_FEATURE_COSITED_CHROMA_SAMPLES_BIT;
                if ((mp.drmFormatModifierTilingFeatures & chroma_mask) == 0) {
                    std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: {s}:0x{x} planes={d} features=0x{x} missing chroma bits\n", .{
                        spec.fourccs[0], mp.drmFormatModifier, mp.drmFormatModifierPlaneCount, mp.drmFormatModifierTilingFeatures,
                    });
                    rej_chroma += 1;
                    continue;
                }
            }
            matched_for_spec += 1;
            any_supported[spec_idx] = true;
            for (spec.fourccs) |fourcc| {
                const tok = std.fmt.bufPrint(&tok_buf, "{s}:0x{x:0>16}", .{ fourcc, mp.drmFormatModifier }) catch |err| {
                    std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: failed formatting {s}:0x{x}: {}\n", .{ fourcc, mp.drmFormatModifier, err });
                    continue;
                };
                if (!appendDMABufToken(out_buf, &pos, tok)) {
                    std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: out_buf full (cap={d}), dropping token '{s}'\n", .{ out_buf.len, tok });
                }
            }
        }
        if (matched_for_spec == 0) {
            std.debug.print("[Z-GRAPHICS] querySupportedDMABufFormats: {s} (vk_format={d}) had {d} modifiers, 0 matched (rej invalid={d} planes={d} sampled={d} chroma={d})\n", .{
                spec.fourccs[0], spec.vk_format, actual_count, rej_invalid, rej_planes, rej_sampled, rej_chroma,
            });
        }
    }

    // Append bare fallback tokens for every format that reported at least one supported modifier
    for (specs, 0..) |spec, spec_idx| {
        if (!any_supported[spec_idx]) continue;
        for (spec.fourccs) |fourcc| {
            _ = appendDMABufToken(out_buf, &pos, fourcc);
        }
    }

    return pos;
}

pub fn resolveCreateYcbcrConversion(device: c.VkDevice) ?c.PFN_vkCreateSamplerYcbcrConversion {
    if (c.vkGetDeviceProcAddr(device, "vkCreateSamplerYcbcrConversion")) |p| {
        return @ptrCast(@alignCast(p));
    }
    if (c.vkGetDeviceProcAddr(device, "vkCreateSamplerYcbcrConversionKHR")) |p| {
        return @ptrCast(@alignCast(p));
    }
    return null;
}

pub fn resolveDestroyYcbcrConversion(device: c.VkDevice) ?c.PFN_vkDestroySamplerYcbcrConversion {
    if (c.vkGetDeviceProcAddr(device, "vkDestroySamplerYcbcrConversion")) |p| {
        return @ptrCast(@alignCast(p));
    }
    if (c.vkGetDeviceProcAddr(device, "vkDestroySamplerYcbcrConversionKHR")) |p| {
        return @ptrCast(@alignCast(p));
    }
    return null;
}

/// Returns (or creates and caches on `surface`) the immutable-sampler YCbCr
/// conversion, sampler, VkDescriptorSetLayout (pImmutableSamplers = &sampler),
/// and VkPipelineLayout for `key` (VUID-vkUpdateDescriptorSets-pDescriptorWrites-01567).
pub fn getOrCreateYcbcrEntry(surface: *VulkanSurface, key: YcbcrKey) ?*const YcbcrEntry {
    for (surface.ycbcr_cache[0..surface.ycbcr_cache_count]) |*entry| {
        if (entry.key.eql(key)) return entry;
    }

    if (surface.ycbcr_cache_count >= MAX_YCBCR_CONFIGS) {
        std.debug.print(
            "[Z-GRAPHICS] ERROR: getOrCreateYcbcrEntry: cache full ({d}/{d}) for format={d} model={d} range={d}\n",
            .{ surface.ycbcr_cache_count, MAX_YCBCR_CONFIGS, key.vk_format, key.ycbcr_model, key.ycbcr_range },
        );
        return null;
    }

    const create_ycbcr_fn = resolveCreateYcbcrConversion(surface.device) orelse {
        std.debug.print("[Z-GRAPHICS] ERROR: getOrCreateYcbcrEntry: vkCreateSamplerYcbcrConversion proc unavailable\n", .{});
        return null;
    };
    const destroy_ycbcr_fn = resolveDestroyYcbcrConversion(surface.device);

    const conv_info = c.VkSamplerYcbcrConversionCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_CREATE_INFO,
        .pNext = null,
        .format = key.vk_format,
        .ycbcrModel = key.ycbcr_model,
        .ycbcrRange = key.ycbcr_range,
        .components = .{
            .r = c.VK_COMPONENT_SWIZZLE_IDENTITY,
            .g = c.VK_COMPONENT_SWIZZLE_IDENTITY,
            .b = c.VK_COMPONENT_SWIZZLE_IDENTITY,
            .a = c.VK_COMPONENT_SWIZZLE_IDENTITY,
        },
        .xChromaOffset = c.VK_CHROMA_LOCATION_COSITED_EVEN,
        .yChromaOffset = c.VK_CHROMA_LOCATION_COSITED_EVEN,
        .chromaFilter = 1, // VK_FILTER_LINEAR
        .forceExplicitReconstruction = 0,
    };

    var conversion: c.VkSamplerYcbcrConversion = null;
    const conv_res = create_ycbcr_fn(surface.device, &conv_info, null, &conversion);
    if (conv_res != c.VK_SUCCESS or conversion == null) {
        std.debug.print(
            "[Z-GRAPHICS] ERROR: getOrCreateYcbcrEntry: vkCreateSamplerYcbcrConversion failed result={d} format={d} model={d} range={d}\n",
            .{ conv_res, key.vk_format, key.ycbcr_model, key.ycbcr_range },
        );
        return null;
    }

    var ycbcr_link = c.VkSamplerYcbcrConversionInfo{
        .sType = c.VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_INFO,
        .pNext = null,
        .conversion = conversion,
    };

    // Vulkan spec requires CLAMP_TO_EDGE (2), no anisotropy, and normalized coordinates for YCbCr samplers.
    const sampler_info = std.mem.zeroInit(c.VkSamplerCreateInfo, .{
        .sType = 31,
        .pNext = &ycbcr_link,
        .magFilter = 1,
        .minFilter = 1,
        .mipmapMode = 0,
        .addressModeU = 2,
        .addressModeV = 2,
        .addressModeW = 2,
        .anisotropyEnable = 0,
        .unnormalizedCoordinates = 0,
        .compareEnable = 0,
        .compareOp = 0,
    });
    var sampler: c.VkSampler = null;
    const samp_res = c.vkCreateSampler(surface.device, &sampler_info, null, &sampler);
    if (samp_res != c.VK_SUCCESS or sampler == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: getOrCreateYcbcrEntry: vkCreateSampler failed result={d}\n", .{samp_res});
        if (destroy_ycbcr_fn) |fn_d| fn_d(surface.device, conversion, null);
        return null;
    }

    const immutable_samplers = [_]c.VkSampler{sampler};
    const bindings = [_]c.VkDescriptorSetLayoutBinding{
        .{
            .binding = 0,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
            .pImmutableSamplers = &immutable_samplers,
        },
        .{
            .binding = 1,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
            .pImmutableSamplers = null,
        },
    };
    const dsl_info = c.VkDescriptorSetLayoutCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
        .pNext = null,
        .flags = 0,
        .bindingCount = bindings.len,
        .pBindings = @as([*]const c.VkDescriptorSetLayoutBinding, @ptrCast(&bindings)),
    };
    var dsl: c.VkDescriptorSetLayout = null;
    const dsl_res = c.vkCreateDescriptorSetLayout(surface.device, &dsl_info, null, &dsl);
    if (dsl_res != c.VK_SUCCESS or dsl == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: getOrCreateYcbcrEntry: vkCreateDescriptorSetLayout failed result={d}\n", .{dsl_res});
        c.vkDestroySampler(surface.device, sampler, null);
        if (destroy_ycbcr_fn) |fn_d| fn_d(surface.device, conversion, null);
        return null;
    }

    const push_range = c.VkPushConstantRange{
        .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        .offset = 0,
        .size = @sizeOf(LayerPushConstants),
    };
    const pl_info = c.VkPipelineLayoutCreateInfo{
        .sType = 30,
        .pNext = null,
        .flags = 0,
        .setLayoutCount = 1,
        .pSetLayouts = @as(?*const anyopaque, @ptrCast(&dsl)),
        .pushConstantRangeCount = 1,
        .pPushConstantRanges = @as(?*const anyopaque, @ptrCast(&push_range)),
    };
    var pl: c.VkPipelineLayout = null;
    const pl_res = c.vkCreatePipelineLayout(surface.device, &pl_info, null, &pl);
    if (pl_res != c.VK_SUCCESS or pl == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: getOrCreateYcbcrEntry: vkCreatePipelineLayout failed result={d}\n", .{pl_res});
        c.vkDestroyDescriptorSetLayout(surface.device, dsl, null);
        c.vkDestroySampler(surface.device, sampler, null);
        if (destroy_ycbcr_fn) |fn_d| fn_d(surface.device, conversion, null);
        return null;
    }

    const idx = surface.ycbcr_cache_count;
    surface.ycbcr_cache[idx] = .{
        .key = key,
        .conversion = conversion,
        .sampler = sampler,
        .descriptor_set_layout = dsl,
        .pipeline_layout = pl,
    };
    surface.ycbcr_cache_count += 1;
    std.debug.print(
        "[Z-GRAPHICS] Created immutable YCbCr layout slot {d}/{d}: format={d} model={d} range={d}\n",
        .{ surface.ycbcr_cache_count, MAX_YCBCR_CONFIGS, key.vk_format, key.ycbcr_model, key.ycbcr_range },
    );
    return &surface.ycbcr_cache[idx];
}

pub fn destroyYcbcrCache(surface: *VulkanSurface) void {
    if (surface.device == null) return;
    const destroy_ycbcr_fn = resolveDestroyYcbcrConversion(surface.device);
    for (surface.ycbcr_cache[0..surface.ycbcr_cache_count]) |*entry| {
        if (entry.pipeline_layout != null) c.vkDestroyPipelineLayout(surface.device, entry.pipeline_layout, null);
        if (entry.descriptor_set_layout != null) c.vkDestroyDescriptorSetLayout(surface.device, entry.descriptor_set_layout, null);
        if (entry.sampler != null) c.vkDestroySampler(surface.device, entry.sampler, null);
        if (entry.conversion != null) {
            if (destroy_ycbcr_fn) |fn_d| fn_d(surface.device, entry.conversion, null);
        }
        entry.* = .{};
    }
    surface.ycbcr_cache_count = 0;
}

test "appendDMABufToken formats comma-separated list with NUL termination and no partial truncation" {
    var buf: [24]u8 = @splat(0xAA);
    var pos: usize = 0;
    try std.testing.expect(appendDMABufToken(&buf, &pos, "NV12:0x0"));
    try std.testing.expect(appendDMABufToken(&buf, &pos, "P010:0x0"));
    // Remaining space is 24 - 17 - 1 = 6 bytes, so ",AR24:0x0" (9 bytes) must not truncate mid-token
    try std.testing.expect(!appendDMABufToken(&buf, &pos, "AR24:0x0"));
    try std.testing.expect(appendDMABufToken(&buf, &pos, "NV12"));
    try std.testing.expectEqualStrings("NV12:0x0,P010:0x0,NV12", buf[0..pos]);
    try std.testing.expectEqual(@as(u8, 0), buf[pos]);
}
