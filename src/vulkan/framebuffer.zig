const std = @import("std");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_types = @import("types.zig");
const VulkanSurface = mod_types.VulkanSurface;
const findMemoryType = mod_types.findMemoryType;
const VulkanCommandBuffer = mod_types.VulkanCommandBuffer;
const Framebuffer = mod_types.Framebuffer;
const Renderbuffer = mod_types.Renderbuffer;
const VulkanTexture = mod_types.VulkanTexture;

pub fn createRenderbuffer(surface: *VulkanSurface, format: u32, width: u32, height: u32) ?*Renderbuffer {
    if (builtin.os.tag != .linux) return null;

    // Renderbuffers are also bound as depth/stencil attachments (see
    // createOffscreenRenderPass), so depth/stencil formats must be created
    // with depth-stencil usage and aspect instead of color ones. Formats are
    // Vulkan VkFormat values: 124=D16_UNORM, 126=D32_SFLOAT,
    // 127=S8_UINT, 128=D16_UNORM_S8_UINT, 129=D24_UNORM_S8_UINT,
    // 130=D32_SFLOAT_S8_UINT (only some have named constants in c_abi.zig).
    const has_depth = format == 124 or format == c.VK_FORMAT_D32_SFLOAT or format == 128 or format == c.VK_FORMAT_D24_UNORM_S8_UINT or format == c.VK_FORMAT_D32_SFLOAT_S8_UINT;
    const has_stencil = format == 127 or format == 128 or format == c.VK_FORMAT_D24_UNORM_S8_UINT or format == c.VK_FORMAT_D32_SFLOAT_S8_UINT;
    const is_depth_stencil = has_depth or has_stencil;
    const aspect_mask: u32 = if (has_depth and has_stencil)
        c.VK_IMAGE_ASPECT_DEPTH_BIT | c.VK_IMAGE_ASPECT_STENCIL_BIT
    else if (has_depth)
        c.VK_IMAGE_ASPECT_DEPTH_BIT
    else if (has_stencil)
        c.VK_IMAGE_ASPECT_STENCIL_BIT
    else
        c.VK_IMAGE_ASPECT_COLOR_BIT;
    const usage: u32 = if (is_depth_stencil)
        @as(u32, c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT)
    else
        @as(u32, c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT);

    const image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .extent = .{ .width = width, .height = height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .format = format,
        .tiling = c.VK_IMAGE_TILING_OPTIMAL,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .usage = usage,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
    });

    var image: c.VkImage = null;
    if (c.vkCreateImage(surface.device, &image_info, null, &image) != c.VK_SUCCESS) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createRenderbuffer: vkCreateImage failed\n", .{});
        return null;
    }

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetImageMemoryRequirements(surface.device, image, &mem_reqs);

    const mem_type_index = findMemoryType(surface.physical_device, mem_reqs.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse {
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = mem_type_index,
    });

    var memory: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(surface.device, &alloc_info, null, &memory) != c.VK_SUCCESS) {
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }
    if (c.vkBindImageMemory(surface.device, image, memory, 0) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
        .image = image,
        .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
        .format = format,
        .subresourceRange = .{ .aspectMask = aspect_mask, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
    });

    var view: c.VkImageView = null;
    if (c.vkCreateImageView(surface.device, &view_info, null, &view) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const rb = std.heap.page_allocator.create(Renderbuffer) catch {
        c.vkDestroyImageView(surface.device, view, null);
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };
    rb.* = .{ .image = image, .memory = memory, .image_view = view, .format = format, .width = width, .height = height };

    if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createRenderbuffer: {}x{} format={d}\n", .{ width, height, format });
    surface.retainChild();
    return rb;
}

pub fn destroyRenderbuffer(surface: *VulkanSurface, renderbuffer: *Renderbuffer) void {
    if (renderbuffer.image_view != null) c.vkDestroyImageView(surface.device, renderbuffer.image_view, null);
    if (renderbuffer.memory != null) c.vkFreeMemory(surface.device, renderbuffer.memory, null);
    if (renderbuffer.image != null) c.vkDestroyImage(surface.device, renderbuffer.image, null);
    std.heap.page_allocator.destroy(renderbuffer);
    surface.releaseChild();
}

