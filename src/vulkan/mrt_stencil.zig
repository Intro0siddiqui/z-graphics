const std = @import("std");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_types = @import("types.zig");
const MRTSurface = mod_types.MRTSurface;
const waitFenceIfPending = mod_types.waitFenceIfPending;
const submitAndWait = mod_types.submitAndWait;
const VulkanSurface = mod_types.VulkanSurface;
const findMemoryType = mod_types.findMemoryType;
const VulkanPipeline = mod_types.VulkanPipeline;
const VulkanCommandBuffer = mod_types.VulkanCommandBuffer;
const StencilSurface = mod_types.StencilSurface;
const Renderbuffer = mod_types.Renderbuffer;
const mod_pipeline = @import("pipeline.zig");
const createShaderModule = mod_pipeline.createShaderModule;

pub fn createMRTSurface(surface: *VulkanSurface, width: u32, height: u32, attachment_count: u32) ?*MRTSurface {
    if (builtin.os.tag != .linux) return null;
    const count = @min(attachment_count, @as(u32, 8));
    if (count == 0) return null;

    var color_images: [8]c.VkImage = @splat(null);
    var color_memories: [8]c.VkDeviceMemory = @splat(null);
    var color_views: [8]c.VkImageView = @splat(null);

    for (0..count) |i| {
        const image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
            .imageType = c.VK_IMAGE_TYPE_2D,
            .format = c.VK_FORMAT_R8G8B8A8_UNORM,
            .extent = .{ .width = width, .height = height, .depth = 1 },
            .mipLevels = 1,
            .arrayLayers = 1,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
            .tiling = c.VK_IMAGE_TILING_OPTIMAL,
            .usage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT,
            .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        });
        if (c.vkCreateImage(surface.device, &image_info, null, &color_images[i]) != c.VK_SUCCESS) return null;

        var mem_reqs: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(surface.device, color_images[i], &mem_reqs);
        const mem_type = findMemoryType(surface.physical_device, mem_reqs.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse return null;
        const alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = mem_reqs.size, .memoryTypeIndex = mem_type });
        if (c.vkAllocateMemory(surface.device, &alloc_info, null, &color_memories[i]) != c.VK_SUCCESS) return null;
        _ = c.vkBindImageMemory(surface.device, color_images[i], color_memories[i], 0);

        const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
            .image = color_images[i],
            .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
            .format = c.VK_FORMAT_R8G8B8A8_UNORM,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
        });
        if (c.vkCreateImageView(surface.device, &view_info, null, &color_views[i]) != c.VK_SUCCESS) return null;
    }

    const depth_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .format = c.VK_FORMAT_D32_SFLOAT,
        .extent = .{ .width = width, .height = height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
        .tiling = c.VK_IMAGE_TILING_OPTIMAL,
        .usage = c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
    });
    var depth_image: c.VkImage = null;
    if (c.vkCreateImage(surface.device, &depth_info, null, &depth_image) != c.VK_SUCCESS) return null;
    var d_mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetImageMemoryRequirements(surface.device, depth_image, &d_mem_reqs);
    const d_mem_type = findMemoryType(surface.physical_device, d_mem_reqs.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse return null;
    var depth_memory: c.VkDeviceMemory = null;
    {
        const d_alloc = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = d_mem_reqs.size, .memoryTypeIndex = d_mem_type });
        if (c.vkAllocateMemory(surface.device, &d_alloc, null, &depth_memory) != c.VK_SUCCESS) return null;
        _ = c.vkBindImageMemory(surface.device, depth_image, depth_memory, 0);
    }
    var depth_view: c.VkImageView = null;
    {
        const dv_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
            .image = depth_image,
            .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
            .format = c.VK_FORMAT_D32_SFLOAT,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_DEPTH_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
        });
        if (c.vkCreateImageView(surface.device, &dv_info, null, &depth_view) != c.VK_SUCCESS) return null;
    }

    var attachments: [9]c.VkAttachmentDescription = undefined;
    var color_refs: [8]c.VkAttachmentReference = undefined;
    for (0..count) |i| {
        attachments[i] = std.mem.zeroInit(c.VkAttachmentDescription, .{
            .format = c.VK_FORMAT_R8G8B8A8_UNORM,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
            .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
            .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
            .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
            .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .finalLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
        });
        color_refs[i] = .{ .attachment = @intCast(i), .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
    }
    const depth_idx = count;
    attachments[depth_idx] = std.mem.zeroInit(c.VkAttachmentDescription, .{
        .format = c.VK_FORMAT_D32_SFLOAT,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
        .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
        .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
        .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
        .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .finalLayout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
    });
    const depth_ref = c.VkAttachmentReference{ .attachment = depth_idx, .layout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL };

    var subpass = std.mem.zeroInit(c.VkSubpassDescription, .{
        .pipelineBindPoint = c.VK_PIPELINE_BIND_POINT_GRAPHICS,
        .colorAttachmentCount = count,
        .pColorAttachments = @as([*]const c.VkAttachmentReference, @ptrCast(&color_refs)),
        .pDepthStencilAttachment = @as(?*const c.VkAttachmentReference, @ptrCast(&depth_ref)),
    });

    const rp_info = c.VkRenderPassCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO,
        .attachmentCount = count + 1,
        .pAttachments = @as([*]const c.VkAttachmentDescription, @ptrCast(&attachments)),
        .subpassCount = 1,
        .pSubpasses = @as([*]const c.VkSubpassDescription, @ptrCast(&subpass)),
    };
    var render_pass: c.VkRenderPass = null;
    if (c.vkCreateRenderPass(surface.device, &rp_info, null, &render_pass) != c.VK_SUCCESS) return null;

    var fb_attachments: [9]c.VkImageView = undefined;
    for (0..count) |i| fb_attachments[i] = color_views[i];
    fb_attachments[depth_idx] = depth_view;
    const fb_info = c.VkFramebufferCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
        .renderPass = render_pass,
        .attachmentCount = count + 1,
        .pAttachments = @as([*]const c.VkImageView, @ptrCast(&fb_attachments)),
        .width = width,
        .height = height,
        .layers = 1,
    };
    var framebuffer: c.VkFramebuffer = null;
    if (c.vkCreateFramebuffer(surface.device, &fb_info, null, &framebuffer) != c.VK_SUCCESS) return null;

    var cmd_pool: c.VkCommandPool = null;
    var cmd_buffer: c.VkCommandBuffer = null;
    {
        const pool_info = std.mem.zeroInit(c.VkCommandPoolCreateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = surface.queue_family, .flags = 0x2 });
        if (c.vkCreateCommandPool(surface.device, &pool_info, null, &cmd_pool) == c.VK_SUCCESS) {
            const cb_info = std.mem.zeroInit(c.VkCommandBufferAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = cmd_pool, .level = c.VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1 });
            _ = c.vkAllocateCommandBuffers(surface.device, &cb_info, @ptrCast(&cmd_buffer));
        }
    }

    const mrt = std.heap.page_allocator.create(MRTSurface) catch return null;
    mrt.* = .{
        .surface = surface,
        .render_pass = render_pass,
        .framebuffer = framebuffer,
        .color_images = color_images,
        .color_memories = color_memories,
        .color_views = color_views,
        .depth_image = depth_image,
        .depth_memory = depth_memory,
        .depth_view = depth_view,
        .attachment_count = count,
        .width = width,
        .height = height,
        .cmd_pool = cmd_pool,
        .cmd_buffer = cmd_buffer,
        .began = false,
    };
    std.debug.print("[Z-GRAPHICS] createMRTSurface: {}x{} attachments={}\n", .{ width, height, count });
    surface.retainChild();
    return mrt;
}

