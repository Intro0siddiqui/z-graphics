const std = @import("std");
const zgraphics = @import("../lib.zig");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_surface = @import("surface.zig");
const probeExternalImageExport = mod_surface.probeExternalImageExport;

pub const is_android = builtin.abi.isAndroid();

pub const platform = if (is_android)
    @import("../platform/android.zig")
else
    @import("../platform/linux.zig");

/// Upper bound for swapchain images. Drivers may report a minImageCount larger
/// than this, in which case surface creation fails instead of overflowing the
/// fixed image arrays.
pub const MAX_SWAPCHAIN_IMAGES = 8;
pub const MAX_YCBCR_CONFIGS = 8;

pub const YcbcrKey = struct {
    vk_format: c.VkFormat = 0,
    ycbcr_model: u32 = 0,
    ycbcr_range: u32 = 0,

    pub fn eql(self: YcbcrKey, other: YcbcrKey) bool {
        return self.vk_format == other.vk_format and
            self.ycbcr_model == other.ycbcr_model and
            self.ycbcr_range == other.ycbcr_range;
    }
};

pub const YcbcrEntry = struct {
    key: YcbcrKey = .{},
    conversion: c.VkSamplerYcbcrConversion = null,
    sampler: c.VkSampler = null,
    descriptor_set_layout: c.VkDescriptorSetLayout = null,
    pipeline_layout: c.VkPipelineLayout = null,
};

pub const YcbcrPipelineVariant = struct {
    key: YcbcrKey = .{},
    sig: PipelineSignature = .{},
    pipeline: c.VkPipeline = null,
    layout: c.VkPipelineLayout = null,
};

pub const ZawraVulkanContext = zgraphics.ZawraVulkanContext;

pub const VulkanSurface = struct {
    instance: c.VkInstance,
    physical_device: c.VkPhysicalDevice,
    device: c.VkDevice,
    graphics_queue: c.VkQueue,
    queue_family: u32,
    graphics_queue_family: u32 = 0,
    api_version: u32 = 0,
    surface: c.VkSurfaceKHR,
    image: c.VkImage,
    image_memory: c.VkDeviceMemory,
    image_view: c.VkImageView,
    render_pass: c.VkRenderPass,
    framebuffer: c.VkFramebuffer,
    fence: c.VkFence,
    swapchain: c.VkSwapchainKHR,
    swapchain_images: [MAX_SWAPCHAIN_IMAGES]c.VkImage,
    swapchain_format: c.VkFormat = c.VK_FORMAT_B8G8R8A8_UNORM,
    swapchain_color_space: u32 = c.VK_COLOR_SPACE_SRGB_NONLINEAR_KHR,
    image_available_semaphore: c.VkFence, // Using VkFence alias for VkSemaphore temporarily as they are both opaque pointers
    render_finished_semaphores: [MAX_SWAPCHAIN_IMAGES]c.VkSemaphore = @splat(null),
    image_count: u32,
    image_index: u32,
    external_memory_enabled: bool,
    dmabuf_enabled: bool = false,
    export_handle_type: u32 = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_OPAQUE_FD_BIT,
    drm_modifier_enabled: bool = false,
    drm_modifier: u64 = c.DRM_FORMAT_MOD_LINEAR,
    format: c.VkFormat = c.VK_FORMAT_R8G8B8A8_UNORM,
    ycbcr_enabled: bool,
    sample_rate_shading_enabled: bool = false,
    window: ?*anyopaque,
    width: u32,
    height: u32,
    present_mode: u32 = c.VK_PRESENT_MODE_MAILBOX_KHR, // 1: non-blocking present on hidden Wayland workspaces
    descriptor_pool: c.VkDescriptorPool = null,
    descriptor_set_layout: c.VkDescriptorSetLayout = null,
    ycbcr_cache: [MAX_YCBCR_CONFIGS]YcbcrEntry = @splat(.{}),
    ycbcr_cache_count: u32 = 0,
    render_pool: c.VkCommandPool = null,
    render_cmd: c.VkCommandBuffer = null,
    transfer_pool: c.VkCommandPool = null,
    transfer_cmd: c.VkCommandBuffer = null,
    current_cmd: VulkanCommandBuffer = undefined,
    msaa_samples: u32 = 1,
    msaa_color_image: c.VkImage = null,
    msaa_color_memory: c.VkDeviceMemory = null,
    msaa_color_view: c.VkImageView = null,
    msaa_depth_image: c.VkImage = null,
    msaa_depth_memory: c.VkDeviceMemory = null,
    msaa_depth_view: c.VkImageView = null,
    live_children: std.atomic.Value(u32) = std.atomic.Value(u32).init(0),

    pub fn retainChild(self: *VulkanSurface) void {
        _ = self.live_children.fetchAdd(1, .monotonic);
    }

    pub fn releaseChild(self: *VulkanSurface) void {
        const prev = self.live_children.fetchSub(1, .release);
        if (prev == 0) {
            _ = self.live_children.fetchAdd(1, .monotonic);
            std.debug.print("[Z-GRAPHICS] ERROR: VulkanSurface.releaseChild underflow\n", .{});
        }
    }
};