fn createOffscreenRenderPass(
    device: c.VkDevice,
    color_attachment: ?*VulkanTexture,
    depth_stencil_attachment: ?*Renderbuffer,
) c.VkRenderPass {
    var attachments: [2]c.VkAttachmentDescription = undefined;
    var count: u32 = 0;
    var color_ref: c.VkAttachmentReference = undefined;
    var has_color = false;
    var depth_ref: c.VkAttachmentReference = undefined;
    var has_depth = false;

    if (color_attachment) |tex| {
        // Use the VkFormat the texture was actually created/imported with
        // (recorded in VulkanTexture.vk_format), not an assumed RGBA8:
        // imported dma-buf textures can be B8G8R8A8_UNORM, and a render
        // pass describing a different format than the image view is a
        // validation error. vk_format==0 (never recorded) falls back to
        // the R8G8B8A8_UNORM that ZG_CreateTexture always creates.
        attachments[count] = .{
            .flags = 0,
            .format = if (tex.vk_format != 0) tex.vk_format else c.VK_FORMAT_R8G8B8A8_UNORM,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
            .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .finalLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
        };
        color_ref = .{ .attachment = count, .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
        has_color = true;
        count += 1;
    }
    if (depth_stencil_attachment) |rb| {
        attachments[count] = .{
            .flags = 0,
            .format = if (rb.format != 0) rb.format else c.VK_FORMAT_D24_UNORM_S8_UINT,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
            .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .finalLayout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
        };
        depth_ref = .{ .attachment = count, .layout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL };
        has_depth = true;
        count += 1;
    }
    if (count == 0) return null;

    var subpass = std.mem.zeroes(c.VkSubpassDescription);
    subpass.pipelineBindPoint = c.VK_PIPELINE_BIND_POINT_GRAPHICS;
    subpass.colorAttachmentCount = if (has_color) 1 else 0;
    if (has_color) {
        subpass.pColorAttachments = @as([*]const c.VkAttachmentReference, @ptrCast(&color_ref));
    }
    if (has_depth) {
        subpass.pDepthStencilAttachment = &depth_ref;
    }
    const rp_info = std.mem.zeroInit(c.VkRenderPassCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO,
        .attachmentCount = count,
        .pAttachments = @as([*]const c.VkAttachmentDescription, @ptrCast(&attachments)),
        .subpassCount = 1,
        .pSubpasses = @as([*]const c.VkSubpassDescription, @ptrCast(&subpass)),
    });
    var rp: c.VkRenderPass = null;
    if (c.vkCreateRenderPass(device, &rp_info, null, &rp) != c.VK_SUCCESS) return null;
    return rp;
}

// --- Framebuffer ---

pub fn createFramebuffer(surface: *VulkanSurface, color_texture: ?*VulkanTexture, width: u32, height: u32, depth_stencil_rb: ?*Renderbuffer) ?*Framebuffer {
    if (builtin.os.tag != .linux) return null;

    var attachments: [2]c.VkImageView = undefined;
    var attachment_count: u32 = 0;

    if (color_texture) |tex| {
        attachments[attachment_count] = tex.view;
        attachment_count += 1;
    }
    if (depth_stencil_rb) |rb| {
        attachments[attachment_count] = rb.image_view;
        attachment_count += 1;
    }

    if (attachment_count == 0) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createFramebuffer: no attachments provided\n", .{});
        return null;
    }

    const fb_render_pass = createOffscreenRenderPass(surface.device, color_texture, depth_stencil_rb) orelse {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createFramebuffer: createOffscreenRenderPass failed\n", .{});
        return null;
    };

    const fb_info = std.mem.zeroInit(c.VkFramebufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
        .renderPass = fb_render_pass,
        .attachmentCount = attachment_count,
        .pAttachments = @as([*]const c.VkImageView, @ptrCast(&attachments)),
        .width = width,
        .height = height,
        .layers = 1,
    });

    var framebuffer: c.VkFramebuffer = null;
    if (c.vkCreateFramebuffer(surface.device, &fb_info, null, &framebuffer) != c.VK_SUCCESS) {
        c.vkDestroyRenderPass(surface.device, fb_render_pass, null);
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createFramebuffer: vkCreateFramebuffer failed\n", .{});
        return null;
    }

    const fb = std.heap.page_allocator.create(Framebuffer) catch {
        c.vkDestroyFramebuffer(surface.device, framebuffer, null);
        c.vkDestroyRenderPass(surface.device, fb_render_pass, null);
        return null;
    };
    fb.* = .{ .framebuffer = framebuffer, .render_pass = fb_render_pass, .color_attachment = color_texture, .depth_stencil_attachment = depth_stencil_rb, .width = width, .height = height };

    if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createFramebuffer: {}x{} attachments={d}\n", .{ width, height, attachment_count });
    surface.retainChild();
    return fb;
}