pub fn destroyMRTSurface(mrt: *MRTSurface) void {
    const parent = mrt.surface;
    if (mrt.cmd_pool != null) c.vkDestroyCommandPool(parent.device, mrt.cmd_pool, null);
    if (mrt.framebuffer != null) c.vkDestroyFramebuffer(parent.device, mrt.framebuffer, null);
    if (mrt.render_pass != null) c.vkDestroyRenderPass(parent.device, mrt.render_pass, null);
    for (0..mrt.attachment_count) |i| {
        if (mrt.color_views[i] != null) c.vkDestroyImageView(parent.device, mrt.color_views[i], null);
        if (mrt.color_images[i] != null) c.vkDestroyImage(parent.device, mrt.color_images[i], null);
        if (mrt.color_memories[i] != null) c.vkFreeMemory(parent.device, mrt.color_memories[i], null);
    }
    if (mrt.depth_view != null) c.vkDestroyImageView(parent.device, mrt.depth_view, null);
    if (mrt.depth_image != null) c.vkDestroyImage(parent.device, mrt.depth_image, null);
    if (mrt.depth_memory != null) c.vkFreeMemory(parent.device, mrt.depth_memory, null);
    std.heap.page_allocator.destroy(mrt);
    parent.releaseChild();
}

pub fn beginMRTCommandBuffer(mrt: *MRTSurface) ?*VulkanCommandBuffer {
    if (mrt.cmd_pool == null or mrt.cmd_buffer == null) return null;
    waitFenceIfPending(mrt.surface);
    _ = c.vkResetCommandPool(mrt.surface.device, mrt.cmd_pool, 0);

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 0 });
    if (c.vkBeginCommandBuffer(mrt.cmd_buffer, &begin_info) != c.VK_SUCCESS) return null;

    const default_colors = [_][4]f32{
        .{ 1.0, 0.0, 0.0, 1.0 },
        .{ 0.0, 1.0, 0.0, 1.0 },
        .{ 0.0, 0.0, 1.0, 1.0 },
        .{ 1.0, 1.0, 0.0, 1.0 },
        .{ 0.0, 1.0, 1.0, 1.0 },
        .{ 1.0, 0.0, 1.0, 1.0 },
        .{ 1.0, 1.0, 1.0, 1.0 },
        .{ 0.5, 0.5, 0.5, 1.0 },
    };
    var clear_values: [9]c.VkClearValue = undefined;
    for (0..mrt.attachment_count) |i| {
        const ci = if (i < default_colors.len) i else 0;
        clear_values[i] = .{ .color = .{ .float32 = default_colors[ci] } };
    }
    clear_values[mrt.attachment_count] = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } };

    const rp_begin = std.mem.zeroInit(c.VkRenderPassBeginInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
        .renderPass = mrt.render_pass,
        .framebuffer = mrt.framebuffer,
        .renderArea = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = mrt.width, .height = mrt.height } },
        .clearValueCount = mrt.attachment_count + 1,
        .pClearValues = @as([*]const c.VkClearValue, @ptrCast(&clear_values)),
    });
    c.vkCmdBeginRenderPass(mrt.cmd_buffer, &rp_begin, c.VK_SUBPASS_CONTENTS_INLINE);

    const viewport = c.VkViewport{ .x = 0, .y = 0, .width = @floatFromInt(mrt.width), .height = @floatFromInt(mrt.height), .minDepth = 0, .maxDepth = 1 };
    c.vkCmdSetViewport(mrt.cmd_buffer, 0, 1, @as([*]const c.VkViewport, @ptrCast(&viewport)));
    const scissor = c.VkRect2D{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = mrt.width, .height = mrt.height } };
    c.vkCmdSetScissor(mrt.cmd_buffer, 0, 1, @as([*]const c.VkRect2D, @ptrCast(&scissor)));

    mrt.began = true;

    mrt.surface.current_cmd.cmd = mrt.cmd_buffer;
    mrt.surface.current_cmd.pool = mrt.cmd_pool;
    mrt.surface.current_cmd.render_pass_began = true;
    mrt.surface.current_cmd.surface = mrt.surface;
    mrt.surface.current_cmd.active_render_pass = mrt.render_pass;
    mrt.surface.current_cmd.active_samples = 1;
    mrt.surface.current_cmd.active_color_format = c.VK_FORMAT_R8G8B8A8_UNORM;
    mrt.surface.current_cmd.active_depth_format = c.VK_FORMAT_D32_SFLOAT;
    mrt.surface.current_cmd.active_color_attachment_count = mrt.attachment_count;
    mrt.surface.current_cmd.has_active_render_pass = true;
    return &mrt.surface.current_cmd;
}

pub fn endMRTSurface(mrt: *MRTSurface) void {
    if (!mrt.began) return;
    c.vkCmdEndRenderPass(mrt.cmd_buffer);
    mrt.began = false;
    mrt.surface.current_cmd.render_pass_began = false;
    mrt.surface.current_cmd.has_active_render_pass = false;
    mrt.surface.current_cmd.active_render_pass = null;
    _ = c.vkEndCommandBuffer(mrt.cmd_buffer);

    _ = submitAndWait(mrt.surface, mrt.cmd_buffer);
}