pub fn findMemoryType(physical_device: c.VkPhysicalDevice, type_filter: u32, properties: u32) ?u32 {
    var mem_properties: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(physical_device, &mem_properties);

    for (mem_properties.memoryTypes[0..mem_properties.memoryTypeCount], 0..) |mem_type, i| {
        if ((type_filter & (@as(u32, 1) << @intCast(i))) != 0 and (mem_type.propertyFlags & properties) == properties) {
            return @intCast(i);
        }
    }
    return null;
}

pub fn getMaxMSAASamples(physical_device: c.VkPhysicalDevice) u32 {
    var props: c.VkPhysicalDeviceProperties = std.mem.zeroes(c.VkPhysicalDeviceProperties);
    c.vkGetPhysicalDeviceProperties(physical_device, &props);
    const color_counts = props.limits.framebufferColorSampleCounts;
    if (color_counts & c.VK_SAMPLE_COUNT_4_BIT != 0) return 4;
    if (color_counts & c.VK_SAMPLE_COUNT_2_BIT != 0) return 2;
    return 1;
}

pub const CommandPoolBundle = struct {
    pool: c.VkCommandPool = null,
    cmd: c.VkCommandBuffer = null,
};

/// Creates a persistent command pool and its single primary command buffer.
/// The pool is meant to be reset as a whole with vkResetCommandPool, so
/// VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT is deliberately omitted.
pub fn createCommandPoolBundle(device: c.VkDevice, queue_family: u32) CommandPoolBundle {
    var bundle = CommandPoolBundle{};
    const pool_info = std.mem.zeroInit(c.VkCommandPoolCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
        .queueFamilyIndex = queue_family,
        .flags = 0,
    });
    if (c.vkCreateCommandPool(device, &pool_info, null, &bundle.pool) != c.VK_SUCCESS) return .{};

    const alloc_info = std.mem.zeroInit(c.VkCommandBufferAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
        .commandPool = bundle.pool,
        .level = c.VK_COMMAND_BUFFER_LEVEL_PRIMARY,
        .commandBufferCount = 1,
    });
    if (c.vkAllocateCommandBuffers(device, &alloc_info, @ptrCast(&bundle.cmd)) != c.VK_SUCCESS) {
        c.vkDestroyCommandPool(device, bundle.pool, null);
        return .{};
    }
    return bundle;
}

/// Waits for the surface fence only if GPU work is still pending.
///
/// Every submit helper leaves the fence *signaled* after waiting, so this is a
/// cheap no-op in the common case and a safety net if a future path submits
/// asynchronously.
pub fn waitFenceIfPending(surface: *VulkanSurface) void {
    if (surface.device == null or surface.fence == null) return;
    if (c.vkGetFenceStatus(surface.device, surface.fence) == c.VK_NOT_READY) {
        _ = c.vkWaitForFences(surface.device, 1, @as([*]const c.VkFence, @ptrCast(&surface.fence)), c.VK_TRUE, std.math.maxInt(u64));
    }
}

/// Submits a command buffer and blocks until it completes.
///
/// Contract: the fence is reset before submission and left *signaled* after
/// the wait. Callers may therefore rely on vkWaitForFences returning
/// immediately once this returns.
pub fn submitAndWait(surface: *VulkanSurface, cmd: c.VkCommandBuffer) bool {
    if (surface.device == null or surface.graphics_queue == null or surface.fence == null) return false;

    waitFenceIfPending(surface);
    _ = c.vkResetFences(surface.device, 1, @as([*]const c.VkFence, @ptrCast(&surface.fence)));

    const submit_info = std.mem.zeroInit(c.VkSubmitInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO,
        .commandBufferCount = 1,
        .pCommandBuffers = @as([*]const c.VkCommandBuffer, @ptrCast(&cmd)),
    });
    const submit_result = c.vkQueueSubmit(surface.graphics_queue, 1, @as([*]const c.VkSubmitInfo, @ptrCast(&submit_info)), surface.fence);
    if (submit_result != c.VK_SUCCESS) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] submitAndWait: vkQueueSubmit failed result={d}\n", .{submit_result});
        return false;
    }
    const wait_result = c.vkWaitForFences(surface.device, 1, @as([*]const c.VkFence, @ptrCast(&surface.fence)), c.VK_TRUE, std.math.maxInt(u64));
    if (wait_result != c.VK_SUCCESS and builtin.mode == .debug) {
        std.debug.print("[Z-GRAPHICS] submitAndWait: vkWaitForFences failed result={d}\n", .{wait_result});
    }
    return wait_result == c.VK_SUCCESS;
}

