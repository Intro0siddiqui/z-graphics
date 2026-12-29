const std = @import("std");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_types = @import("types.zig");
const waitFenceIfPending = mod_types.waitFenceIfPending;
const VulkanSurface = mod_types.VulkanSurface;
const consumeAcquireSemaphore = mod_types.consumeAcquireSemaphore;
const VulkanBuffer = mod_types.VulkanBuffer;
const VulkanCommandBuffer = mod_types.VulkanCommandBuffer;
const VulkanPipeline = mod_types.VulkanPipeline;
const VulkanTexture = mod_types.VulkanTexture;
const LayerPushConstants = mod_types.LayerPushConstants;
const mod_surface = @import("surface.zig");
const recreateSwapchain = mod_surface.recreateSwapchain;
const mod_pipeline = @import("pipeline.zig");

pub fn beginCommandBuffer(surface: *VulkanSurface) ?*VulkanCommandBuffer {
    if (builtin.os.tag != .linux) return null;
    if (surface.render_pool == null or surface.render_cmd == null) return null;

    waitFenceIfPending(surface);
    _ = c.vkResetCommandPool(surface.device, surface.render_pool, 0);

    if (surface.swapchain != null) {
        // Bound acquire wait so occluded/inactive Wayland workspaces (e.g. River)
        // cannot freeze the single-threaded event loop under VK_PRESENT_MODE_FIFO_KHR.
        const acquire_timeout_ns: u64 = 50 * 1_000_000; // 50 ms
        var acquire_result = c.vkAcquireNextImageKHR(surface.device, surface.swapchain, acquire_timeout_ns, surface.image_available_semaphore, null, &surface.image_index);
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] vkAcquireNextImageKHR result={} image_index={}\n", .{ acquire_result, surface.image_index });
        if (acquire_result == c.VK_TIMEOUT or acquire_result == c.VK_NOT_READY) {
            return null;
        }
        if (acquire_result == 1000001003 or acquire_result == -1000001000) { // VK_SUBOPTIMAL_KHR or VK_ERROR_OUT_OF_DATE_KHR
            // On VK_SUBOPTIMAL_KHR the semaphore *was* signaled, and a binary
            // semaphore cannot be passed to vkAcquireNextImageKHR twice.
            if (acquire_result == 1000001003) consumeAcquireSemaphore(surface);
            if (!recreateSwapchain(surface, surface.width, surface.height)) {
                std.debug.print("[Z-GRAPHICS] beginCommandBuffer: recreateSwapchain failed\n", .{});
                return null;
            }
            acquire_result = c.vkAcquireNextImageKHR(surface.device, surface.swapchain, acquire_timeout_ns, surface.image_available_semaphore, null, &surface.image_index);
            if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] vkAcquireNextImageKHR retry result={} image_index={}\n", .{ acquire_result, surface.image_index });
            if (acquire_result == c.VK_TIMEOUT or acquire_result == c.VK_NOT_READY) {
                return null;
            }
            if (acquire_result != c.VK_SUCCESS and acquire_result != 1000001003) {
                std.debug.print("[Z-GRAPHICS] beginCommandBuffer: retried vkAcquireNextImageKHR failed result={d}\n", .{acquire_result});
                return null;
            }
        } else if (acquire_result != c.VK_SUCCESS) {
            std.debug.print("[Z-GRAPHICS] beginCommandBuffer: vkAcquireNextImageKHR failed result={d}\n", .{acquire_result});
            return null;
        }
    }

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 0 });
    if (c.vkBeginCommandBuffer(surface.render_cmd, &begin_info) != c.VK_SUCCESS) return null;

    surface.current_cmd.cmd = surface.render_cmd;
    surface.current_cmd.pool = surface.render_pool;
    surface.current_cmd.render_pass_began = false;
    surface.current_cmd.has_active_render_pass = false;
    surface.current_cmd.active_render_pass = null;
    surface.current_cmd.active_samples = surface.msaa_samples;
    surface.current_cmd.active_color_attachment_count = 1;
    surface.current_cmd.pipeline_layout = null;
    surface.current_cmd.active_pipeline = null;
    surface.current_cmd.active_standard_pipeline = null;
    surface.current_cmd.active_standard_layout = null;
    surface.current_cmd.active_ycbcr_key = null;
    surface.current_cmd.current_descriptor_set = null;
    surface.current_cmd.last_descriptor_set = null;
    inline for (0..16) |i| {
        surface.current_cmd.last_bound_buffers[i] = null;
        surface.current_cmd.last_bound_offsets[i] = 0;
    }
    return &surface.current_cmd;
}