pub fn readMRTTexture(mrt: *MRTSurface, index: u32, out_buf: ?[*]u8, len: usize) bool {
    if (out_buf == null or len == 0 or index >= mrt.attachment_count) return false;
    const image_size: usize = @as(usize, mrt.width) * @as(usize, mrt.height) * 4;
    if (len < image_size) return false;

    waitFenceIfPending(mrt.surface);
    _ = c.vkResetCommandPool(mrt.surface.device, mrt.cmd_pool, 0);
    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 1 });
    _ = c.vkBeginCommandBuffer(mrt.cmd_buffer, &begin_info);

    var barrier: c.VkImageMemoryBarrier = .{
        .sType = 45,
        .srcAccessMask = c.VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
        .dstAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT,
        .oldLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
        .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
        .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .image = mrt.color_images[index],
        .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
    };
    c.vkCmdPipelineBarrier(mrt.cmd_buffer, c.VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    const staging_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = @as(u64, image_size), .usage = c.VK_BUFFER_USAGE_TRANSFER_DST_BIT, .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE });
    var staging: c.VkBuffer = null;
    if (c.vkCreateBuffer(mrt.surface.device, &staging_info, null, &staging) != c.VK_SUCCESS) return false;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(mrt.surface.device, staging, &mem_reqs);
    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = mem_reqs.size, .memoryTypeIndex = 0 });
    const props = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    var mem_type: ?u32 = null;
    var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(mrt.surface.physical_device, &mem_props);
    for (0..mem_props.memoryTypeCount) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0 and (mem_props.memoryTypes[i].propertyFlags & props) == props) {
            mem_type = @intCast(i);
            break;
        }
    }
    alloc_info.memoryTypeIndex = mem_type orelse {
        c.vkDestroyBuffer(mrt.surface.device, staging, null);
        return false;
    };
    var staging_mem: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(mrt.surface.device, &alloc_info, null, &staging_mem) != c.VK_SUCCESS) {
        c.vkDestroyBuffer(mrt.surface.device, staging, null);
        return false;
    }
    _ = c.vkBindBufferMemory(mrt.surface.device, staging, staging_mem, 0);

    var region: c.VkBufferImageCopy = std.mem.zeroes(c.VkBufferImageCopy);
    region.imageSubresource.aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT;
    region.imageSubresource.layerCount = 1;
    region.imageExtent = .{ .width = mrt.width, .height = mrt.height, .depth = 1 };
    c.vkCmdCopyImageToBuffer(mrt.cmd_buffer, mrt.color_images[index], c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, staging, 1, @ptrCast(&region));

    barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    barrier.newLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
    barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT;
    barrier.dstAccessMask = c.VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    c.vkCmdPipelineBarrier(mrt.cmd_buffer, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    _ = c.vkEndCommandBuffer(mrt.cmd_buffer);
    _ = submitAndWait(mrt.surface, mrt.cmd_buffer);

    var data_ptr: ?*anyopaque = null;
    _ = c.vkMapMemory(mrt.surface.device, staging_mem, 0, @as(u64, image_size), 0, &data_ptr);
    if (data_ptr) |ptr| {
        const copy_n = @min(image_size, len);
        @memcpy(out_buf.?[0..copy_n], @as([*]const u8, @ptrCast(@alignCast(ptr)))[0..copy_n]);
    }
    c.vkUnmapMemory(mrt.surface.device, staging_mem);
    c.vkFreeMemory(mrt.surface.device, staging_mem, null);
    c.vkDestroyBuffer(mrt.surface.device, staging, null);
    return true;
}