/// Consumes a pending image-available semaphore signal.
///
/// vkAcquireNextImageKHR signals the semaphore even when it returns
/// VK_SUBOPTIMAL_KHR. Since a binary semaphore must be unsignaled before it can
/// be passed to another acquire, an empty submit waits on it to clear it.
pub fn consumeAcquireSemaphore(surface: *VulkanSurface) void {
    if (surface.swapchain == null or surface.image_available_semaphore == null) return;
    waitFenceIfPending(surface);
    _ = c.vkResetFences(surface.device, 1, @as([*]const c.VkFence, @ptrCast(&surface.fence)));

    const wait_stage: u32 = c.VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT;
    const semaphore = surface.image_available_semaphore;
    const no_cmds = [_]c.VkCommandBuffer{null};
    const submit_info = std.mem.zeroInit(c.VkSubmitInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO,
        .waitSemaphoreCount = 1,
        .pWaitSemaphores = @as(?*const anyopaque, @ptrCast(&semaphore)),
        .pWaitDstStageMask = @as(?*const u32, @ptrCast(&wait_stage)),
        .commandBufferCount = 0,
        .pCommandBuffers = @as([*]const c.VkCommandBuffer, @ptrCast(&no_cmds)),
    });
    if (c.vkQueueSubmit(surface.graphics_queue, 1, @as([*]const c.VkSubmitInfo, @ptrCast(&submit_info)), surface.fence) == c.VK_SUCCESS) {
        _ = c.vkWaitForFences(surface.device, 1, @as([*]const c.VkFence, @ptrCast(&surface.fence)), c.VK_TRUE, std.math.maxInt(u64));
    }
}

pub const OffscreenImage = struct {
    image: c.VkImage = null,
    memory: c.VkDeviceMemory = null,
    view: c.VkImageView = null,
};

/// Creates the render target that the compositor draws into. It doubles as the
/// exportable image handed to the browser process, which is why it is created
/// with external memory when the device supports it.
///
/// `drm_modifier_enabled` is an in/out flag: it is cleared when the driver
/// rejects DRM-modifier tiling and the linear fallback is used instead.
pub fn createOffscreenImage(
    instance: c.VkInstance,
    physical_device: c.VkPhysicalDevice,
    device: c.VkDevice,
    width: u32,
    height: u32,
    external_memory_enabled: bool,
    dmabuf_enabled: bool,
    export_handle_type: u32,
    drm_modifier_enabled: *bool,
) ?OffscreenImage {
    // vkCreateImage requires a non-zero extent; fail before any Vulkan call.
    if (width == 0 or height == 0) {
        std.debug.print("[Z-GRAPHICS] createOffscreenImage: refusing zero extent {}x{}\n", .{ width, height });
        return null;
    }
    const use_external = !is_android and external_memory_enabled;
    const drm_modifiers = [_]u64{c.DRM_FORMAT_MOD_LINEAR};
    var modifier_list_info = std.mem.zeroInit(c.VkImageDrmFormatModifierListCreateInfoEXT, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_LIST_CREATE_INFO_EXT,
        .pNext = null,
        .drmFormatModifierCount = drm_modifiers.len,
        .pDrmFormatModifiers = &drm_modifiers,
    });

    var external_image_info = std.mem.zeroInit(c.VkExternalMemoryImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO,
        .pNext = null,
        .handleTypes = export_handle_type,
    });

    var tiling: u32 = c.VK_IMAGE_TILING_OPTIMAL;
    if (use_external and dmabuf_enabled) {
        if (drm_modifier_enabled.*) {
            external_image_info.pNext = &modifier_list_info;
            tiling = c.VK_IMAGE_TILING_DRM_FORMAT_MODIFIER_EXT;
        } else {
            tiling = c.VK_IMAGE_TILING_LINEAR;
        }
    }

    // Verify exportability up front instead of inferring it from vkCreateImage.
    var dedicated_only = false;
    if (use_external) {
        const probe_modifier: ?u64 = if (drm_modifier_enabled.*) c.DRM_FORMAT_MOD_LINEAR else null;
        if (probeExternalImageExport(instance, physical_device, export_handle_type, tiling, probe_modifier)) |features| {
            if (features & c.VK_EXTERNAL_MEMORY_FEATURE_EXPORTABLE_BIT == 0) {
                std.debug.print("[Z-GRAPHICS] offscreen: image is not exportable (handleType=0x{x}, features=0x{x})\n", .{ export_handle_type, features });
                return null;
            }
            dedicated_only = (features & c.VK_EXTERNAL_MEMORY_FEATURE_DEDICATED_ONLY_BIT) != 0;
        }
    }

    var image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .pNext = if (use_external) &external_image_info else null,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .extent = .{ .width = width, .height = height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .tiling = tiling,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .usage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
    });

    var result = OffscreenImage{};
    var image_create_res = c.vkCreateImage(device, &image_info, null, &result.image);
    if (image_create_res != c.VK_SUCCESS and use_external and drm_modifier_enabled.*) {
        // Fallback: DRM modifier tiling failed, try VK_IMAGE_TILING_LINEAR.
        external_image_info.pNext = null;
        image_info.tiling = c.VK_IMAGE_TILING_LINEAR;
        drm_modifier_enabled.* = false;
        image_create_res = c.vkCreateImage(device, &image_info, null, &result.image);
    }
    if (image_create_res != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] offscreen: vkCreateImage failed result={d}\n", .{image_create_res});
        return null;
    }

    var mem_requirements: c.VkMemoryRequirements = undefined;
    c.vkGetImageMemoryRequirements(device, result.image, &mem_requirements);
    const mem_type_index = findMemoryType(physical_device, mem_requirements.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse {
        c.vkDestroyImage(device, result.image, null);
        return null;
    };

    var export_alloc_info = std.mem.zeroInit(c.VkExportMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_EXPORT_MEMORY_ALLOCATE_INFO,
        .handleTypes = export_handle_type,
    });
    var dedicated_alloc_info = std.mem.zeroInit(c.VkMemoryDedicatedAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO,
        .image = result.image,
    });
    if (use_external and dedicated_only) {
        export_alloc_info.pNext = &dedicated_alloc_info;
    }

    const alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .pNext = if (use_external) &export_alloc_info else null,
        .allocationSize = mem_requirements.size,
        .memoryTypeIndex = mem_type_index,
    });

    if (c.vkAllocateMemory(device, &alloc_info, null, &result.memory) != c.VK_SUCCESS) {
        c.vkDestroyImage(device, result.image, null);
        return null;
    }
    if (c.vkBindImageMemory(device, result.image, result.memory, 0) != c.VK_SUCCESS) {
        c.vkFreeMemory(device, result.memory, null);
        c.vkDestroyImage(device, result.image, null);
        return null;
    }

    const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
        .image = result.image,
        .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
        .format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
    });
    if (c.vkCreateImageView(device, &view_info, null, &result.view) != c.VK_SUCCESS) {
        c.vkFreeMemory(device, result.memory, null);
        c.vkDestroyImage(device, result.image, null);
        return null;
    }
    return result;
}