pub fn cmdClearColor(cmd: *VulkanCommandBuffer, r: f32, g: f32, b: f32, a: f32) void {
    if (builtin.os.tag != .linux) return;
    if (cmd.render_pass_began) return;
    const surface = cmd.surface;

    const fb = surface.framebuffer;

    if (surface.msaa_samples > 1) {
        const clear_values = [_]c.VkClearValue{
            .{ .color = .{ .float32 = .{ r, g, b, a } } },
            .{ .color = .{ .float32 = .{ 0, 0, 0, 0 } } },
            .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
        };
        const begin_info = std.mem.zeroInit(c.VkRenderPassBeginInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
            .renderPass = surface.render_pass,
            .framebuffer = fb,
            .renderArea = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = surface.width, .height = surface.height } },
            .clearValueCount = 3,
            .pClearValues = @as([*]const c.VkClearValue, @ptrCast(&clear_values)),
        });
        c.vkCmdBeginRenderPass(cmd.cmd, &begin_info, c.VK_SUBPASS_CONTENTS_INLINE);
    } else {
        const clear_value: c.VkClearValue = .{ .color = .{ .float32 = .{ r, g, b, a } } };
        const begin_info = std.mem.zeroInit(c.VkRenderPassBeginInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
            .renderPass = surface.render_pass,
            .framebuffer = fb,
            .renderArea = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = surface.width, .height = surface.height } },
            .clearValueCount = 1,
            .pClearValues = @as([*]const c.VkClearValue, @ptrCast(&clear_value)),
        });
        c.vkCmdBeginRenderPass(cmd.cmd, &begin_info, c.VK_SUBPASS_CONTENTS_INLINE);
    }
    cmd.render_pass_began = true;
    // Surface render pass signature (see createMainRenderPass in types.zig):
    // R8G8B8A8 color, D32 depth only under MSAA. For cmdBindPipeline.
    cmd.active_render_pass = surface.render_pass;
    cmd.active_samples = surface.msaa_samples;
    cmd.active_color_format = c.VK_FORMAT_R8G8B8A8_UNORM;
    cmd.active_depth_format = if (surface.msaa_samples > 1) c.VK_FORMAT_D32_SFLOAT else 0;
    cmd.active_color_attachment_count = 1;
    cmd.has_active_render_pass = true;

    const viewport = c.VkViewport{ .x = 0, .y = 0, .width = @floatFromInt(surface.width), .height = @floatFromInt(surface.height), .minDepth = 0, .maxDepth = 1 };
    c.vkCmdSetViewport(cmd.cmd, 0, 1, @as([*]const c.VkViewport, @ptrCast(&viewport)));
    const scissor = c.VkRect2D{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = surface.width, .height = surface.height } };
    c.vkCmdSetScissor(cmd.cmd, 0, 1, @as([*]const c.VkRect2D, @ptrCast(&scissor)));
}