pub fn createStencilPipelineWithState(
    surface: *VulkanSurface,
    render_pass: c.VkRenderPass,
    vert_module: c.VkShaderModule,
    frag_module: c.VkShaderModule,
    compare_op: u32,
    pass_op: u32,
    fail_op: u32,
    depth_fail_op: u32,
    reference: u32,
    write_mask: u32,
    compare_mask: u32,
    desc: ?*const @import("../lib.zig").PipelineDesc,
) ?struct { pipeline: c.VkPipeline, layout: c.VkPipelineLayout, dsl: c.VkDescriptorSetLayout } {
    const shader_stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vert_module, .pName = "main" },
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = frag_module, .pName = "main" },
    };

    var vertex_input_info: c.VkPipelineVertexInputStateCreateInfo = undefined;
    vertex_input_info.sType = 19;
    vertex_input_info.pNext = null;
    vertex_input_info.flags = 0;
    vertex_input_info.vertexBindingDescriptionCount = 0;
    vertex_input_info.vertexAttributeDescriptionCount = 0;
    vertex_input_info.pVertexBindingDescriptions = null;
    vertex_input_info.pVertexAttributeDescriptions = null;

    const input_assembly = std.mem.zeroInit(c.VkPipelineInputAssemblyStateCreateInfo, .{ .sType = 20, .topology = c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, .primitiveRestartEnable = 0 });
    const dynamic_states = [_]u32{
        c.VK_DYNAMIC_STATE_VIEWPORT,
        c.VK_DYNAMIC_STATE_SCISSOR,
        c.VK_DYNAMIC_STATE_STENCIL_COMPARE_MASK,
        c.VK_DYNAMIC_STATE_STENCIL_WRITE_MASK,
        c.VK_DYNAMIC_STATE_STENCIL_REFERENCE,
    };
    var dynamic_state_info = c.VkPipelineDynamicStateCreateInfo{ .sType = 27, .dynamicStateCount = dynamic_states.len, .pDynamicStates = @as([*]const u32, @ptrCast(&dynamic_states)) };
    const viewport_state = std.mem.zeroInit(c.VkPipelineViewportStateCreateInfo, .{ .sType = 22, .viewportCount = 1, .scissorCount = 1 });
    const rasterizer = std.mem.zeroInit(c.VkPipelineRasterizationStateCreateInfo, .{ .sType = 23, .depthClampEnable = 0, .rasterizerDiscardEnable = 0, .polygonMode = c.VK_POLYGON_MODE_FILL, .lineWidth = 1, .cullMode = c.VK_CULL_MODE_NONE, .frontFace = c.VK_FRONT_FACE_CLOCKWISE, .depthBiasEnable = 0 });
    const multisampling = std.mem.zeroInit(c.VkPipelineMultisampleStateCreateInfo, .{ .sType = 24, .rasterizationSamples = c.VK_SAMPLE_COUNT_1_BIT });
    const color_blend_attachment = std.mem.zeroInit(c.VkPipelineColorBlendAttachmentState, .{
        .colorWriteMask = 0xF,
        .blendEnable = if (desc) |d| d.blend_enable else 0,
        .srcColorBlendFactor = if (desc) |d| d.src_color_blend_factor else 0,
        .dstColorBlendFactor = if (desc) |d| d.dst_color_blend_factor else 0,
        .colorBlendOp = if (desc) |d| d.color_blend_op else 0,
        .srcAlphaBlendFactor = if (desc) |d| d.src_alpha_blend_factor else 0,
        .dstAlphaBlendFactor = if (desc) |d| d.dst_alpha_blend_factor else 0,
        .alphaBlendOp = if (desc) |d| d.alpha_blend_op else 0,
    });
    const color_blending = std.mem.zeroInit(c.VkPipelineColorBlendStateCreateInfo, .{ .sType = 26, .logicOpEnable = 0, .attachmentCount = 1, .pAttachments = @as([*]const c.VkPipelineColorBlendAttachmentState, @ptrCast(&color_blend_attachment)) });

    const depth_stencil = c.VkPipelineDepthStencilStateCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = 0,
        .depthWriteEnable = 0,
        .depthCompareOp = c.VK_COMPARE_OP_ALWAYS,
        .depthBoundsTestEnable = 0,
        .stencilTestEnable = 1,
        .front = .{ .failOp = fail_op, .passOp = pass_op, .depthFailOp = depth_fail_op, .compareOp = compare_op, .compareMask = compare_mask, .writeMask = write_mask, .reference = reference },
        .back = .{ .failOp = fail_op, .passOp = pass_op, .depthFailOp = depth_fail_op, .compareOp = compare_op, .compareMask = compare_mask, .writeMask = write_mask, .reference = reference },
        .minDepthBounds = 0,
        .maxDepthBounds = 1,
    };

    const dsl_bindings = [_]c.VkDescriptorSetLayoutBinding{
        .{ .binding = 0, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT },
        .{ .binding = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT },
    };
    const dsl_info = c.VkDescriptorSetLayoutCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = dsl_bindings.len, .pBindings = @as([*]const c.VkDescriptorSetLayoutBinding, @ptrCast(&dsl_bindings)) };
    var dsl: c.VkDescriptorSetLayout = null;
    if (c.vkCreateDescriptorSetLayout(surface.device, &dsl_info, null, &dsl) != c.VK_SUCCESS) return null;

    const layout_info = c.VkPipelineLayoutCreateInfo{ .sType = 30, .setLayoutCount = 1, .pSetLayouts = @as(?*const anyopaque, @ptrCast(&dsl)) };
    var layout: c.VkPipelineLayout = null;
    if (c.vkCreatePipelineLayout(surface.device, &layout_info, null, &layout) != c.VK_SUCCESS) {
        c.vkDestroyDescriptorSetLayout(surface.device, dsl, null);
        return null;
    }

    const pipeline_info = c.VkGraphicsPipelineCreateInfo{
        .sType = 28,
        .stageCount = 2,
        .pStages = @as([*]const c.VkPipelineShaderStageCreateInfo, @ptrCast(&shader_stages)),
        .pVertexInputState = &vertex_input_info,
        .pInputAssemblyState = &input_assembly,
        .pViewportState = &viewport_state,
        .pRasterizationState = &rasterizer,
        .pMultisampleState = &multisampling,
        .pDepthStencilState = @as(?*const anyopaque, @ptrCast(&depth_stencil)),
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = layout,
        .renderPass = render_pass,
        .subpass = 0,
    };
    var pipeline: c.VkPipeline = null;
    if (c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &pipeline) != c.VK_SUCCESS) {
        c.vkDestroyPipelineLayout(surface.device, layout, null);
        c.vkDestroyDescriptorSetLayout(surface.device, dsl, null);
        return null;
    }

    return .{ .pipeline = pipeline, .layout = layout, .dsl = dsl };
}