pub fn destroyOffscreenImage(device: c.VkDevice, image: *OffscreenImage) void {
    if (image.view != null) c.vkDestroyImageView(device, image.view, null);
    if (image.memory != null) c.vkFreeMemory(device, image.memory, null);
    if (image.image != null) c.vkDestroyImage(device, image.image, null);
    image.* = .{};
}

pub const MsaaTargets = struct {
    color_image: c.VkImage = null,
    color_memory: c.VkDeviceMemory = null,
    color_view: c.VkImageView = null,
    depth_image: c.VkImage = null,
    depth_memory: c.VkDeviceMemory = null,
    depth_view: c.VkImageView = null,
};

pub fn createMsaaTargets(
    physical_device: c.VkPhysicalDevice,
    device: c.VkDevice,
    width: u32,
    height: u32,
    samples: u32,
) MsaaTargets {
    var targets = MsaaTargets{};
    // vkCreateImage requires a non-zero extent. Returning the empty targets
    // is this function's failure sentinel: callers check color_view/depth_view
    // for null and fall back to 1x (or fail) without touching Vulkan.
    if (width == 0 or height == 0) {
        std.debug.print("[Z-GRAPHICS] createMsaaTargets: refusing zero extent {}x{}\n", .{ width, height });
        return targets;
    }

    const color_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .extent = .{ .width = width, .height = height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .samples = samples,
        .tiling = c.VK_IMAGE_TILING_OPTIMAL,
        .usage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
    });
    if (c.vkCreateImage(device, &color_info, null, &targets.color_image) == c.VK_SUCCESS) {
        var mem_reqs: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(device, targets.color_image, &mem_reqs);
        const alloc_idx = findMemoryType(physical_device, mem_reqs.memoryTypeBits, c.VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT | c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse
            findMemoryType(physical_device, mem_reqs.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse {
            destroyMsaaTargets(device, &targets);
            return targets;
        };
        const alloc = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .allocationSize = mem_reqs.size,
            .memoryTypeIndex = alloc_idx,
        });
        if (c.vkAllocateMemory(device, &alloc, null, &targets.color_memory) == c.VK_SUCCESS) {
            if (c.vkBindImageMemory(device, targets.color_image, targets.color_memory, 0) != c.VK_SUCCESS) {
                destroyMsaaTargets(device, &targets);
                return targets;
            }
        } else {
            destroyMsaaTargets(device, &targets);
            return targets;
        }
        const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
            .image = targets.color_image,
            .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
            .format = c.VK_FORMAT_R8G8B8A8_UNORM,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
        });
        _ = c.vkCreateImageView(device, &view_info, null, &targets.color_view);
    }

    const depth_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .format = c.VK_FORMAT_D32_SFLOAT,
        .extent = .{ .width = width, .height = height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .samples = samples,
        .tiling = c.VK_IMAGE_TILING_OPTIMAL,
        .usage = c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
    });
    if (c.vkCreateImage(device, &depth_info, null, &targets.depth_image) == c.VK_SUCCESS) {
        var mem_reqs: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(device, targets.depth_image, &mem_reqs);
        const alloc_idx = findMemoryType(physical_device, mem_reqs.memoryTypeBits, c.VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT | c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse
            findMemoryType(physical_device, mem_reqs.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse {
            destroyMsaaTargets(device, &targets);
            return targets;
        };
        const alloc = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .allocationSize = mem_reqs.size,
            .memoryTypeIndex = alloc_idx,
        });
        if (c.vkAllocateMemory(device, &alloc, null, &targets.depth_memory) == c.VK_SUCCESS) {
            if (c.vkBindImageMemory(device, targets.depth_image, targets.depth_memory, 0) != c.VK_SUCCESS) {
                destroyMsaaTargets(device, &targets);
                return targets;
            }
        } else {
            destroyMsaaTargets(device, &targets);
            return targets;
        }
        const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
            .image = targets.depth_image,
            .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
            .format = c.VK_FORMAT_D32_SFLOAT,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_DEPTH_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
        });
        _ = c.vkCreateImageView(device, &view_info, null, &targets.depth_view);
    }

    return targets;
}