pub fn cmdClearAttachments(cmd: *VulkanCommandBuffer, color: bool, depth: bool, stencil: bool, r: f32, g: f32, b: f32, a: f32) void {
    if (builtin.os.tag != .linux) return;
    const surface = cmd.surface;
    if (!cmd.render_pass_began) {
        const fb = surface.framebuffer;
        if (surface.msaa_samples > 1) {
            const clear_values = [_]c.VkClearValue{
                .{ .color = .{ .float32 = .{ r, g, b, a } } },
                .{ .color = .{ .float32 = .{ 0, 0, 0, 0 } } },
                .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
            };
            const begin_info = std.mem.zeroInit(c.VkRenderPassBeginInfo, .{
                .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
                .renderPass = surface.render_pass,
                .framebuffer = fb,
                .renderArea = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = surface.width, .height = surface.height } },
                .clearValueCount = 3,
                .pClearValues = @as([*]const c.VkClearValue, @ptrCast(&clear_values)),
            });
            c.vkCmdBeginRenderPass(cmd.cmd, &begin_info, c.VK_SUBPASS_CONTENTS_INLINE);
        } else {
            const clear_value: c.VkClearValue = .{ .color = .{ .float32 = .{ r, g, b, a } } };
            const begin_info = std.mem.zeroInit(c.VkRenderPassBeginInfo, .{
                .sType = c.VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
                .renderPass = surface.render_pass,
                .framebuffer = fb,
                .renderArea = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = surface.width, .height = surface.height } },
                .clearValueCount = 1,
                .pClearValues = @as([*]const c.VkClearValue, @ptrCast(&clear_value)),
            });
            c.vkCmdBeginRenderPass(cmd.cmd, &begin_info, c.VK_SUBPASS_CONTENTS_INLINE);
        }
        cmd.render_pass_began = true;
        cmd.active_render_pass = surface.render_pass;
        cmd.active_samples = surface.msaa_samples;
        cmd.active_color_format = c.VK_FORMAT_R8G8B8A8_UNORM;
        cmd.active_depth_format = if (surface.msaa_samples > 1) c.VK_FORMAT_D32_SFLOAT else 0;
        cmd.active_color_attachment_count = 1;
        cmd.has_active_render_pass = true;

        const viewport = c.VkViewport{ .x = 0, .y = 0, .width = @floatFromInt(surface.width), .height = @floatFromInt(surface.height), .minDepth = 0, .maxDepth = 1 };
        c.vkCmdSetViewport(cmd.cmd, 0, 1, @as([*]const c.VkViewport, @ptrCast(&viewport)));
        const scissor = c.VkRect2D{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = surface.width, .height = surface.height } };
        c.vkCmdSetScissor(cmd.cmd, 0, 1, @as([*]const c.VkRect2D, @ptrCast(&scissor)));
    }

    var attachments: [3]c.VkClearAttachment = undefined;
    var attachment_count: u32 = 0;

    if (color) {
        attachments[attachment_count] = .{
            .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT,
            .colorAttachment = 0,
            .clearValue = .{ .color = .{ .float32 = .{ r, g, b, a } } },
        };
        attachment_count += 1;
    }

    if (depth and stencil) {
        attachments[attachment_count] = .{
            .aspectMask = c.VK_IMAGE_ASPECT_DEPTH_BIT | c.VK_IMAGE_ASPECT_STENCIL_BIT,
            .colorAttachment = 0,
            .clearValue = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
        };
        attachment_count += 1;
    } else {
        if (depth) {
            attachments[attachment_count] = .{
                .aspectMask = c.VK_IMAGE_ASPECT_DEPTH_BIT,
                .colorAttachment = 0,
                .clearValue = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
            };
            attachment_count += 1;
        }
        if (stencil) {
            attachments[attachment_count] = .{
                .aspectMask = c.VK_IMAGE_ASPECT_STENCIL_BIT,
                .colorAttachment = 0,
                .clearValue = .{ .depthStencil = .{ .depth = 1.0, .stencil = 0 } },
            };
            attachment_count += 1;
        }
    }

    if (attachment_count == 0) return;

    const clear_rect = c.VkClearRect{
        .rect = .{ .offset = .{ .x = 0, .y = 0 }, .extent = .{ .width = surface.width, .height = surface.height } },
        .baseArrayLayer = 0,
        .layerCount = 1,
    };

    c.vkCmdClearAttachments(cmd.cmd, attachment_count, @as([*]const c.VkClearAttachment, @ptrCast(&attachments)), 1, @as([*]const c.VkClearRect, @ptrCast(&clear_rect)));
}

pub fn cmdSetViewport(cmd: *VulkanCommandBuffer, x: f32, y: f32, width: f32, height: f32, min_depth: f32, max_depth: f32) void {
    if (builtin.os.tag != .linux) return;
    const viewport = c.VkViewport{ .x = x, .y = y, .width = width, .height = height, .minDepth = min_depth, .maxDepth = max_depth };
    c.vkCmdSetViewport(cmd.cmd, 0, 1, @as([*]const c.VkViewport, @ptrCast(&viewport)));
}

pub fn cmdSetScissor(cmd: *VulkanCommandBuffer, x: i32, y: i32, width: u32, height: u32) void {
    if (builtin.os.tag != .linux) return;
    const scissor = c.VkRect2D{ .offset = .{ .x = x, .y = y }, .extent = .{ .width = width, .height = height } };
    c.vkCmdSetScissor(cmd.cmd, 0, 1, @as([*]const c.VkRect2D, @ptrCast(&scissor)));
}