pub fn createStencilSurface(surface: *VulkanSurface, width: u32, height: u32) ?*StencilSurface {
    if (builtin.os.tag != .linux) return null;

    var color_image: c.VkImage = null;
    var color_memory: c.VkDeviceMemory = null;
    var color_view: c.VkImageView = null;
    {
        const info = std.mem.zeroInit(c.VkImageCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
            .imageType = c.VK_IMAGE_TYPE_2D,
            .format = c.VK_FORMAT_R8G8B8A8_UNORM,
            .extent = .{ .width = width, .height = height, .depth = 1 },
            .mipLevels = 1,
            .arrayLayers = 1,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
            .tiling = c.VK_IMAGE_TILING_OPTIMAL,
            .usage = c.VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT,
            .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        });
        if (c.vkCreateImage(surface.device, &info, null, &color_image) != c.VK_SUCCESS) return null;
        var mr: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(surface.device, color_image, &mr);
        const mt = findMemoryType(surface.physical_device, mr.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse return null;
        const ai = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = mr.size, .memoryTypeIndex = mt });
        if (c.vkAllocateMemory(surface.device, &ai, null, &color_memory) != c.VK_SUCCESS) return null;
        _ = c.vkBindImageMemory(surface.device, color_image, color_memory, 0);
        const vi = std.mem.zeroInit(c.VkImageViewCreateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = color_image, .viewType = c.VK_IMAGE_VIEW_TYPE_2D, .format = c.VK_FORMAT_R8G8B8A8_UNORM, .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = 1, .layerCount = 1 } });
        if (c.vkCreateImageView(surface.device, &vi, null, &color_view) != c.VK_SUCCESS) return null;
    }

    var depth_image: c.VkImage = null;
    var depth_memory: c.VkDeviceMemory = null;
    var depth_view: c.VkImageView = null;
    {
        const info = std.mem.zeroInit(c.VkImageCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
            .imageType = c.VK_IMAGE_TYPE_2D,
            .format = c.VK_FORMAT_D32_SFLOAT_S8_UINT,
            .extent = .{ .width = width, .height = height, .depth = 1 },
            .mipLevels = 1,
            .arrayLayers = 1,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
            .tiling = c.VK_IMAGE_TILING_OPTIMAL,
            .usage = c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT,
            .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        });
        if (c.vkCreateImage(surface.device, &info, null, &depth_image) != c.VK_SUCCESS) {
            const info2 = std.mem.zeroInit(c.VkImageCreateInfo, .{
                .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
                .imageType = c.VK_IMAGE_TYPE_2D,
                .format = c.VK_FORMAT_D24_UNORM_S8_UINT,
                .extent = .{ .width = width, .height = height, .depth = 1 },
                .mipLevels = 1,
                .arrayLayers = 1,
                .samples = c.VK_SAMPLE_COUNT_1_BIT,
                .tiling = c.VK_IMAGE_TILING_OPTIMAL,
                .usage = c.VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT,
                .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
                .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            });
            _ = c.vkCreateImage(surface.device, &info2, null, &depth_image);
        }
        if (depth_image == null) return null;
        var mr: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(surface.device, depth_image, &mr);
        const mt = findMemoryType(surface.physical_device, mr.memoryTypeBits, c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) orelse return null;
        const ai = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = mr.size, .memoryTypeIndex = mt });
        if (c.vkAllocateMemory(surface.device, &ai, null, &depth_memory) != c.VK_SUCCESS) return null;
        _ = c.vkBindImageMemory(surface.device, depth_image, depth_memory, 0);
        const vi = std.mem.zeroInit(c.VkImageViewCreateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = depth_image, .viewType = c.VK_IMAGE_VIEW_TYPE_2D, .format = c.VK_FORMAT_D32_SFLOAT_S8_UINT, .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_DEPTH_BIT | c.VK_IMAGE_ASPECT_STENCIL_BIT, .levelCount = 1, .layerCount = 1 } });
        _ = c.vkCreateImageView(surface.device, &vi, null, &depth_view);
    }

    var attachments: [2]c.VkAttachmentDescription = undefined;
    attachments[0] = std.mem.zeroInit(c.VkAttachmentDescription, .{
        .format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
        .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
        .storeOp = c.VK_ATTACHMENT_STORE_OP_STORE,
        .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_DONT_CARE,
        .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .finalLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
    });
    attachments[1] = std.mem.zeroInit(c.VkAttachmentDescription, .{
        .format = c.VK_FORMAT_D32_SFLOAT_S8_UINT,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
        .loadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
        .storeOp = c.VK_ATTACHMENT_STORE_OP_DONT_CARE,
        .stencilLoadOp = c.VK_ATTACHMENT_LOAD_OP_CLEAR,
        .stencilStoreOp = c.VK_ATTACHMENT_STORE_OP_STORE,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .finalLayout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL,
    });
    const color_ref = c.VkAttachmentReference{ .attachment = 0, .layout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
    const depth_ref = c.VkAttachmentReference{ .attachment = 1, .layout = c.VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL };
    var subpass = std.mem.zeroInit(c.VkSubpassDescription, .{
        .pipelineBindPoint = c.VK_PIPELINE_BIND_POINT_GRAPHICS,
        .colorAttachmentCount = 1,
        .pColorAttachments = @as([*]const c.VkAttachmentReference, @ptrCast(&color_ref)),
        .pDepthStencilAttachment = @as(?*const c.VkAttachmentReference, @ptrCast(&depth_ref)),
    });
    const rp_info = c.VkRenderPassCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO,
        .attachmentCount = 2,
        .pAttachments = @as([*]const c.VkAttachmentDescription, @ptrCast(&attachments)),
        .subpassCount = 1,
        .pSubpasses = @as([*]const c.VkSubpassDescription, @ptrCast(&subpass)),
    };
    var render_pass: c.VkRenderPass = null;
    if (c.vkCreateRenderPass(surface.device, &rp_info, null, &render_pass) != c.VK_SUCCESS) return null;

    const fb_attachments = [_]c.VkImageView{ color_view, depth_view };
    const fb_info = c.VkFramebufferCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO, .renderPass = render_pass, .attachmentCount = 2, .pAttachments = @as([*]const c.VkImageView, @ptrCast(&fb_attachments)), .width = width, .height = height, .layers = 1 };
    var framebuffer: c.VkFramebuffer = null;
    if (c.vkCreateFramebuffer(surface.device, &fb_info, null, &framebuffer) != c.VK_SUCCESS) return null;

    const shaders = @import("shaders");
    const sv_module = createShaderModule(surface.device, shaders.vert) orelse return null;
    defer c.vkDestroyShaderModule(surface.device, sv_module, null);
    const sf_module = createShaderModule(surface.device, shaders.frag) orelse return null;
    defer c.vkDestroyShaderModule(surface.device, sf_module, null);

    const write_result = createStencilPipelineWithState(surface, render_pass, sv_module, sf_module, c.VK_COMPARE_OP_ALWAYS, c.VK_STENCIL_OP_REPLACE, c.VK_STENCIL_OP_KEEP, c.VK_STENCIL_OP_KEEP, 1, 0xFF, 0xFF, null) orelse return null;
    const test_result = createStencilPipelineWithState(surface, render_pass, sv_module, sf_module, c.VK_COMPARE_OP_EQUAL, c.VK_STENCIL_OP_KEEP, c.VK_STENCIL_OP_KEEP, c.VK_STENCIL_OP_KEEP, 1, 0x00, 0xFF, null) orelse return null;

    const sampler_info = std.mem.zeroInit(c.VkSamplerCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, // VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO
        .magFilter = 1, // VK_FILTER_LINEAR
        .minFilter = 1, // VK_FILTER_LINEAR
        .addressModeU = 1, // VK_SAMPLER_ADDRESS_MODE_REPEAT
        .addressModeV = 1, // VK_SAMPLER_ADDRESS_MODE_REPEAT
        .addressModeW = 1, // VK_SAMPLER_ADDRESS_MODE_REPEAT
        .anisotropyEnable = 0,
        .unnormalizedCoordinates = 0,
        .compareEnable = 0,
        .compareOp = 0,
        .mipmapMode = 0,
    });
    var sampler: c.VkSampler = null;
    if (c.vkCreateSampler(surface.device, &sampler_info, null, &sampler) != c.VK_SUCCESS) return null;

    var descriptor_set: c.VkDescriptorSet = null;
    const alloc_info = c.VkDescriptorSetAllocateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
        .pNext = null,
        .descriptorPool = surface.descriptor_pool,
        .descriptorSetCount = 1,
        .pSetLayouts = @as([*]const c.VkDescriptorSetLayout, @ptrCast(&write_result.dsl)),
    };
    if (c.vkAllocateDescriptorSets(surface.device, &alloc_info, &descriptor_set) != 0) {
        c.vkDestroySampler(surface.device, sampler, null);
        return null;
    }

    const image_info = c.VkDescriptorImageInfo{
        .sampler = sampler,
        .imageView = color_view,
        .imageLayout = 1, // VK_IMAGE_LAYOUT_GENERAL
    };
    const write_info = c.VkWriteDescriptorSet{
        .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
        .pNext = null,
        .dstSet = descriptor_set,
        .dstBinding = 0,
        .dstArrayElement = 0,
        .descriptorCount = 1,
        .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
        .pImageInfo = @as([*]const c.VkDescriptorImageInfo, @ptrCast(&image_info)),
    };
    c.vkUpdateDescriptorSets(surface.device, 1, @as([*]const c.VkWriteDescriptorSet, @ptrCast(&write_info)), 0, null);

    var cmd_pool: c.VkCommandPool = null;
    var cmd_buffer: c.VkCommandBuffer = null;
    {
        const pool_info = std.mem.zeroInit(c.VkCommandPoolCreateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = surface.queue_family, .flags = 0x2 });
        if (c.vkCreateCommandPool(surface.device, &pool_info, null, &cmd_pool) == c.VK_SUCCESS) {
            const cb_info = std.mem.zeroInit(c.VkCommandBufferAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = cmd_pool, .level = c.VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1 });
            _ = c.vkAllocateCommandBuffers(surface.device, &cb_info, @ptrCast(&cmd_buffer));
        }
    }

    const stencil = std.heap.page_allocator.create(StencilSurface) catch return null;
    stencil.* = .{
        .surface = surface,
        .render_pass = render_pass,
        .framebuffer = framebuffer,
        .color_image = color_image,
        .color_memory = color_memory,
        .color_view = color_view,
        .depth_image = depth_image,
        .depth_memory = depth_memory,
        .depth_view = depth_view,
        .write_pipeline = write_result.pipeline,
        .write_pipeline_layout = write_result.layout,
        .write_dsl = write_result.dsl,
        .test_pipeline = test_result.pipeline,
        .test_pipeline_layout = test_result.layout,
        .test_dsl = test_result.dsl,
        .width = width,
        .height = height,
        .cmd_pool = cmd_pool,
        .cmd_buffer = cmd_buffer,
        .sampler = sampler,
        .descriptor_set = descriptor_set,
        .began = false,
    };
    std.debug.print("[Z-GRAPHICS] createStencilSurface: {}x{} OK\n", .{ width, height });
    surface.retainChild();
    return stencil;
}