pub fn destroyMsaaTargets(device: c.VkDevice, targets: *MsaaTargets) void {
    if (targets.depth_view != null) c.vkDestroyImageView(device, targets.depth_view, null);
    if (targets.depth_memory != null) c.vkFreeMemory(device, targets.depth_memory, null);
    if (targets.depth_image != null) c.vkDestroyImage(device, targets.depth_image, null);
    if (targets.color_view != null) c.vkDestroyImageView(device, targets.color_view, null);
    if (targets.color_memory != null) c.vkFreeMemory(device, targets.color_memory, null);
    if (targets.color_image != null) c.vkDestroyImage(device, targets.color_image, null);
    targets.* = .{};
}

pub fn createOffscreenFramebuffer(
    device: c.VkDevice,
    render_pass: c.VkRenderPass,
    color_view: c.VkImageView,
    width: u32,
    height: u32,
    msaa_color_view: c.VkImageView,
    msaa_depth_view: c.VkImageView,
) c.VkFramebuffer {
    // vkCreateFramebuffer requires a non-zero extent; null is this function's
    // failure sentinel and every caller already handles it.
    if (width == 0 or height == 0) {
        std.debug.print("[Z-GRAPHICS] createOffscreenFramebuffer: refusing zero extent {}x{}\n", .{ width, height });
        return null;
    }
    var attachments: [3]c.VkImageView = undefined;
    var attachment_count: u32 = undefined;
    if (msaa_color_view != null and msaa_depth_view != null) {
        attachments[0] = msaa_color_view;
        attachments[1] = color_view;
        attachments[2] = msaa_depth_view;
        attachment_count = 3;
    } else {
        attachments[0] = color_view;
        attachment_count = 1;
    }
    const framebuffer_info = std.mem.zeroInit(c.VkFramebufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
        .renderPass = render_pass,
        .attachmentCount = attachment_count,
        .pAttachments = @as([*]const c.VkImageView, @ptrCast(&attachments)),
        .width = width,
        .height = height,
        .layers = 1,
    });
    var framebuffer: c.VkFramebuffer = null;
    if (c.vkCreateFramebuffer(device, &framebuffer_info, null, &framebuffer) != c.VK_SUCCESS) return null;
    return framebuffer;
}