pub fn destroyFramebuffer(surface: *VulkanSurface, framebuffer: *Framebuffer) void {
    // The framebuffer/render pass may still be referenced by an in-flight
    // command buffer; drain the device first, matching rebuildFramebuffer
    // and destroySurface in this codebase.
    if (surface.device != null) _ = c.vkDeviceWaitIdle(surface.device);
    if (framebuffer.framebuffer != null) c.vkDestroyFramebuffer(surface.device, framebuffer.framebuffer, null);
    if (framebuffer.render_pass != null) c.vkDestroyRenderPass(surface.device, framebuffer.render_pass, null);
    std.heap.page_allocator.destroy(framebuffer);
    surface.releaseChild();
}

pub fn cmdBindFramebuffer(surface: *VulkanSurface, cmd: *VulkanCommandBuffer, framebuffer: *Framebuffer) void {
    if (builtin.os.tag != .linux) return;
    if (cmd.render_pass_began) {
        c.vkCmdEndRenderPass(cmd.cmd);
        cmd.render_pass_began = false;
        cmd.has_active_render_pass = false;
        cmd.active_render_pass = null;
    }

    // clearValueCount must match the attachment count of the render pass
    // actually begun below. When falling back to surface.render_pass that
    // pass has 3 attachments with MSAA (color, resolve, depth) or 1 without,
    // mirroring cmdClearColor in command.zig.
    var clear_values: [3]c.VkClearValue = undefined;
    var clear_count: u32 = 0;
    if (framebuffer.render_pass == null and surface.msaa_samples > 1) {
        clear_values[0] = .{ .color = .{ .float32 = .{ 0, 0, 0, 0 } } };
        clear_values[1] = .{ .color = .{ .float32 = .{ 0, 0, 0, 0 } } };
        clear_values[2] = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } };
        clear_count = 3;
    } else if (framebuffer.render_pass == null) {
        clear_values[0] = .{ .color = .{ .float32 = .{ 0, 0, 0, 0 } } };
        clear_count = 1;
    } else {
        if (framebuffer.color_attachment != null) {
            clear_values[clear_count] = .{ .color = .{ .float32 = .{ 0, 0, 0, 0 } } };
            clear_count += 1;
        }
        if (framebuffer.depth_stencil_attachment != null) {
            clear_values[clear_count] = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } };
            clear_count += 1;
        }
    }
    // Attachment signature of the pass actually begun, for cmdBindPipeline's
    // lazy rebuild check. Own offscreen passes are always 1x with the color
    // texture's recorded format and the renderbuffer's depth format; the
    // surface fallback mirrors createMainRenderPass (R8G8B8A8 color, D32
    // depth only when MSAA is on).
    const active_rp = if (framebuffer.render_pass != null) framebuffer.render_pass else surface.render_pass;
    const active_samples: u32 = if (framebuffer.render_pass != null) 1 else surface.msaa_samples;
    const active_color_format: c.VkFormat = if (framebuffer.render_pass != null)
        (if (framebuffer.color_attachment) |t| (if (t.vk_format != 0) t.vk_format else c.VK_FORMAT_R8G8B8A8_UNORM) else 0)
    else
        c.VK_FORMAT_R8G8B8A8_UNORM;
    const active_depth_format: c.VkFormat = if (framebuffer.render_pass != null)
        (if (framebuffer.depth_stencil_attachment) |rb| rb.format else 0)
    else if (surface.msaa_samples > 1)
        c.VK_FORMAT_D32_SFLOAT
    else
        0;
    const active_color_attachment_count: u32 = if (framebuffer.render_pass != null)
        (if (framebuffer.color_attachment != null) @as(u32, 1) else 0)
    else
        1;
    const begin_info = std.mem.zeroInit(c.VkRenderPassBeginInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
        .renderPass = active_rp,
        .framebuffer = framebuffer.framebuffer,
        .renderArea = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = framebuffer.width, .height = framebuffer.height } },
        .clearValueCount = clear_count,
        .pClearValues = @as([*]const c.VkClearValue, @ptrCast(&clear_values)),
    });
    c.vkCmdBeginRenderPass(cmd.cmd, &begin_info, c.VK_SUBPASS_CONTENTS_INLINE);
    cmd.render_pass_began = true;
    cmd.active_render_pass = active_rp;
    cmd.active_samples = active_samples;
    cmd.active_color_format = active_color_format;
    cmd.active_depth_format = active_depth_format;
    cmd.active_color_attachment_count = active_color_attachment_count;
    cmd.has_active_render_pass = true;

    const viewport = c.VkViewport{ .x = 0, .y = 0, .width = @floatFromInt(framebuffer.width), .height = @floatFromInt(framebuffer.height), .minDepth = 0, .maxDepth = 1 };
    c.vkCmdSetViewport(cmd.cmd, 0, 1, @as([*]const c.VkViewport, @ptrCast(&viewport)));
    const scissor = c.VkRect2D{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = framebuffer.width, .height = framebuffer.height } };
    c.vkCmdSetScissor(cmd.cmd, 0, 1, @as([*]const c.VkRect2D, @ptrCast(&scissor)));

    if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] cmdBindFramebuffer: {}x{}\n", .{ framebuffer.width, framebuffer.height });
}