pub fn destroyStencilSurface(stencil: *StencilSurface) void {
    const parent = stencil.surface;
    if (stencil.cmd_pool != null) c.vkDestroyCommandPool(parent.device, stencil.cmd_pool, null);
    if (stencil.framebuffer != null) c.vkDestroyFramebuffer(parent.device, stencil.framebuffer, null);
    if (stencil.write_pipeline != null) c.vkDestroyPipeline(parent.device, stencil.write_pipeline, null);
    if (stencil.write_pipeline_layout != null) c.vkDestroyPipelineLayout(parent.device, stencil.write_pipeline_layout, null);
    if (stencil.write_dsl != null) c.vkDestroyDescriptorSetLayout(parent.device, stencil.write_dsl, null);
    if (stencil.test_pipeline != null) c.vkDestroyPipeline(parent.device, stencil.test_pipeline, null);
    if (stencil.test_pipeline_layout != null) c.vkDestroyPipelineLayout(parent.device, stencil.test_pipeline_layout, null);
    if (stencil.test_dsl != null) c.vkDestroyDescriptorSetLayout(parent.device, stencil.test_dsl, null);
    if (stencil.render_pass != null) c.vkDestroyRenderPass(parent.device, stencil.render_pass, null);
    if (stencil.descriptor_set != null and parent.descriptor_pool != null) {
        _ = c.vkFreeDescriptorSets(parent.device, parent.descriptor_pool, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&stencil.descriptor_set)));
    }
    if (stencil.sampler != null) c.vkDestroySampler(parent.device, stencil.sampler, null);
    if (stencil.color_view != null) c.vkDestroyImageView(parent.device, stencil.color_view, null);
    if (stencil.color_image != null) c.vkDestroyImage(parent.device, stencil.color_image, null);
    if (stencil.color_memory != null) c.vkFreeMemory(parent.device, stencil.color_memory, null);
    if (stencil.depth_view != null) c.vkDestroyImageView(parent.device, stencil.depth_view, null);
    if (stencil.depth_image != null) c.vkDestroyImage(parent.device, stencil.depth_image, null);
    if (stencil.depth_memory != null) c.vkFreeMemory(parent.device, stencil.depth_memory, null);
    std.heap.page_allocator.destroy(stencil);
    parent.releaseChild();
}

pub fn beginStencilCommandBuffer(stencil: *StencilSurface) ?*VulkanCommandBuffer {
    if (stencil.cmd_pool == null or stencil.cmd_buffer == null) return null;
    waitFenceIfPending(stencil.surface);
    _ = c.vkResetCommandPool(stencil.surface.device, stencil.cmd_pool, 0);

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 0 });
    if (c.vkBeginCommandBuffer(stencil.cmd_buffer, &begin_info) != c.VK_SUCCESS) return null;

    const clear_values = [_]c.VkClearValue{
        .{ .color = .{ .float32 = .{ 0.0, 0.0, 0.0, 1.0 } } },
        .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
    };
    const rp_begin = std.mem.zeroInit(c.VkRenderPassBeginInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
        .renderPass = stencil.render_pass,
        .framebuffer = stencil.framebuffer,
        .renderArea = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = stencil.width, .height = stencil.height } },
        .clearValueCount = 2,
        .pClearValues = @as([*]const c.VkClearValue, @ptrCast(&clear_values)),
    });
    c.vkCmdBeginRenderPass(stencil.cmd_buffer, &rp_begin, c.VK_SUBPASS_CONTENTS_INLINE);

    const viewport = c.VkViewport{ .x = 0, .y = 0, .width = @floatFromInt(stencil.width), .height = @floatFromInt(stencil.height), .minDepth = 0, .maxDepth = 1 };
    c.vkCmdSetViewport(stencil.cmd_buffer, 0, 1, @as([*]const c.VkViewport, @ptrCast(&viewport)));
    const scissor = c.VkRect2D{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = stencil.width, .height = stencil.height } };
    c.vkCmdSetScissor(stencil.cmd_buffer, 0, 1, @as([*]const c.VkRect2D, @ptrCast(&scissor)));

    stencil.began = true;
    stencil.surface.current_cmd.cmd = stencil.cmd_buffer;
    stencil.surface.current_cmd.pool = stencil.cmd_pool;
    stencil.surface.current_cmd.render_pass_began = true;
    stencil.surface.current_cmd.surface = stencil.surface;
    stencil.surface.current_cmd.active_render_pass = stencil.render_pass;
    stencil.surface.current_cmd.active_samples = 1;
    stencil.surface.current_cmd.active_color_format = c.VK_FORMAT_R8G8B8A8_UNORM;
    stencil.surface.current_cmd.active_depth_format = c.VK_FORMAT_D32_SFLOAT_S8_UINT;
    stencil.surface.current_cmd.active_color_attachment_count = 1;
    stencil.surface.current_cmd.has_active_render_pass = true;
    return &stencil.surface.current_cmd;
}