pub fn submitCommandBuffer(surface: *VulkanSurface, cmd: *VulkanCommandBuffer) void {
    if (builtin.os.tag != .linux) return;
    if (cmd.render_pass_began) c.vkCmdEndRenderPass(cmd.cmd);
    cmd.render_pass_began = false;
    cmd.has_active_render_pass = false;
    cmd.active_render_pass = null;

    // Presentation: blit the offscreen render target into the acquired
    // swapchain image. Rendering never targets the swapchain directly, which
    // keeps the render pass format and size independent of the presentation
    // surface.
    if (surface.swapchain != null and surface.image_index < surface.image_count) {
        const swapchain_image = surface.swapchain_images[surface.image_index];

        var src_barrier: c.VkImageMemoryBarrier = .{
            .sType = 45,
            .srcAccessMask = c.VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT,
            .dstAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT,
            .oldLayout = c.VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
            .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
            .image = surface.image,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
        };
        c.vkCmdPipelineBarrier(cmd.cmd, c.VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&src_barrier));

        // The previous contents are discarded: the blit covers the whole image.
        var dst_barrier: c.VkImageMemoryBarrier = .{
            .sType = 45,
            .srcAccessMask = 0,
            .dstAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT,
            .oldLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
            .image = swapchain_image,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
        };
        c.vkCmdPipelineBarrier(cmd.cmd, c.VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&dst_barrier));

        const blit_region = c.VkImageBlit{
            .srcSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = 0, .baseArrayLayer = 0, .layerCount = 1 },
            .srcOffsets = .{
                .{ .x = 0, .y = 0, .z = 0 },
                .{ .x = @intCast(surface.width), .y = @intCast(surface.height), .z = 1 },
            },
            .dstSubresource = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = 0, .baseArrayLayer = 0, .layerCount = 1 },
            .dstOffsets = .{
                .{ .x = 0, .y = 0, .z = 0 },
                .{ .x = @intCast(surface.width), .y = @intCast(surface.height), .z = 1 },
            },
        };
        c.vkCmdBlitImage(cmd.cmd, surface.image, c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, swapchain_image, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, @ptrCast(&blit_region), c.VK_FILTER_NEAREST);

        var present_barrier: c.VkImageMemoryBarrier = .{
            .sType = 45,
            .srcAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT,
            .dstAccessMask = 0,
            .oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
            .newLayout = c.VK_IMAGE_LAYOUT_PRESENT_SRC_KHR,
            .image = swapchain_image,
            .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
        };
        c.vkCmdPipelineBarrier(cmd.cmd, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, 0, 0, null, 0, null, 1, @ptrCast(&present_barrier));
    }

    _ = c.vkEndCommandBuffer(cmd.cmd);

    var submit_info = std.mem.zeroInit(c.VkSubmitInfo, .{ .sType = c.VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = @as([*]const c.VkCommandBuffer, @ptrCast(&cmd.cmd)) });
    // The first use of the acquired swapchain image is now a transfer write.
    const wait_stage: u32 = c.VK_PIPELINE_STAGE_TRANSFER_BIT;
    var wait_semaphore = surface.image_available_semaphore;
    var signal_semaphore = surface.render_finished_semaphores[surface.image_index];
    if (surface.swapchain != null) {
        submit_info.waitSemaphoreCount = 1;
        submit_info.pWaitSemaphores = @as(?*const anyopaque, @ptrCast(&wait_semaphore));
        submit_info.pWaitDstStageMask = @as(*const u32, &wait_stage);
        submit_info.signalSemaphoreCount = 1;
        submit_info.pSignalSemaphores = @as(?*const anyopaque, @ptrCast(&signal_semaphore));
    }

    const reset_res = c.vkResetFences(surface.device, 1, @as([*]const c.VkFence, @ptrCast(&surface.fence)));
    if (reset_res != c.VK_SUCCESS) {
        if (surface.swapchain != null) consumeAcquireSemaphore(surface);
        return;
    }
    const submit_res = c.vkQueueSubmit(surface.graphics_queue, 1, @as([*]const c.VkSubmitInfo, @ptrCast(&submit_info)), surface.fence);
    if (submit_res != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] submitCommandBuffer: vkQueueSubmit failed result={d}\n", .{submit_res});
        if (surface.swapchain != null) consumeAcquireSemaphore(surface);
        return;
    }
    // Wait lazily in waitFenceIfPending() before reusing the command pool,
    // buffers, textures, or fence so vkQueuePresentKHR and CPU event work
    // overlap with GPU execution.
}