pub fn rebuildFramebuffer(
    surface: *VulkanSurface,
    framebuffer: *Framebuffer,
    color_attachment: ?*VulkanTexture,
    depth_stencil_attachment: ?*Renderbuffer,
) bool {
    if (builtin.os.tag != .linux) return false;
    if (surface.device == null) return false;

    var attachments: [2]c.VkImageView = undefined;
    var attachment_count: u32 = 0;

    if (color_attachment) |tex| {
        attachments[attachment_count] = tex.view;
        attachment_count += 1;
    }
    if (depth_stencil_attachment) |rb| {
        attachments[attachment_count] = rb.image_view;
        attachment_count += 1;
    }

    if (attachment_count == 0) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] rebuildFramebuffer: no attachments provided\n", .{});
        return false;
    }

    const new_rp = createOffscreenRenderPass(surface.device, color_attachment, depth_stencil_attachment) orelse {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] rebuildFramebuffer: createOffscreenRenderPass failed\n", .{});
        return false;
    };

    const fb_info = std.mem.zeroInit(c.VkFramebufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
        .renderPass = new_rp,
        .attachmentCount = attachment_count,
        .pAttachments = @as([*]const c.VkImageView, @ptrCast(&attachments)),
        .width = framebuffer.width,
        .height = framebuffer.height,
        .layers = 1,
    });

    var new_fb: c.VkFramebuffer = null;
    if (c.vkCreateFramebuffer(surface.device, &fb_info, null, &new_fb) != c.VK_SUCCESS) {
        c.vkDestroyRenderPass(surface.device, new_rp, null);
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] rebuildFramebuffer: vkCreateFramebuffer failed\n", .{});
        return false;
    }

    if (framebuffer.framebuffer != null or framebuffer.render_pass != null) {
        _ = c.vkDeviceWaitIdle(surface.device);
        if (framebuffer.framebuffer != null) c.vkDestroyFramebuffer(surface.device, framebuffer.framebuffer, null);
        if (framebuffer.render_pass != null) c.vkDestroyRenderPass(surface.device, framebuffer.render_pass, null);
    }

    framebuffer.framebuffer = new_fb;
    framebuffer.render_pass = new_rp;
    framebuffer.color_attachment = color_attachment;
    framebuffer.depth_stencil_attachment = depth_stencil_attachment;
    return true;
}

pub fn framebufferAttachTexture(surface: *VulkanSurface, framebuffer: *Framebuffer, attachment: u32, texture: *VulkanTexture, mip_level: u32) bool {
    _ = attachment;
    _ = mip_level;
    return rebuildFramebuffer(surface, framebuffer, texture, framebuffer.depth_stencil_attachment);
}

pub fn framebufferAttachRenderbuffer(surface: *VulkanSurface, framebuffer: *Framebuffer, attachment: u32, renderbuffer: *Renderbuffer) bool {
    _ = attachment;
    return rebuildFramebuffer(surface, framebuffer, framebuffer.color_attachment, renderbuffer);
}