pub fn endStencilSurface(stencil: *StencilSurface) void {
    if (!stencil.began) return;
    c.vkCmdEndRenderPass(stencil.cmd_buffer);
    stencil.began = false;
    stencil.surface.current_cmd.render_pass_began = false;
    stencil.surface.current_cmd.has_active_render_pass = false;
    stencil.surface.current_cmd.active_render_pass = null;
    _ = c.vkEndCommandBuffer(stencil.cmd_buffer);

    _ = submitAndWait(stencil.surface, stencil.cmd_buffer);
}

pub fn cmdBindStencilPipeline(cmd: *VulkanCommandBuffer, pipeline: c.VkPipeline, layout: c.VkPipelineLayout, descriptor_set: c.VkDescriptorSet) void {
    c.vkCmdBindPipeline(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
    cmd.pipeline_layout = layout;
    if (descriptor_set != null) {
        c.vkCmdBindDescriptorSets(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, layout, 0, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&descriptor_set)), 0, null);
    }
}

pub fn cmdSetStencilMask(cmd: *VulkanCommandBuffer, face_mask: u32, reference: u32, compare_mask: u32, write_mask: u32) void {
    c.vkCmdSetStencilCompareMask(cmd.cmd, face_mask, compare_mask);
    c.vkCmdSetStencilWriteMask(cmd.cmd, face_mask, write_mask);
    c.vkCmdSetStencilReference(cmd.cmd, face_mask, reference);
}

pub fn readStencilColorTexture(stencil: *StencilSurface, out_buf: ?[*]u8, len: usize) bool {
    if (out_buf == null or len == 0) return false;
    const image_size: usize = @as(usize, stencil.width) * @as(usize, stencil.height) * 4;
    if (len < image_size) return false;

    waitFenceIfPending(stencil.surface);
    _ = c.vkResetCommandPool(stencil.surface.device, stencil.cmd_pool, 0);
    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 1 });
    _ = c.vkBeginCommandBuffer(stencil.cmd_buffer, &begin_info);

    var barrier: c.VkImageMemoryBarrier = .{
        .sType = 45,
        .srcAccessMask = c.VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
        .dstAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT,
        .oldLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
        .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
        .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .image = stencil.color_image,
        .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .levelCount = 1, .layerCount = 1 },
    };
    c.vkCmdPipelineBarrier(stencil.cmd_buffer, c.VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    const staging_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = @as(u64, image_size), .usage = c.VK_BUFFER_USAGE_TRANSFER_DST_BIT, .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE });
    var staging: c.VkBuffer = null;
    if (c.vkCreateBuffer(stencil.surface.device, &staging_info, null, &staging) != c.VK_SUCCESS) return false;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(stencil.surface.device, staging, &mem_reqs);
    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{ .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = mem_reqs.size });
    const props = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    var mem_type: ?u32 = null;
    var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(stencil.surface.physical_device, &mem_props);
    for (0..mem_props.memoryTypeCount) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0 and (mem_props.memoryTypes[i].propertyFlags & props) == props) {
            mem_type = @intCast(i);
            break;
        }
    }
    alloc_info.memoryTypeIndex = mem_type orelse {
        c.vkDestroyBuffer(stencil.surface.device, staging, null);
        return false;
    };
    var staging_mem: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(stencil.surface.device, &alloc_info, null, &staging_mem) != c.VK_SUCCESS) {
        c.vkDestroyBuffer(stencil.surface.device, staging, null);
        return false;
    }
    _ = c.vkBindBufferMemory(stencil.surface.device, staging, staging_mem, 0);

    var region: c.VkBufferImageCopy = std.mem.zeroes(c.VkBufferImageCopy);
    region.imageSubresource.aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT;
    region.imageSubresource.layerCount = 1;
    region.imageExtent = .{ .width = stencil.width, .height = stencil.height, .depth = 1 };
    c.vkCmdCopyImageToBuffer(stencil.cmd_buffer, stencil.color_image, c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, staging, 1, @ptrCast(&region));

    barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    barrier.newLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
    barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT;
    barrier.dstAccessMask = c.VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    c.vkCmdPipelineBarrier(stencil.cmd_buffer, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    _ = c.vkEndCommandBuffer(stencil.cmd_buffer);
    _ = submitAndWait(stencil.surface, stencil.cmd_buffer);

    var data_ptr: ?*anyopaque = null;
    _ = c.vkMapMemory(stencil.surface.device, staging_mem, 0, @as(u64, image_size), 0, &data_ptr);
    if (data_ptr) |ptr| {
        const copy_n = @min(image_size, len);
        @memcpy(out_buf.?[0..copy_n], @as([*]const u8, @ptrCast(@alignCast(ptr)))[0..copy_n]);
    }
    c.vkUnmapMemory(stencil.surface.device, staging_mem);
    c.vkFreeMemory(stencil.surface.device, staging_mem, null);
    c.vkDestroyBuffer(stencil.surface.device, staging, null);
    return true;
}