pub fn cmdBindTexture(cmd: *VulkanCommandBuffer, texture: *VulkanTexture, binding: u32) void {
    if (builtin.os.tag != .linux) return;
    if (cmd.pipeline_layout == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: cmdBindTexture skipped: pipeline_layout is null\n", .{});
        return;
    }
    if (texture.descriptor_set == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: cmdBindTexture skipped: texture descriptor_set is null (ycbcr={any})\n", .{texture.ycbcr_key != null});
        return;
    }

    if (texture.ycbcr_key) |key| {
        const already_bound = if (cmd.active_ycbcr_key) |active_key| active_key.eql(key) else false;
        if (!already_bound) {
            const pipeline = cmd.active_pipeline orelse {
                std.debug.print("[Z-GRAPHICS] ERROR: cmdBindTexture: YCbCr texture bound with no active graphics pipeline\n", .{});
                return;
            };
            const ycbcr_pipe = mod_pipeline.getOrCreateYcbcrPipelineForCmd(cmd, pipeline, key) orelse {
                std.debug.print("[Z-GRAPHICS] ERROR: cmdBindTexture: failed to obtain YCbCr pipeline; skipping bind\n", .{});
                return;
            };
            c.vkCmdBindPipeline(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, ycbcr_pipe.pipeline);
            cmd.pipeline_layout = ycbcr_pipe.layout;
            cmd.active_ycbcr_key = key;
        }
    } else if (cmd.active_ycbcr_key != null) {
        if (cmd.active_standard_pipeline != null and cmd.active_standard_layout != null) {
            c.vkCmdBindPipeline(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, cmd.active_standard_pipeline);
            cmd.pipeline_layout = cmd.active_standard_layout;
        }
        cmd.active_ycbcr_key = null;
    }

    cmd.current_descriptor_set = texture.descriptor_set;
    const sets = [_]c.VkDescriptorSet{texture.descriptor_set};
    c.vkCmdBindDescriptorSets(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, cmd.pipeline_layout.?, binding, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&sets)), 0, null);
}

pub fn cmdBindVertexBuffer(cmd: *VulkanCommandBuffer, buffer: *VulkanBuffer, offset: u64) void {
    if (builtin.os.tag != .linux) return;
    c.vkCmdBindVertexBuffers(cmd.cmd, 0, 1, @as([*]const c.VkBuffer, @ptrCast(&buffer.buffer)), @as([*]const u64, @ptrCast(&offset)));
}

pub fn cmdDraw(cmd: *VulkanCommandBuffer, vertex_count: u32, instance_count: u32, first_vertex: u32, first_instance: u32) void {
    if (builtin.os.tag != .linux) return;
    c.vkCmdDraw(cmd.cmd, vertex_count, instance_count, first_vertex, first_instance);
}

pub fn cmdBindVertexBuffers(cmd: *VulkanCommandBuffer, first_binding: u32, buffers: []const *VulkanBuffer, offsets: []const u64) void {
    if (builtin.os.tag != .linux) return;
    var vk_buffers: [16]c.VkBuffer = undefined;
    const count = @min(buffers.len, 16);
    for (buffers[0..count], 0..) |buf, i| {
        vk_buffers[i] = buf.buffer;
    }
    c.vkCmdBindVertexBuffers(cmd.cmd, first_binding, @intCast(count), @as([*]const c.VkBuffer, @ptrCast(&vk_buffers)), offsets.ptr);
}

pub fn cmdDrawInstanced(cmd: *VulkanCommandBuffer, vertex_count: u32, instance_count: u32, first_vertex: u32, first_instance: u32) void {
    if (builtin.os.tag != .linux) return;
    c.vkCmdDraw(cmd.cmd, vertex_count, instance_count, first_vertex, first_instance);
}

pub fn cmdBindIndexBuffer(cmd: *VulkanCommandBuffer, buffer: *VulkanBuffer, offset: u64, index_type: u32) void {
    if (builtin.os.tag != .linux) return;
    c.vkCmdBindIndexBuffer(cmd.cmd, buffer.buffer, offset, index_type);
}

pub fn cmdDrawIndexed(
    cmd: *VulkanCommandBuffer,
    index_count: u32,
    instance_count: u32,
    first_index: u32,
    vertex_offset: i32,
    first_instance: u32,
) void {
    if (builtin.os.tag != .linux) return;
    c.vkCmdDrawIndexed(cmd.cmd, index_count, instance_count, first_index, vertex_offset, first_instance);
}

pub fn cmdPushConstants(
    cmd: *VulkanCommandBuffer,
    pipeline: *VulkanPipeline,
    stage_flags: u32,
    offset: u32,
    size: u32,
    data: ?*const anyopaque,
) void {
    if (builtin.os.tag != .linux) return;
    if (data == null or size == 0) return;
    const layout = pipeline.layout orelse return;
    c.vkCmdPushConstants(cmd.cmd, layout, stage_flags, offset, size, data);
}