pub fn createMainRenderPass(device: c.VkDevice, msaa_samples: u32) c.VkRenderPass {
    // The render pass is always built for the offscreen image format. The
    // swapchain format is only used by the presentation blit, so a format
    // change on resize no longer invalidates the render pass.
    const render_pass_format: c.VkFormat = c.VK_FORMAT_R8G8B8A8_UNORM;
    const render_pass_final_layout: u32 = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;

    var render_attachments: [3]c.VkAttachmentDescription = undefined;
    var render_attachment_count: u32 = undefined;
    var subpass: c.VkSubpassDescription = undefined;
    var color_attachment_ref: c.VkAttachmentReference = undefined;
    var depth_attachment_ref: c.VkAttachmentReference = undefined;
    var resolve_attachment_ref: c.VkAttachmentReference = undefined;

    if (msaa_samples > 1) {
        render_attachment_count = 3;
        render_attachments[0] = std.mem.zeroInit(c.VkAttachmentDescription, .{
            .format = render_pass_format,
            .samples = msaa_samples,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .finalLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
        });
        render_attachments[1] = std.mem.zeroInit(c.VkAttachmentDescription, .{
            .format = render_pass_format,
            .samples = 1,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
            .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .finalLayout = render_pass_final_layout,
        });
        render_attachments[2] = std.mem.zeroInit(c.VkAttachmentDescription, .{
            .format = c.VK_FORMAT_D32_SFLOAT,
            .samples = msaa_samples,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .finalLayout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
        });

        color_attachment_ref = .{ .attachment = 0, .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
        resolve_attachment_ref = .{ .attachment = 1, .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
        depth_attachment_ref = .{ .attachment = 2, .layout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL };
        subpass = std.mem.zeroInit(c.VkSubpassDescription, .{
            .pipelineBindPoint = c.VK_PIPELINE_BIND_POINT_GRAPHICS,
            .colorAttachmentCount = 1,
            .pColorAttachments = @as([*]const c.VkAttachmentReference, @ptrCast(&color_attachment_ref)),
            .pResolveAttachments = @as(?*const c.VkAttachmentReference, @ptrCast(&resolve_attachment_ref)),
            .pDepthStencilAttachment = @as(?*const c.VkAttachmentReference, @ptrCast(&depth_attachment_ref)),
        });
    } else {
        render_attachment_count = 1;
        render_attachments[0] = std.mem.zeroInit(c.VkAttachmentDescription, .{
            .format = render_pass_format,
            .samples = 1,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
            .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .finalLayout = render_pass_final_layout,
        });
        color_attachment_ref = .{ .attachment = 0, .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
        subpass = std.mem.zeroInit(c.VkSubpassDescription, .{
            .pipelineBindPoint = c.VK_PIPELINE_BIND_POINT_GRAPHICS,
            .colorAttachmentCount = 1,
            .pColorAttachments = @as([*]const c.VkAttachmentReference, @ptrCast(&color_attachment_ref)),
        });
    }

    const render_pass_info = std.mem.zeroInit(c.VkRenderPassCreateInfo, .{
        .sType = 38,
        .attachmentCount = render_attachment_count,
        .pAttachments = @as([*]const c.VkAttachmentDescription, @ptrCast(&render_attachments)),
        .subpassCount = 1,
        .pSubpasses = @as([*]const c.VkSubpassDescription, @ptrCast(&subpass)),
    });

    var render_pass: c.VkRenderPass = null;
    if (c.vkCreateRenderPass(device, &render_pass_info, null, &render_pass) != c.VK_SUCCESS) {
        return null;
    }
    return render_pass;
}

pub const VulkanBuffer = struct { buffer: c.VkBuffer, memory: c.VkDeviceMemory, size: usize };

pub const LayerState = struct {
    layer_id: u32 = 0,
    x: f32 = 0,
    y: f32 = 0,
    width: f32 = 0,
    height: f32 = 0,
    opacity: f32 = 1.0,
    active: bool = false,
};

pub const LayerPushConstants = extern struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,
    opacity: f32,
    _pad: [3]f32 = .{ 0, 0, 0 },
};

pub const VulkanCommandBuffer = struct {
    cmd: c.VkCommandBuffer,
    pool: c.VkCommandPool,
    surface: *VulkanSurface,
    render_pass_began: bool,
    pipeline_layout: c.VkPipelineLayout = null,
    active_pipeline: ?*VulkanPipeline = null,
    active_standard_pipeline: c.VkPipeline = null,
    active_standard_layout: c.VkPipelineLayout = null,
    active_ycbcr_key: ?YcbcrKey = null,
    current_layer: LayerState = .{},
    current_descriptor_set: c.VkDescriptorSet = null,
    last_descriptor_set: c.VkDescriptorSet = null,
    last_bound_buffers: [16]?*VulkanBuffer = @splat(null),
    last_bound_offsets: [16]u64 = @splat(0),
    // Render pass currently begun on this command buffer, if any. Set by the
    // begin sites (cmdClearColor/cmdClearAttachments, cmdBindFramebuffer,
    // MRT/stencil begins) so cmdBindPipeline can tell whether a pipeline is
    // compatible with the active pass after ZG_SetMSAA swapped
    // surface.render_pass/msaa_samples. The samples/format fields describe
    // that pass's attachments (depth_format 0 = no depth attachment).
    active_render_pass: c.VkRenderPass = null,
    active_samples: u32 = 1,
    active_color_format: c.VkFormat = 0,
    active_depth_format: c.VkFormat = 0,
    active_color_attachment_count: u32 = 1,
    has_active_render_pass: bool = false,
};

pub const PipelineSignature = struct {
    samples: u32 = 1,
    color_format: c.VkFormat = c.VK_FORMAT_R8G8B8A8_UNORM,
    depth_format: c.VkFormat = 0,
    color_attachment_count: u32 = 1,

    pub fn eql(self: PipelineSignature, other: PipelineSignature) bool {
        return self.samples == other.samples and
            self.color_format == other.color_format and
            self.depth_format == other.depth_format and
            self.color_attachment_count == other.color_attachment_count;
    }
};

pub const PipelineVariant = struct {
    signature: PipelineSignature,
    render_pass: c.VkRenderPass,
    pipeline: c.VkPipeline,
};

pub const VulkanPipeline = struct {
    pipeline: c.VkPipeline,
    layout: c.VkPipelineLayout,
    // Creation snapshot used for lazy variant compilation in cmdBindPipeline:
    // a Vulkan pipeline is only compatible with render passes whose attachment
    // signature (samples, color format, depth format, color attachment count)
    // matches the one it was created against. ZG_SetMSAA, offscreen FBOs, and
    // MRT passes change that signature, so the stored SPIR-V/blend/vertex
    // state below lets cmdBindPipeline compile a matching VkPipeline (reusing
    // `layout`, which is render-pass independent) and cache all compiled
    // variants in `variants` until destroyPipeline tears them down together
    // after vkDeviceWaitIdle.
    // vert_spirv/frag_spirv are owned copies (page_allocator), freed by
    // destroyPipeline; null means the pipeline cannot be rebuilt.
    surface: ?*VulkanSurface = null,
    render_pass: c.VkRenderPass = null,
    msaa_samples: u32 = 1,
    color_format: c.VkFormat = c.VK_FORMAT_R8G8B8A8_UNORM,
    depth_format: c.VkFormat = 0,
    color_attachment_count: u32 = 1,
    variants: std.ArrayListUnmanaged(PipelineVariant) = .empty,
    ycbcr_variants: [MAX_YCBCR_CONFIGS]YcbcrPipelineVariant = @splat(.{}),
    ycbcr_variant_count: u32 = 0,
    blend_enable: u32 = 0,
    src_color_blend_factor: u32 = 0,
    dst_color_blend_factor: u32 = 0,
    color_blend_op: u32 = 0,
    src_alpha_blend_factor: u32 = 0,
    dst_alpha_blend_factor: u32 = 0,
    alpha_blend_op: u32 = 0,
    vertex_bindings: [16]c.VkVertexInputBindingDescription = undefined,
    vertex_attributes: [16]c.VkVertexInputAttributeDescription = undefined,
    binding_count: u32 = 0,
    attribute_count: u32 = 0,
    stencil: bool = false,
    vert_spirv: ?[]u8 = null,
    frag_spirv: ?[]u8 = null,

    pub fn activeSignature(self: *const VulkanPipeline) PipelineSignature {
        return .{
            .samples = self.msaa_samples,
            .color_format = self.color_format,
            .depth_format = self.depth_format,
            .color_attachment_count = self.color_attachment_count,
        };
    }

    /// Searches cached variants for `target_sig`. On a hit, swaps the cached
    /// variant into the active fields (stashing the previously active variant
    /// in its slot) so no handle is duplicated or destroyed mid-command-buffer.
    pub fn activateCachedVariant(self: *VulkanPipeline, target_sig: PipelineSignature) bool {
        for (self.variants.items) |*variant| {
            if (variant.signature.eql(target_sig)) {
                const prev = PipelineVariant{
                    .signature = self.activeSignature(),
                    .render_pass = self.render_pass,
                    .pipeline = self.pipeline,
                };
                self.pipeline = variant.pipeline;
                self.render_pass = variant.render_pass;
                self.msaa_samples = variant.signature.samples;
                self.color_format = variant.signature.color_format;
                self.depth_format = variant.signature.depth_format;
                self.color_attachment_count = variant.signature.color_attachment_count;
                variant.* = prev;
                return true;
            }
        }
        return false;
    }

    /// Stashes the current active handle in `variants` (without destroying it)
    /// and promotes `new_pipeline` for `target_sig` to the active slot.
    pub fn installVariant(
        self: *VulkanPipeline,
        allocator: std.mem.Allocator,
        target_sig: PipelineSignature,
        target_render_pass: c.VkRenderPass,
        new_pipeline: c.VkPipeline,
    ) !void {
        if (self.pipeline != null) {
            try self.variants.append(allocator, .{
                .signature = self.activeSignature(),
                .render_pass = self.render_pass,
                .pipeline = self.pipeline,
            });
        }
        self.pipeline = new_pipeline;
        self.render_pass = target_render_pass;
        self.msaa_samples = target_sig.samples;
        self.color_format = target_sig.color_format;
        self.depth_format = target_sig.depth_format;
        self.color_attachment_count = target_sig.color_attachment_count;
    }
};

pub const StorageBinding = extern struct {
    binding: u32,
    descriptor_type: u32,
};

pub const VulkanComputePipeline = struct {
    pipeline: c.VkPipeline,
    layout: c.VkPipelineLayout,
    descriptor_set_layout: c.VkDescriptorSetLayout,
    descriptor_set: c.VkDescriptorSet,
    surface: *VulkanSurface,
};

pub const VulkanTexture = struct {
    image: c.VkImage,
    memory: c.VkDeviceMemory,
    extra_memories: [3]c.VkDeviceMemory = .{ null, null, null },
    view: c.VkImageView,
    width: u32,
    height: u32,
    sampler: c.VkSampler,
    descriptor_set: c.VkDescriptorSet,
    ycbcr_conversion: c.VkSamplerYcbcrConversion = null,
    ycbcr_key: ?YcbcrKey = null,
    format: zgraphics.ZawraGraphicsTextureFormat = .R8G8B8A8_Unorm,
    // Actual VkFormat the image/view were created with. createTexture and
    // createYUVTexture always use R8G8B8A8_UNORM; imported textures carry
    // the format negotiated at import (e.g. B8G8R8A8_UNORM for dma-buf).
    // createOffscreenRenderPass uses this instead of assuming RGBA8, so a
    // non-RGBA texture used as a color attachment gets a matching pass.
    vk_format: c.VkFormat = c.VK_FORMAT_R8G8B8A8_UNORM,
};

pub const VulkanShaderModule = struct {
    module: c.VkShaderModule,
    // Owned copy of the SPIR-V passed to ZG_CreateShaderModule
    // (page_allocator), freed by destroyShaderModulePublic. Pipelines
    // created from this module copy it again so they can be rebuilt after
    // ZG_SetMSAA even if the caller destroys the shader module first.
    spirv_owned: ?[]u8 = null,
};

pub const VulkanTimerQuery = struct {
    query_pool: c.VkQueryPool,
    timestamp_period_ns: f64,
    timestamp_valid_bits: u32,
    result_buffer: c.VkBuffer,
    result_memory: c.VkDeviceMemory,
};

pub const MRTSurface = struct {
    surface: *VulkanSurface,
    render_pass: c.VkRenderPass,
    framebuffer: c.VkFramebuffer,
    color_images: [8]c.VkImage,
    color_memories: [8]c.VkDeviceMemory,
    color_views: [8]c.VkImageView,
    depth_image: c.VkImage,
    depth_memory: c.VkDeviceMemory,
    depth_view: c.VkImageView,
    attachment_count: u32,
    width: u32,
    height: u32,
    cmd_pool: c.VkCommandPool,
    cmd_buffer: c.VkCommandBuffer,
    began: bool,
};

pub const StencilSurface = struct {
    surface: *VulkanSurface,
    render_pass: c.VkRenderPass,
    framebuffer: c.VkFramebuffer,
    color_image: c.VkImage,
    color_memory: c.VkDeviceMemory,
    color_view: c.VkImageView,
    depth_image: c.VkImage,
    depth_memory: c.VkDeviceMemory,
    depth_view: c.VkImageView,
    write_pipeline: c.VkPipeline,
    write_pipeline_layout: c.VkPipelineLayout,
    write_dsl: c.VkDescriptorSetLayout,
    test_pipeline: c.VkPipeline,
    test_pipeline_layout: c.VkPipelineLayout,
    test_dsl: c.VkDescriptorSetLayout,
    width: u32,
    height: u32,
    cmd_pool: c.VkCommandPool,
    cmd_buffer: c.VkCommandBuffer,
    sampler: c.VkSampler,
    descriptor_set: c.VkDescriptorSet,
    began: bool,
};

pub const Renderbuffer = struct {
    image: c.VkImage,
    memory: c.VkDeviceMemory,
    image_view: c.VkImageView,
    format: c.VkFormat,
    width: u32,
    height: u32,
};

pub const Framebuffer = struct {
    framebuffer: c.VkFramebuffer,
    render_pass: c.VkRenderPass = null,
    color_attachment: ?*VulkanTexture,
    depth_stencil_attachment: ?*Renderbuffer,
    width: u32,
    height: u32,
};