pub fn createStencilPipeline(surface: *VulkanSurface, desc: *const @import("../lib.zig").PipelineDesc) ?*VulkanPipeline {
    if (builtin.os.tag != .linux) return null;
    const vert_len = @min(desc.vertex_shader_len, 16 * 1024 * 1024);
    const vert_code = desc.vertex_shader.?[0..vert_len];
    const frag_len = @min(desc.pixel_shader_len, 16 * 1024 * 1024);
    const frag_code = desc.pixel_shader.?[0..frag_len];
    const vert_module = createShaderModule(surface.device, vert_code) orelse return null;
    defer c.vkDestroyShaderModule(surface.device, vert_module, null);
    const frag_module = createShaderModule(surface.device, frag_code) orelse return null;
    defer c.vkDestroyShaderModule(surface.device, frag_module, null);

    const shader_stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vert_module, .pName = "main" },
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = frag_module, .pName = "main" },
    };

    var vertex_input_info: c.VkPipelineVertexInputStateCreateInfo = undefined;
    vertex_input_info.sType = 19;
    vertex_input_info.pNext = null;
    vertex_input_info.flags = 0;
    vertex_input_info.vertexBindingDescriptionCount = 0;
    vertex_input_info.vertexAttributeDescriptionCount = 0;
    vertex_input_info.pVertexBindingDescriptions = null;
    vertex_input_info.pVertexAttributeDescriptions = null;

    const input_assembly = std.mem.zeroInit(c.VkPipelineInputAssemblyStateCreateInfo, .{ .sType = 20, .topology = c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, .primitiveRestartEnable = 0 });
    const dynamic_states = [_]u32{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    var dynamic_state_info = c.VkPipelineDynamicStateCreateInfo{ .sType = 27, .dynamicStateCount = 2, .pDynamicStates = @as([*]const u32, @ptrCast(&dynamic_states)) };
    const viewport_state = std.mem.zeroInit(c.VkPipelineViewportStateCreateInfo, .{ .sType = 22, .viewportCount = 1, .scissorCount = 1 });
    const rasterizer = std.mem.zeroInit(c.VkPipelineRasterizationStateCreateInfo, .{ .sType = 23, .depthClampEnable = 0, .rasterizerDiscardEnable = 0, .polygonMode = c.VK_POLYGON_MODE_FILL, .lineWidth = 1, .cullMode = c.VK_CULL_MODE_NONE, .frontFace = c.VK_FRONT_FACE_CLOCKWISE, .depthBiasEnable = 0 });

    const multisampling = std.mem.zeroInit(c.VkPipelineMultisampleStateCreateInfo, .{ .sType = 24, .rasterizationSamples = c.VK_SAMPLE_COUNT_1_BIT });
    const color_blend_attachment = std.mem.zeroInit(c.VkPipelineColorBlendAttachmentState, .{
        .colorWriteMask = 0xF,
        .blendEnable = desc.blend_enable,
        .srcColorBlendFactor = desc.src_color_blend_factor,
        .dstColorBlendFactor = desc.dst_color_blend_factor,
        .colorBlendOp = desc.color_blend_op,
        .srcAlphaBlendFactor = desc.src_alpha_blend_factor,
        .dstAlphaBlendFactor = desc.dst_alpha_blend_factor,
        .alphaBlendOp = desc.alpha_blend_op,
    });
    const color_blending = std.mem.zeroInit(c.VkPipelineColorBlendStateCreateInfo, .{ .sType = 26, .logicOpEnable = 0, .attachmentCount = 1, .pAttachments = @as([*]const c.VkPipelineColorBlendAttachmentState, @ptrCast(&color_blend_attachment)) });

    const depth_stencil = c.VkPipelineDepthStencilStateCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = 0,
        .depthWriteEnable = 0,
        .depthCompareOp = c.VK_COMPARE_OP_ALWAYS,
        .depthBoundsTestEnable = 0,
        .stencilTestEnable = 1,
        .front = .{ .failOp = c.VK_STENCIL_OP_KEEP, .passOp = c.VK_STENCIL_OP_REPLACE, .depthFailOp = c.VK_STENCIL_OP_KEEP, .compareOp = c.VK_COMPARE_OP_ALWAYS, .compareMask = 0xFF, .writeMask = 0xFF, .reference = 1 },
        .back = .{ .failOp = c.VK_STENCIL_OP_KEEP, .passOp = c.VK_STENCIL_OP_REPLACE, .depthFailOp = c.VK_STENCIL_OP_KEEP, .compareOp = c.VK_COMPARE_OP_ALWAYS, .compareMask = 0xFF, .writeMask = 0xFF, .reference = 1 },
        .minDepthBounds = 0,
        .maxDepthBounds = 1,
    };

    const dsl_bindings = [_]c.VkDescriptorSetLayoutBinding{
        .{ .binding = 0, .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT },
        .{ .binding = 1, .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = 1, .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT },
    };
    const dsl_info = c.VkDescriptorSetLayoutCreateInfo{ .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = dsl_bindings.len, .pBindings = @as([*]const c.VkDescriptorSetLayoutBinding, @ptrCast(&dsl_bindings)) };
    var dsl: c.VkDescriptorSetLayout = null;
    if (c.vkCreateDescriptorSetLayout(surface.device, &dsl_info, null, &dsl) != c.VK_SUCCESS) return null;

    const layout_info = c.VkPipelineLayoutCreateInfo{ .sType = 30, .setLayoutCount = 1, .pSetLayouts = @as(?*const anyopaque, @ptrCast(&dsl)) };
    var layout: c.VkPipelineLayout = null;
    if (c.vkCreatePipelineLayout(surface.device, &layout_info, null, &layout) != c.VK_SUCCESS) {
        c.vkDestroyDescriptorSetLayout(surface.device, dsl, null);
        return null;
    }

    const pipeline_info = c.VkGraphicsPipelineCreateInfo{
        .sType = 28,
        .stageCount = 2,
        .pStages = @as([*]const c.VkPipelineShaderStageCreateInfo, @ptrCast(&shader_stages)),
        .pVertexInputState = &vertex_input_info,
        .pInputAssemblyState = &input_assembly,
        .pViewportState = &viewport_state,
        .pRasterizationState = &rasterizer,
        .pMultisampleState = &multisampling,
        .pDepthStencilState = @as(?*const anyopaque, @ptrCast(&depth_stencil)),
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = layout,
        .renderPass = surface.render_pass,
        .subpass = 0,
    };
    var pipeline: c.VkPipeline = null;
    if (c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &pipeline) != c.VK_SUCCESS) {
        c.vkDestroyPipelineLayout(surface.device, layout, null);
        c.vkDestroyDescriptorSetLayout(surface.device, dsl, null);
        return null;
    }

    const vulkan_pipeline = std.heap.page_allocator.create(VulkanPipeline) catch return null;
    // Snapshot for cmdBindPipeline's lazy rebuild. Creation above hardcodes
    // VK_SAMPLE_COUNT_1_BIT multisampling (unlike the other pipeline
    // constructors), so the snapshot records 1 sample; the depth signature
    // still follows the surface render pass it was created against (D32
    // only under MSAA). A rebuild after ZG_SetMSAA uses the active pass's
    // sample count. Owned SPIR-V copies make the pipeline rebuildable even
    // though the temporary shader modules were already destroyed.
    vulkan_pipeline.* = .{
        .pipeline = pipeline,
        .layout = layout,
        .surface = surface,
        .render_pass = surface.render_pass,
        .msaa_samples = 1,
        .color_format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .depth_format = if (surface.msaa_samples > 1) c.VK_FORMAT_D32_SFLOAT else 0,
        .color_attachment_count = 1,
        .blend_enable = desc.blend_enable,
        .src_color_blend_factor = desc.src_color_blend_factor,
        .dst_color_blend_factor = desc.dst_color_blend_factor,
        .color_blend_op = desc.color_blend_op,
        .src_alpha_blend_factor = desc.src_alpha_blend_factor,
        .dst_alpha_blend_factor = desc.dst_alpha_blend_factor,
        .alpha_blend_op = desc.alpha_blend_op,
        .stencil = true,
        .vert_spirv = mod_pipeline.duplicateSpirv(vert_code),
        .frag_spirv = mod_pipeline.duplicateSpirv(frag_code),
    };
    surface.retainChild();
    return vulkan_pipeline;
}

// --- Renderbuffer ---