pub fn cmdCopyTexture(cmd: *VulkanCommandBuffer, src: *VulkanTexture, dst: *VulkanTexture) void {
    if (builtin.os.tag != .linux) return;

    // Transition src: GENERAL → TRANSFER_SRC_OPTIMAL
    var src_barrier: c.VkImageMemoryBarrier = .{
        .sType = 45,
        .srcAccessMask = c.VK_ACCESS_SHADER_READ_BIT,
        .dstAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT,
        .oldLayout = c.VK_IMAGE_LAYOUT_GENERAL,
        .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
        .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .image = src.image,
        .subresourceRange = .{
            .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT,
            .baseMipLevel = 0,
            .levelCount = 1,
            .baseArrayLayer = 0,
            .layerCount = 1,
        },
    };
    c.vkCmdPipelineBarrier(cmd.cmd, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&src_barrier));

    // Transition dst: GENERAL → TRANSFER_DST_OPTIMAL
    var dst_barrier: c.VkImageMemoryBarrier = .{
        .sType = 45,
        .srcAccessMask = c.VK_ACCESS_SHADER_READ_BIT,
        .dstAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT,
        .oldLayout = c.VK_IMAGE_LAYOUT_GENERAL,
        .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
        .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .image = dst.image,
        .subresourceRange = .{
            .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT,
            .baseMipLevel = 0,
            .levelCount = 1,
            .baseArrayLayer = 0,
            .layerCount = 1,
        },
    };
    c.vkCmdPipelineBarrier(cmd.cmd, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&dst_barrier));

    // Copy image
    const copy_region = c.VkImageCopy{
        .srcSubresource = .{
            .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT,
            .mipLevel = 0,
            .baseArrayLayer = 0,
            .layerCount = 1,
        },
        .srcOffset = .{},
        .dstSubresource = .{
            .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT,
            .mipLevel = 0,
            .baseArrayLayer = 0,
            .layerCount = 1,
        },
        .dstOffset = .{},
        .extent = .{ .width = src.width, .height = src.height, .depth = 1 },
    };
    c.vkCmdCopyImage(cmd.cmd, src.image, c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, dst.image, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, @as([*]const c.VkImageCopy, @ptrCast(&copy_region)));

    // Transition src back: TRANSFER_SRC_OPTIMAL → GENERAL
    src_barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    src_barrier.newLayout = c.VK_IMAGE_LAYOUT_GENERAL;
    src_barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT;
    src_barrier.dstAccessMask = c.VK_ACCESS_SHADER_READ_BIT;
    c.vkCmdPipelineBarrier(cmd.cmd, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&src_barrier));

    // Transition dst back: TRANSFER_DST_OPTIMAL → GENERAL
    dst_barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
    dst_barrier.newLayout = c.VK_IMAGE_LAYOUT_GENERAL;
    dst_barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT;
    dst_barrier.dstAccessMask = c.VK_ACCESS_SHADER_READ_BIT;
    c.vkCmdPipelineBarrier(cmd.cmd, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&dst_barrier));
}

pub fn beginLayer(cmd: *VulkanCommandBuffer, layer_id: u32, x: f32, y: f32, width: f32, height: f32, opacity: f32) void {
    if (builtin.os.tag != .linux) return;
    cmd.current_layer = .{
        .layer_id = layer_id,
        .x = x,
        .y = y,
        .width = width,
        .height = height,
        .opacity = opacity,
        .active = true,
    };
    if (cmd.pipeline_layout) |layout| {
        const pc = LayerPushConstants{ .x = x, .y = y, .width = width, .height = height, .opacity = opacity };
        c.vkCmdPushConstants(cmd.cmd, layout, c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT, 0, @sizeOf(LayerPushConstants), &pc);
    }
}

pub fn endLayer(cmd: *VulkanCommandBuffer) void {
    if (builtin.os.tag != .linux) return;
    cmd.current_layer = .{};
}

pub var global_layer_order: [64]u32 = undefined;

pub var global_layer_count: u32 = 0;

pub fn setLayerOrder(order: [*]const u32, count: u32) void {
    const cpy_count = @min(count, 64);
    @memcpy(global_layer_order[0..cpy_count], order[0..cpy_count]);
    global_layer_count = cpy_count;
}
