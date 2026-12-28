const std = @import("std");
const zgraphics = @import("../lib.zig");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_types = @import("types.zig");
const waitFenceIfPending = mod_types.waitFenceIfPending;
const submitAndWait = mod_types.submitAndWait;
const VulkanSurface = mod_types.VulkanSurface;
const VulkanTexture = mod_types.VulkanTexture;
const YcbcrKey = mod_types.YcbcrKey;
const is_android = mod_types.is_android;
const mod_surface = @import("surface.zig");

fn bytesPerPixel(vk_format: c.VkFormat) u32 {
    return if (vk_format == c.VK_FORMAT_R8_UNORM) 1 else 4;
}

pub fn uploadTexture(surface: *VulkanSurface, texture: *VulkanTexture, data: ?*const anyopaque, dataLen: usize) bool {
    if (builtin.os.tag != .linux) return false;
    if (data == null or dataLen == 0) return false;

    const is_yuv_upload = texture.format == .YUV420_3Plane or texture.format == .NV12_2Plane or texture.format == .P010_10bit;
    const staging_size = if (is_yuv_upload) @as(u64, texture.width) * @as(u64, texture.height) * 4 else dataLen;
    const staging_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = staging_size,
        .usage = c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });

    var staging: c.VkBuffer = null;
    var r = c.vkCreateBuffer(surface.device, &staging_info, null, &staging);
    if (r != c.VK_SUCCESS) return false;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, staging, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = 0,
    });

    const props = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    var found: ?u32 = null;
    var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
    for (0..mem_props.memoryTypeCount) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
            if ((mem_props.memoryTypes[i].propertyFlags & props) == props) {
                found = @intCast(i);
                break;
            }
        }
    }
    alloc_info.memoryTypeIndex = found orelse {
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    };

    var staging_mem: c.VkDeviceMemory = null;
    r = c.vkAllocateMemory(surface.device, &alloc_info, null, &staging_mem);
    if (r != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }
    r = c.vkBindBufferMemory(surface.device, staging, staging_mem, 0);
    if (r != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    var data_ptr: ?*anyopaque = null;
    r = c.vkMapMemory(surface.device, staging_mem, 0, staging_size, 0, &data_ptr);
    if (r != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }
    const early_is_yuv = texture.format == .YUV420_3Plane or texture.format == .NV12_2Plane or texture.format == .P010_10bit;
    if (!early_is_yuv) {
        const copy_n = @min(dataLen, staging_size);
        @memcpy(@as([*]u8, @ptrCast(@alignCast(data_ptr)))[0..copy_n], @as([*]const u8, @ptrCast(@alignCast(data)))[0..copy_n]);
    }
    c.vkUnmapMemory(surface.device, staging_mem);

    if (surface.transfer_pool == null or surface.transfer_cmd == null) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    waitFenceIfPending(surface);
    waitFenceIfPending(surface);
    _ = c.vkResetCommandPool(surface.device, surface.transfer_pool, 0);

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 1 }); // VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT
    r = c.vkBeginCommandBuffer(surface.transfer_cmd, &begin_info);

    const is_yuv_3plane = texture.format == .YUV420_3Plane;
    const is_nv12 = texture.format == .NV12_2Plane;
    const is_p010 = texture.format == .P010_10bit;
    const is_multiplane = is_yuv_3plane or is_nv12 or is_p010;

    if (is_multiplane) {
        const w = texture.width;
        const h = texture.height;
        const y_size = @as(u64, w) * @as(u64, h);
        const uv_size = @as(u64, w / 2) * @as(u64, h / 2);
        const rgba_size = y_size * 4;

        var rgba_buf = std.heap.page_allocator.alloc(u8, rgba_size) catch {
            c.vkFreeMemory(surface.device, staging_mem, null);
            c.vkDestroyBuffer(surface.device, staging, null);
            return false;
        };
        defer std.heap.page_allocator.free(rgba_buf);

        const src = @as([*]const u8, @ptrCast(@alignCast(data)));

        if (is_yuv_3plane) {
            const y_plane = src;
            const u_plane = y_plane + y_size;
            const v_plane = u_plane + uv_size;

            var row: u32 = 0;
            while (row < h) : (row += 1) {
                var col: u32 = 0;
                while (col < w) : (col += 1) {
                    const y_val = y_plane[row * w + col];
                    const u_val = u_plane[(row / 2) * (w / 2) + (col / 2)];
                    const v_val = v_plane[(row / 2) * (w / 2) + (col / 2)];
                    const y_f = @as(f32, @floatFromInt(y_val)) - 16.0;
                    const u_f = @as(f32, @floatFromInt(u_val)) - 128.0;
                    const v_f = @as(f32, @floatFromInt(v_val)) - 128.0;
                    const r_clamped: u8 = @intCast(@max(0, @min(255, @as(i32, @intFromFloat(1.164 * y_f + 1.596 * v_f)))));
                    const g_clamped: u8 = @intCast(@max(0, @min(255, @as(i32, @intFromFloat(1.164 * y_f - 0.392 * u_f - 0.813 * v_f)))));
                    const b_clamped: u8 = @intCast(@max(0, @min(255, @as(i32, @intFromFloat(1.164 * y_f + 2.017 * u_f)))));
                    const idx = (row * w + col) * 4;
                    rgba_buf[idx] = r_clamped;
                    rgba_buf[idx + 1] = g_clamped;
                    rgba_buf[idx + 2] = b_clamped;
                    rgba_buf[idx + 3] = 255;
                }
            }
        } else {
            const copy_len = @min(dataLen, rgba_size);
            @memcpy(rgba_buf[0..copy_len], src[0..copy_len]);
            if (copy_len < rgba_size) {
                @memset(rgba_buf[copy_len..rgba_size], 0);
            }
        }

        var mapped_ptr: ?*anyopaque = null;
        r = c.vkMapMemory(surface.device, staging_mem, 0, rgba_size, 0, &mapped_ptr);
        if (r != c.VK_SUCCESS) {
            c.vkFreeMemory(surface.device, staging_mem, null);
            c.vkDestroyBuffer(surface.device, staging, null);
            return false;
        }
        const copy_n = @min(rgba_size, rgba_buf.len);
        @memcpy(@as([*]u8, @ptrCast(@alignCast(mapped_ptr)))[0..copy_n], rgba_buf[0..copy_n]);
        c.vkUnmapMemory(surface.device, staging_mem);

        var barrier: c.VkImageMemoryBarrier = undefined;
        barrier.sType = 45;
        barrier.pNext = null;
        barrier.srcAccessMask = 0;
        barrier.dstAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT;
        barrier.oldLayout = c.VK_IMAGE_LAYOUT_UNDEFINED;
        barrier.newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
        barrier.srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED;
        barrier.dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED;
        barrier.image = texture.image;
        barrier.subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 };

        c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

        var region: c.VkBufferImageCopy = std.mem.zeroes(c.VkBufferImageCopy);
        region.bufferOffset = 0;
        region.imageSubresource.aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT;
        region.imageSubresource.mipLevel = 0;
        region.imageSubresource.baseArrayLayer = 0;
        region.imageSubresource.layerCount = 1;
        region.imageOffset = .{ .x = 0, .y = 0, .z = 0 };
        region.imageExtent = .{ .width = w, .height = h, .depth = 1 };

        c.vkCmdCopyBufferToImage(surface.transfer_cmd, staging, texture.image, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, @ptrCast(&region));

        barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
        barrier.newLayout = c.VK_IMAGE_LAYOUT_GENERAL;
        barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT;
        barrier.dstAccessMask = c.VK_ACCESS_SHADER_READ_BIT;
        c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));
    } else {
        var barrier: c.VkImageMemoryBarrier = undefined;
        barrier.sType = 45;
        if (barrier.sType != 45) @panic("VkImageMemoryBarrier sType must be 45");
        barrier.pNext = null;
        barrier.srcAccessMask = 0;
        barrier.dstAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT;
        barrier.oldLayout = c.VK_IMAGE_LAYOUT_UNDEFINED;
        barrier.newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
        barrier.srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED;
        barrier.dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED;
        barrier.image = texture.image;
        barrier.subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 };

        c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

        var region: c.VkBufferImageCopy = std.mem.zeroes(c.VkBufferImageCopy);
        region.bufferOffset = 0;
        region.bufferRowLength = 0;
        region.bufferImageHeight = 0;
        region.imageSubresource.aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT;
        region.imageSubresource.mipLevel = 0;
        region.imageSubresource.baseArrayLayer = 0;
        region.imageSubresource.layerCount = 1;
        region.imageOffset = .{ .x = 0, .y = 0, .z = 0 };
        region.imageExtent = .{ .width = texture.width, .height = texture.height, .depth = 1 };

        c.vkCmdCopyBufferToImage(surface.transfer_cmd, staging, texture.image, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, @ptrCast(&region));

        barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
        barrier.newLayout = c.VK_IMAGE_LAYOUT_GENERAL;
        barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT;
        barrier.dstAccessMask = c.VK_ACCESS_SHADER_READ_BIT;

        c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));
    }

    r = c.vkEndCommandBuffer(surface.transfer_cmd);
    const submitted = submitAndWait(surface, surface.transfer_cmd);

    c.vkFreeMemory(surface.device, staging_mem, null);
    c.vkDestroyBuffer(surface.device, staging, null);

    return submitted;
}

pub fn mapYUVFormat(format: zgraphics.ZawraGraphicsTextureFormat) c.VkFormat {
    return switch (format) {
        .YUV420_3Plane => c.VK_FORMAT_R8G8B8A8_UNORM,
        .NV12_2Plane => c.VK_FORMAT_R8G8B8A8_UNORM,
        .P010_10bit => c.VK_FORMAT_R8G8B8A8_UNORM,
        else => c.VK_FORMAT_R8G8B8A8_UNORM,
    };
}

pub fn allocateDescriptorSetWithLayout(
    surface: *VulkanSurface,
    layout: c.VkDescriptorSetLayout,
    sampler: c.VkSampler,
    image_view: c.VkImageView,
) ?c.VkDescriptorSet {
    if (surface.descriptor_pool == null or layout == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: allocateDescriptorSetWithLayout: null pool or layout (pool={any} layout={any})\n", .{ surface.descriptor_pool, layout });
        return null;
    }
    var descriptor_set: c.VkDescriptorSet = null;
    const alloc_info = c.VkDescriptorSetAllocateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
        .pNext = null,
        .descriptorPool = surface.descriptor_pool,
        .descriptorSetCount = 1,
        .pSetLayouts = @as([*]const c.VkDescriptorSetLayout, @ptrCast(&layout)),
    };
    const result = c.vkAllocateDescriptorSets(surface.device, &alloc_info, &descriptor_set);
    if (result != 0) {
        std.debug.print("[Z-GRAPHICS] ERROR: allocateDescriptorSetWithLayout FAILED: result={d} pool={any} layout={any}\n", .{ result, surface.descriptor_pool, layout });
        return null;
    }

    const image_info = c.VkDescriptorImageInfo{
        .sampler = sampler,
        .imageView = image_view,
        .imageLayout = c.VK_IMAGE_LAYOUT_GENERAL,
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
    return descriptor_set;
}

pub fn allocateDescriptorSet(surface: *VulkanSurface, sampler: c.VkSampler, image_view: c.VkImageView) ?c.VkDescriptorSet {
    return allocateDescriptorSetWithLayout(surface, surface.descriptor_set_layout, sampler, image_view);
}

pub fn createYUVTexture(surface: *VulkanSurface, desc: *const zgraphics.ZawraGraphicsTextureDesc) ?*VulkanTexture {
    if (builtin.os.tag != .linux) return null;

    const vk_format = c.VK_FORMAT_R8G8B8A8_UNORM;

    const image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .extent = .{ .width = desc.width, .height = desc.height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .format = vk_format,
        .tiling = c.VK_IMAGE_TILING_OPTIMAL,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .usage = c.VK_IMAGE_USAGE_TRANSFER_DST_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
    });

    var image: c.VkImage = null;
    if (c.vkCreateImage(surface.device, &image_info, null, &image) != c.VK_SUCCESS) {
        return null;
    }

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetImageMemoryRequirements(surface.device, image, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = undefined,
    });

    const props = c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT;
    var found: ?u32 = null;
    for (0..32) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
            var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
            c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
            if ((mem_props.memoryTypes[i].propertyFlags & props) == props) {
                found = @intCast(i);
                break;
            }
        }
    }
    alloc_info.memoryTypeIndex = found orelse {
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };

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

    const sampler_info = std.mem.zeroInit(c.VkSamplerCreateInfo, .{
        .sType = 31,
        .magFilter = 1,
        .minFilter = 1,
        .addressModeU = 1,
        .addressModeV = 1,
        .addressModeW = 1,
        .anisotropyEnable = 0,
        .unnormalizedCoordinates = 0,
        .compareEnable = 0,
        .compareOp = 0,
        .mipmapMode = 0,
    });
    var sampler: c.VkSampler = null;
    if (c.vkCreateSampler(surface.device, &sampler_info, null, &sampler) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
        .image = image,
        .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
        .format = vk_format,
        .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
    });

    var view: c.VkImageView = null;
    if (c.vkCreateImageView(surface.device, &view_info, null, &view) != c.VK_SUCCESS) {
        c.vkDestroySampler(surface.device, sampler, null);
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const tex = std.heap.c_allocator.create(VulkanTexture) catch {
        c.vkDestroyImageView(surface.device, view, null);
        c.vkDestroySampler(surface.device, sampler, null);
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };
    tex.* = .{ .image = image, .memory = memory, .view = view, .width = desc.width, .height = desc.height, .sampler = sampler, .descriptor_set = null, .ycbcr_conversion = null, .format = desc.format, .vk_format = vk_format };

    if (surface.descriptor_set_layout != null and surface.descriptor_pool != null) {
        tex.descriptor_set = allocateDescriptorSet(surface, sampler, view) orelse tex.descriptor_set;
    }

    if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createYUVTexture: success, format={} {}x{}\n", .{ vk_format, desc.width, desc.height });
    surface.retainChild();
    return tex;
}

pub fn createTexture(surface: *VulkanSurface, desc: *const zgraphics.ZawraGraphicsTextureDesc) ?*VulkanTexture {
    if (builtin.os.tag != .linux) return null;

    const is_yuv = switch (desc.format) {
        .YUV420_3Plane, .NV12_2Plane, .P010_10bit => true,
        else => false,
    };
    if (is_yuv) return createYUVTexture(surface, desc);

    _ = desc.external_handle;
    const vk_format: c.VkFormat = switch (desc.format) {
        .R8_Unorm => c.VK_FORMAT_R8_UNORM,
        .B8G8R8A8_Unorm => c.VK_FORMAT_B8G8R8A8_UNORM,
        else => c.VK_FORMAT_R8G8B8A8_UNORM,
    };
    const image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .extent = .{ .width = desc.width, .height = desc.height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .format = vk_format,
        .tiling = c.VK_IMAGE_TILING_OPTIMAL,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .usage = c.VK_IMAGE_USAGE_TRANSFER_SRC_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
    });

    var image: c.VkImage = null;
    if (c.vkCreateImage(surface.device, &image_info, null, &image) != c.VK_SUCCESS) return null;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetImageMemoryRequirements(surface.device, image, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = undefined,
    });

    const props = c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT;
    var found: ?u32 = null;
    for (0..32) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
            var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
            c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
            if ((mem_props.memoryTypes[i].propertyFlags & props) == props) {
                found = @intCast(i);
                break;
            }
        }
    }
    alloc_info.memoryTypeIndex = found orelse {
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };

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

    // Swizzle R8_UNORM to (r, r, r, r) so shaders sampling either .r or .a
    // (including ui_sdf.frag's max(texSample.r, texSample.a)) read coverage
    // instead of Vulkan's default (r, 0, 0, 1) alpha = 1.0.
    const components: c.VkComponentMapping = if (vk_format == c.VK_FORMAT_R8_UNORM) .{
        .r = @as(u32, c.VK_COMPONENT_SWIZZLE_R),
        .g = @as(u32, c.VK_COMPONENT_SWIZZLE_R),
        .b = @as(u32, c.VK_COMPONENT_SWIZZLE_R),
        .a = @as(u32, c.VK_COMPONENT_SWIZZLE_R),
    } else .{
        .r = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
        .g = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
        .b = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
        .a = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
    };
    const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
        .image = image,
        .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
        .format = vk_format,
        .components = components,
        .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
    });

    var view: c.VkImageView = null;
    if (c.vkCreateImageView(surface.device, &view_info, null, &view) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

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
        .compareOp = 0, // VK_COMPARE_OP_NEVER
        .mipmapMode = 0, // VK_SAMPLER_MIPMAP_MODE_NEAREST
    });
    var sampler: c.VkSampler = null;
    if (c.vkCreateSampler(surface.device, &sampler_info, null, &sampler) != c.VK_SUCCESS) {
        c.vkDestroyImageView(surface.device, view, null);
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const tex = std.heap.c_allocator.create(VulkanTexture) catch {
        c.vkDestroySampler(surface.device, sampler, null);
        c.vkDestroyImageView(surface.device, view, null);
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };
    // Record the actual Vulkan image format created above (R8_UNORM or R8G8B8A8_UNORM).
    tex.* = .{ .image = image, .memory = memory, .view = view, .width = desc.width, .height = desc.height, .sampler = sampler, .descriptor_set = null, .ycbcr_conversion = null, .format = desc.format, .vk_format = vk_format };

    if (surface.descriptor_set_layout != null and surface.descriptor_pool != null) {
        tex.descriptor_set = allocateDescriptorSet(surface, sampler, view) orelse tex.descriptor_set;
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createTexture: descriptor_set={any}\n", .{tex.descriptor_set});
    } else {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] createTexture: WARNING - descriptor_set_layout={any} descriptor_pool={any}\n", .{ surface.descriptor_set_layout, surface.descriptor_pool });
    }
    surface.retainChild();
    return tex;
}

/// Maps a DRM FourCC format to the Vulkan format used for the imported image.
pub fn drmFormatToVk(drm_format: u32) c.VkFormat {
    return switch (drm_format) {
        c.DRM_FORMAT_XRGB8888 => c.VK_FORMAT_B8G8R8A8_UNORM,
        c.DRM_FORMAT_XBGR8888 => c.VK_FORMAT_R8G8B8A8_UNORM,
        c.DRM_FORMAT_ARGB8888 => c.VK_FORMAT_B8G8R8A8_UNORM,
        c.DRM_FORMAT_ABGR8888 => c.VK_FORMAT_R8G8B8A8_UNORM,
        else => c.VK_FORMAT_R8G8B8A8_UNORM,
    };
}

/// Picks the first memory type reported as compatible with the imported fd.
pub fn findImportedMemoryType(surface: *VulkanSurface, fd_props: c.VkMemoryFdPropertiesKHR) ?u32 {
    if (fd_props.memoryTypeBits == 0) return null;
    var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
    var index: u32 = 0;
    while (index < mem_props.memoryTypeCount) : (index += 1) {
        if (fd_props.memoryTypeBits & (@as(u32, 1) << @intCast(index)) != 0) return index;
    }
    return null;
}

pub fn queryFdMemoryTypes(surface: *VulkanSurface, fd: i32, handle_type: u32) ?c.VkMemoryFdPropertiesKHR {
    if (is_android) return null;
    const pfn = @as(?c.PFN_vkGetMemoryFdPropertiesKHR, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(surface.device, "vkGetMemoryFdPropertiesKHR")))) orelse return null;
    var props = std.mem.zeroInit(c.VkMemoryFdPropertiesKHR, .{});
    if (pfn(surface.device, handle_type, fd, &props) != c.VK_SUCCESS) return null;
    if (props.memoryTypeBits == 0) return null;
    return props;
}

/// Brings an imported image into VK_IMAGE_LAYOUT_GENERAL so the sampler can
/// read it. The contents are preserved (old layout GENERAL, not UNDEFINED).
pub fn transitionImportedImage(surface: *VulkanSurface, image: c.VkImage) bool {
    if (surface.transfer_pool == null or surface.transfer_cmd == null) return false;
    waitFenceIfPending(surface);
    _ = c.vkResetCommandPool(surface.device, surface.transfer_pool, 0);

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 1 });
    if (c.vkBeginCommandBuffer(surface.transfer_cmd, &begin_info) != c.VK_SUCCESS) return false;

    var barrier: c.VkImageMemoryBarrier = .{
        .sType = 45,
        .srcAccessMask = 0,
        .dstAccessMask = c.VK_ACCESS_SHADER_READ_BIT,
        .oldLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .newLayout = c.VK_IMAGE_LAYOUT_GENERAL,
        .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .image = image,
        .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
    };
    c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));
    _ = c.vkEndCommandBuffer(surface.transfer_cmd);
    return submitAndWait(surface, surface.transfer_cmd);
}

/// Builds the texture object (view, sampler, descriptor set) around an image
/// whose memory has already been imported.
pub fn finishImportedTexture(
    surface: *VulkanSurface,
    image: c.VkImage,
    memory: c.VkDeviceMemory,
    width: u32,
    height: u32,
    vk_format: c.VkFormat,
    format: zgraphics.ZawraGraphicsTextureFormat,
    force_opaque_alpha: bool,
) ?*VulkanTexture {
    const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
        .image = image,
        .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
        .format = vk_format,
        .components = .{
            .r = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
            .g = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
            .b = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
            .a = @as(u32, if (force_opaque_alpha) c.VK_COMPONENT_SWIZZLE_ONE else c.VK_COMPONENT_SWIZZLE_IDENTITY),
        },
        .subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 },
    });
    var view: c.VkImageView = null;
    if (c.vkCreateImageView(surface.device, &view_info, null, &view) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const sampler_info = std.mem.zeroInit(c.VkSamplerCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
        .magFilter = 1,
        .addressModeU = 1,
        .addressModeV = 1,
        .addressModeW = 1,
        .anisotropyEnable = 0,
        .unnormalizedCoordinates = 0,
        .compareEnable = 0,
        .compareOp = 0,
        .mipmapMode = 0,
    });
    var sampler: c.VkSampler = null;
    if (c.vkCreateSampler(surface.device, &sampler_info, null, &sampler) != c.VK_SUCCESS) {
        c.vkDestroyImageView(surface.device, view, null);
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const tex = std.heap.c_allocator.create(VulkanTexture) catch {
        c.vkDestroySampler(surface.device, sampler, null);
        c.vkDestroyImageView(surface.device, view, null);
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };
    tex.* = .{ .image = image, .memory = memory, .view = view, .width = width, .height = height, .sampler = sampler, .descriptor_set = null, .ycbcr_conversion = null, .format = format, .vk_format = vk_format };

    if (surface.descriptor_set_layout != null and surface.descriptor_pool != null) {
        tex.descriptor_set = allocateDescriptorSet(surface, sampler, view) orelse tex.descriptor_set;
    }
    surface.retainChild();
    return tex;
}

/// Legacy import path: takes an fd that is already usable by this device
/// (typically VK_EXTERNAL_MEMORY_HANDLE_TYPE_OPAQUE_FD_BIT from the same GPU).
/// For cross-device/cross-process dma-buf imports use importTextureDMABuf,
/// which also carries stride/offset/modifier metadata.
///
/// `fd` stays owned by the caller on both success and failure (duplicated
/// internally before `vkAllocateMemory`).
pub fn importTextureFD(surface: *VulkanSurface, fd: i32, desc: *const zgraphics.ZawraGraphicsTextureDesc) ?*VulkanTexture {
    if (builtin.os.tag != .linux or is_android) return null;
    if (fd < 0) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureFD: invalid fd={d}\n", .{fd});
        return null;
    }
    if (!surface.external_memory_enabled) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureFD: external memory not enabled\n", .{});
        return null;
    }
    if (desc.width == 0 or desc.height == 0) return null;

    const candidates = [_]struct { handle_type: u32, tiling: u32 }{
        .{ .handle_type = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_OPAQUE_FD_BIT, .tiling = c.VK_IMAGE_TILING_OPTIMAL },
        .{ .handle_type = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT, .tiling = c.VK_IMAGE_TILING_LINEAR },
    };

    for (candidates) |candidate| {
        const fd_props = queryFdMemoryTypes(surface, fd, candidate.handle_type) orelse continue;
        const memory_type_index = findImportedMemoryType(surface, fd_props) orelse continue;

        var external_image_info = std.mem.zeroInit(c.VkExternalMemoryImageCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO,
            .handleTypes = candidate.handle_type,
        });
        const image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
            .pNext = &external_image_info,
            .imageType = c.VK_IMAGE_TYPE_2D,
            .extent = .{ .width = desc.width, .height = desc.height, .depth = 1 },
            .mipLevels = 1,
            .arrayLayers = 1,
            .format = c.VK_FORMAT_R8G8B8A8_UNORM,
            .tiling = candidate.tiling,
            .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
            .usage = c.VK_IMAGE_USAGE_TRANSFER_DST_BIT | c.VK_IMAGE_USAGE_SAMPLED_BIT,
            .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
            .samples = c.VK_SAMPLE_COUNT_1_BIT,
        });

        var image: c.VkImage = null;
        if (c.vkCreateImage(surface.device, &image_info, null, &image) != c.VK_SUCCESS) continue;

        var mem_reqs: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(surface.device, image, &mem_reqs);

        const dup_fd = std.c.dup(fd);
        if (dup_fd < 0) {
            c.vkDestroyImage(surface.device, image, null);
            continue;
        }
        var import_fd_info = std.mem.zeroInit(c.VkImportMemoryFdInfoKHR, .{
            .sType = c.VK_STRUCTURE_TYPE_IMPORT_MEMORY_FD_INFO_KHR,
            .handleType = candidate.handle_type,
            .fd = dup_fd,
        });
        const alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .pNext = &import_fd_info,
            .allocationSize = mem_reqs.size,
            .memoryTypeIndex = memory_type_index,
        });

        var memory: c.VkDeviceMemory = null;
        if (c.vkAllocateMemory(surface.device, &alloc_info, null, &memory) != c.VK_SUCCESS) {
            _ = std.c.close(dup_fd);
            c.vkDestroyImage(surface.device, image, null);
            continue;
        }
        // Vulkan took ownership of dup_fd on vkAllocateMemory success;
        // caller's original `fd` remains owned by caller.
        if (c.vkBindImageMemory(surface.device, image, memory, 0) != c.VK_SUCCESS) {
            c.vkFreeMemory(surface.device, memory, null);
            c.vkDestroyImage(surface.device, image, null);
            continue;
        }
        if (!transitionImportedImage(surface, image)) {
            c.vkFreeMemory(surface.device, memory, null);
            c.vkDestroyImage(surface.device, image, null);
            continue;
        }

        const tex = finishImportedTexture(surface, image, memory, desc.width, desc.height, c.VK_FORMAT_R8G8B8A8_UNORM, desc.format, false);
        if (tex != null) {
            if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureFD: success, fd={d} {}x{} handleType=0x{x} tiling={d}\n", .{ fd, desc.width, desc.height, candidate.handle_type, candidate.tiling });
            return tex;
        }
        return null;
    }

    if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureFD: no compatible import path for fd={d}\n", .{fd});
    return null;
}

/// Imports a dma-buf described by ZawraGraphicsDMABufInfo.
///
/// Cleanly transfers FD ownership: vkAllocateMemory with VkImportMemoryFdInfoKHR
/// takes ownership of info.fd on success. If validation, vkCreateImage, or vkAllocateMemory
/// fails, info.fd is closed.
pub fn importTextureDMABuf(
    surface: *VulkanSurface,
    info: *const zgraphics.ZawraGraphicsDMABufInfo,
) ?*VulkanTexture {
    if (builtin.os.tag != .linux or is_android) return null;
    if (info.fd < 0 or !surface.external_memory_enabled) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABuf: invalid fd={d} or external memory disabled\n", .{info.fd});
        if (info.fd >= 0) _ = std.c.close(info.fd);
        return null;
    }
    if (info.width == 0 or info.height == 0 or info.stride == 0) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABuf: invalid {}x{} stride={d}\n", .{ info.width, info.height, info.stride });
        _ = std.c.close(info.fd);
        return null;
    }

    const vk_format = drmFormatToVk(info.drm_format);

    const fd_props = queryFdMemoryTypes(surface, info.fd, c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT) orelse {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABuf: fd is not importable as a dma-buf\n", .{});
        _ = std.c.close(info.fd);
        return null;
    };
    const memory_type_index = findImportedMemoryType(surface, fd_props) orelse {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABuf: no compatible memory type\n", .{});
        _ = std.c.close(info.fd);
        return null;
    };

    const has_modifier = (info.drm_modifier != c.DRM_FORMAT_MOD_INVALID);
    const plane_layout = c.VkSubresourceLayout{
        .offset = info.offset,
        .size = 0,
        .rowPitch = info.stride,
        .arrayPitch = 0,
        .depthPitch = 0,
    };
    var explicit_modifier_info = std.mem.zeroInit(c.VkImageDrmFormatModifierExplicitCreateInfoEXT, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_EXPLICIT_CREATE_INFO_EXT,
        .drmFormatModifier = info.drm_modifier,
        .drmFormatModifierPlaneCount = 1,
        .pPlaneLayouts = @as([*]const c.VkSubresourceLayout, @ptrCast(&plane_layout)),
    });

    var external_image_info = std.mem.zeroInit(c.VkExternalMemoryImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO,
        .handleTypes = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT,
        .pNext = if (has_modifier) &explicit_modifier_info else null,
    });

    const image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .pNext = &external_image_info,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .extent = .{ .width = info.width, .height = info.height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .format = vk_format,
        .tiling = if (has_modifier) c.VK_IMAGE_TILING_DRM_FORMAT_MODIFIER_EXT else c.VK_IMAGE_TILING_LINEAR,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .usage = c.VK_IMAGE_USAGE_SAMPLED_BIT | c.VK_IMAGE_USAGE_TRANSFER_DST_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
    });

    var image: c.VkImage = null;
    if (c.vkCreateImage(surface.device, &image_info, null, &image) != c.VK_SUCCESS) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABuf: vkCreateImage failed (format={d} modifier=0x{x})\n", .{ vk_format, info.drm_modifier });
        _ = std.c.close(info.fd);
        return null;
    }

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetImageMemoryRequirements(surface.device, image, &mem_reqs);

    var import_fd_info = std.mem.zeroInit(c.VkImportMemoryFdInfoKHR, .{
        .sType = c.VK_STRUCTURE_TYPE_IMPORT_MEMORY_FD_INFO_KHR,
        .handleType = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT,
        .fd = info.fd,
    });
    // dma-buf imports are dedicated allocations; drivers require this for
    // DRM-format-modifier images.
    var dedicated_info = std.mem.zeroInit(c.VkMemoryDedicatedAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO,
        .image = image,
    });
    import_fd_info.pNext = &dedicated_info;

    const alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .pNext = &import_fd_info,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = memory_type_index,
    });

    var memory: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(surface.device, &alloc_info, null, &memory) != c.VK_SUCCESS) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABuf: vkAllocateMemory failed\n", .{});
        _ = std.c.close(info.fd);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }
    // Vulkan driver took ownership of info.fd via VkImportMemoryFdInfoKHR on success.

    if (c.vkBindImageMemory(surface.device, image, memory, 0) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }
    if (!transitionImportedImage(surface, image)) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const is_xrgb = (info.drm_format == c.DRM_FORMAT_XRGB8888 or info.drm_format == c.DRM_FORMAT_XBGR8888 or vk_format == c.VK_FORMAT_B8G8R8A8_UNORM);
    const tex = finishImportedTexture(surface, image, memory, info.width, info.height, vk_format, .R8G8B8A8_Unorm, is_xrgb);
    if (tex != null) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABuf: success fd={d} {}x{} stride={d} offset={d} format=0x{x} modifier=0x{x}\n", .{ info.fd, info.width, info.height, info.stride, info.offset, info.drm_format, info.drm_modifier });
    }
    return tex;
}


/// Closes each unique non-negative file descriptor in `planes` exactly once.
/// VA-API NV12/P010 exports commonly reuse one FD across planes 0 and 1 with
/// different offsets; deduplicating prevents double-close UB.
pub fn closeUniquePlaneFds(planes: []const zgraphics.DMABufPlane) void {
    if (builtin.os.tag != .linux) return;
    for (planes, 0..) |plane, i| {
        if (plane.fd < 0) continue;
        var seen = false;
        for (planes[0..i]) |prev| {
            if (prev.fd == plane.fd) {
                seen = true;
                break;
            }
        }
        if (!seen) {
            _ = std.c.close(plane.fd);
        }
    }
}

fn closeRemainingPlaneFds(planes: []const zgraphics.DMABufPlane, imported: [4]bool) void {
    if (builtin.os.tag != .linux) return;
    for (planes, 0..) |plane, i| {
        if (plane.fd < 0 or imported[i]) continue;
        var skip = false;
        for (planes, 0..) |other, j| {
            if (other.fd == plane.fd and (imported[j] or j < i)) {
                skip = true;
                break;
            }
        }
        if (!skip) {
            _ = std.c.close(plane.fd);
        }
    }
}

/// Imports a single- or multi-plane Linux DMA-BUF (RGBA/BGRA, NV12, or P010)
/// into a Vulkan texture with hardware `VkSamplerYcbcrConversion` for YUV formats.
///
/// Ownership: unconditionally takes ownership of all unique valid FDs in
/// `info.planes[0..min(info.plane_count, 4)]` on Linux — transferred to Vulkan
/// on success, closed on failure.
pub fn importTextureDMABufMultiPlane(
    surface: *VulkanSurface,
    info: *const zgraphics.ZawraGraphicsDMABufMultiPlaneInfo,
) ?*VulkanTexture {
    if (builtin.os.tag != .linux or is_android) return null;

    const plane_count_clamped: usize = @min(@as(usize, info.plane_count), 4);
    const active_planes = info.planes[0..plane_count_clamped];

    if (info.width == 0 or info.height == 0 or info.plane_count == 0 or info.plane_count > 4) {
        closeUniquePlaneFds(active_planes);
        return null;
    }

    // Validate plane metadata before touching Vulkan.
    for (active_planes) |plane| {
        if (plane.fd < 0 or plane.stride == 0) {
            closeUniquePlaneFds(active_planes);
            return null;
        }
    }

    // Fast path: 1-plane packed RGB/RGBA/BGRA delegates to existing importer.
    if (info.plane_count == 1 and info.drm_format != c.DRM_FORMAT_NV12 and info.drm_format != c.DRM_FORMAT_P010) {
        const single = zgraphics.ZawraGraphicsDMABufInfo{
            .fd = info.planes[0].fd,
            .width = info.width,
            .height = info.height,
            .stride = info.planes[0].stride,
            .offset = info.planes[0].offset,
            .drm_format = info.drm_format,
            .drm_modifier = info.drm_modifier,
        };
        return importTextureDMABuf(surface, &single);
    }

    if (!surface.external_memory_enabled or !surface.ycbcr_enabled) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABufMultiPlane: external memory or YCbCr disabled\n", .{});
        closeUniquePlaneFds(active_planes);
        return null;
    }

    const vk_format: c.VkFormat = switch (info.drm_format) {
        c.DRM_FORMAT_NV12 => c.VK_FORMAT_G8_B8R8_2PLANE_420_UNORM,
        c.DRM_FORMAT_P010 => c.VK_FORMAT_G10X6_B10X6R10X6_2PLANE_420_UNORM_3PACK16,
        else => {
            if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABufMultiPlane: unsupported multi-plane drm_format=0x{x}\n", .{info.drm_format});
            closeUniquePlaneFds(active_planes);
            return null;
        },
    };
    if (info.plane_count != 2) {
        closeUniquePlaneFds(active_planes);
        return null;
    }

    const tex_format: zgraphics.ZawraGraphicsTextureFormat = switch (info.drm_format) {
        c.DRM_FORMAT_NV12 => .NV12_2Plane,
        c.DRM_FORMAT_P010 => .P010_10bit,
        else => unreachable,
    };

    // Determine whether planes share one DMA-BUF object (contiguous/non-disjoint)
    // or truly distinct BOs (disjoint). Separate dup()/SCM_RIGHTS FDs can alias the
    // same kernel dma_buf inode, so compare (dev_major, dev_minor, ino) via statx.
    var is_disjoint = false;
    for (active_planes[1..]) |plane| {
        if (plane.fd != active_planes[0].fd) {
            var st0: std.os.linux.Statx = undefined;
            var st1: std.os.linux.Statx = undefined;
            const rc0 = std.os.linux.statx(active_planes[0].fd, "", std.os.linux.AT.EMPTY_PATH, .{ .INO = true }, &st0);
            const rc1 = std.os.linux.statx(plane.fd, "", std.os.linux.AT.EMPTY_PATH, .{ .INO = true }, &st1);
            if (rc0 != 0 or rc1 != 0 or st0.dev_major != st1.dev_major or st0.dev_minor != st1.dev_minor or st0.ino != st1.ino) {
                is_disjoint = true;
                break;
            }
        }
    }

    // Verify YCbCr conversion entry point up front before allocating GPU resources.
    if (mod_surface.resolveCreateYcbcrConversion(surface.device) == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: importTextureDMABufMultiPlane: vkCreateSamplerYcbcrConversion unavailable\n", .{});
        closeUniquePlaneFds(active_planes);
        return null;
    }

    const has_modifier = (info.drm_modifier != c.DRM_FORMAT_MOD_INVALID);
    var plane_layouts: [4]c.VkSubresourceLayout = undefined;
    for (active_planes, 0..) |plane, i| {
        plane_layouts[i] = .{
            .offset = plane.offset,
            .size = 0,
            .rowPitch = plane.stride,
            .arrayPitch = 0,
            .depthPitch = 0,
        };
    }

    var explicit_modifier_info = std.mem.zeroInit(c.VkImageDrmFormatModifierExplicitCreateInfoEXT, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_EXPLICIT_CREATE_INFO_EXT,
        .drmFormatModifier = info.drm_modifier,
        .drmFormatModifierPlaneCount = info.plane_count,
        .pPlaneLayouts = @as([*]const c.VkSubresourceLayout, @ptrCast(&plane_layouts)),
    });

    var external_image_info = std.mem.zeroInit(c.VkExternalMemoryImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO,
        .handleTypes = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT,
        .pNext = if (has_modifier) &explicit_modifier_info else null,
    });

    const image_info = std.mem.zeroInit(c.VkImageCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        .pNext = &external_image_info,
        .flags = if (is_disjoint) c.VK_IMAGE_CREATE_DISJOINT_BIT else 0,
        .imageType = c.VK_IMAGE_TYPE_2D,
        .extent = .{ .width = info.width, .height = info.height, .depth = 1 },
        .mipLevels = 1,
        .arrayLayers = 1,
        .format = vk_format,
        .tiling = if (has_modifier) c.VK_IMAGE_TILING_DRM_FORMAT_MODIFIER_EXT else c.VK_IMAGE_TILING_LINEAR,
        .initialLayout = c.VK_IMAGE_LAYOUT_UNDEFINED,
        .usage = c.VK_IMAGE_USAGE_SAMPLED_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
        .samples = c.VK_SAMPLE_COUNT_1_BIT,
    });

    var image: c.VkImage = null;
    if (c.vkCreateImage(surface.device, &image_info, null, &image) != c.VK_SUCCESS) {
        if (builtin.mode == .debug) std.debug.print("[Z-GRAPHICS] importTextureDMABufMultiPlane: vkCreateImage failed (format={d} modifier=0x{x} disjoint={})\n", .{ vk_format, info.drm_modifier, is_disjoint });
        closeUniquePlaneFds(active_planes);
        return null;
    }

    var primary_memory: c.VkDeviceMemory = null;
    var extra_memories: [3]c.VkDeviceMemory = .{ null, null, null };

    if (!is_disjoint) {
        // Non-disjoint: all planes live in planes[0].fd.
        const fd_props = queryFdMemoryTypes(surface, active_planes[0].fd, c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT) orelse {
            closeUniquePlaneFds(active_planes);
            c.vkDestroyImage(surface.device, image, null);
            return null;
        };
        const mem_type_idx = findImportedMemoryType(surface, fd_props) orelse {
            closeUniquePlaneFds(active_planes);
            c.vkDestroyImage(surface.device, image, null);
            return null;
        };
        var mem_reqs: c.VkMemoryRequirements = undefined;
        c.vkGetImageMemoryRequirements(surface.device, image, &mem_reqs);

        var dedicated_info = std.mem.zeroInit(c.VkMemoryDedicatedAllocateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO,
            .image = image,
        });
        var import_fd_info = std.mem.zeroInit(c.VkImportMemoryFdInfoKHR, .{
            .sType = c.VK_STRUCTURE_TYPE_IMPORT_MEMORY_FD_INFO_KHR,
            .pNext = &dedicated_info,
            .handleType = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT,
            .fd = active_planes[0].fd,
        });
        const alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
            .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
            .pNext = &import_fd_info,
            .allocationSize = mem_reqs.size,
            .memoryTypeIndex = mem_type_idx,
        });
        if (c.vkAllocateMemory(surface.device, &alloc_info, null, &primary_memory) != c.VK_SUCCESS) {
            closeUniquePlaneFds(active_planes);
            c.vkDestroyImage(surface.device, image, null);
            return null;
        }
        if (c.vkBindImageMemory(surface.device, image, primary_memory, 0) != c.VK_SUCCESS) {
            // active_planes[0].fd is now owned by primary_memory; close any extra aliased FDs.
            for (active_planes[1..], 0..) |pl, idx| {
                if (pl.fd != active_planes[0].fd) {
                    var seen = false;
                    for (active_planes[1 .. 1 + idx]) |prev| {
                        if (prev.fd == pl.fd) { seen = true; break; }
                    }
                    if (!seen) _ = std.c.close(pl.fd);
                }
            }
            c.vkFreeMemory(surface.device, primary_memory, null);
            c.vkDestroyImage(surface.device, image, null);
            return null;
        }
        // Close extra aliased plane FDs (vkAllocateMemory consumed only active_planes[0].fd).
        for (active_planes[1..], 0..) |pl, idx| {
            if (pl.fd != active_planes[0].fd) {
                var seen = false;
                for (active_planes[1 .. 1 + idx]) |prev| {
                    if (prev.fd == pl.fd) { seen = true; break; }
                }
                if (!seen) _ = std.c.close(pl.fd);
            }
        }
    } else {
        // Disjoint: bind each plane's distinct DMA-BUF FD via vkGetImageMemoryRequirements2 + vkBindImageMemory2.
        var pfnGetReqs2 = @as(?c.PFN_vkGetImageMemoryRequirements2, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(surface.device, "vkGetImageMemoryRequirements2"))));
        if (pfnGetReqs2 == null) {
            pfnGetReqs2 = @as(?c.PFN_vkGetImageMemoryRequirements2, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(surface.device, "vkGetImageMemoryRequirements2KHR"))));
        }
        var pfnBind2 = @as(?c.PFN_vkBindImageMemory2, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(surface.device, "vkBindImageMemory2"))));
        if (pfnBind2 == null) {
            pfnBind2 = @as(?c.PFN_vkBindImageMemory2, @ptrCast(@alignCast(c.vkGetDeviceProcAddr(surface.device, "vkBindImageMemory2KHR"))));
        }
        const get_reqs2 = pfnGetReqs2 orelse {
            closeUniquePlaneFds(active_planes);
            c.vkDestroyImage(surface.device, image, null);
            return null;
        };
        const bind2 = pfnBind2 orelse {
            closeUniquePlaneFds(active_planes);
            c.vkDestroyImage(surface.device, image, null);
            return null;
        };

        const plane_aspects = [_]u32{ c.VK_IMAGE_ASPECT_PLANE_0_BIT, c.VK_IMAGE_ASPECT_PLANE_1_BIT, c.VK_IMAGE_ASPECT_PLANE_2_BIT };
        var imported_flags: [4]bool = .{ false, false, false, false };
        var plane_mems: [4]c.VkDeviceMemory = .{ null, null, null, null };
        var plane_bind_infos: [4]c.VkBindImagePlaneMemoryInfo = undefined;
        var bind_infos: [4]c.VkBindImageMemoryInfo = undefined;

        for (active_planes, 0..) |plane, i| {
            const fd_props = queryFdMemoryTypes(surface, plane.fd, c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT) orelse {
                closeRemainingPlaneFds(active_planes, imported_flags);
                for (plane_mems) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
                c.vkDestroyImage(surface.device, image, null);
                return null;
            };
            const mem_type_idx = findImportedMemoryType(surface, fd_props) orelse {
                closeRemainingPlaneFds(active_planes, imported_flags);
                for (plane_mems) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
                c.vkDestroyImage(surface.device, image, null);
                return null;
            };
            var plane_req_info = c.VkImagePlaneMemoryRequirementsInfo{
                .planeAspect = plane_aspects[i],
            };
            const req_info = c.VkImageMemoryRequirementsInfo2{
                .pNext = &plane_req_info,
                .image = image,
            };
            var reqs2 = c.VkMemoryRequirements2{};
            get_reqs2(surface.device, &req_info, &reqs2);

            var dedicated_info = std.mem.zeroInit(c.VkMemoryDedicatedAllocateInfo, .{
                .sType = c.VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO,
                .image = image,
            });
            var import_fd_info = std.mem.zeroInit(c.VkImportMemoryFdInfoKHR, .{
                .sType = c.VK_STRUCTURE_TYPE_IMPORT_MEMORY_FD_INFO_KHR,
                .pNext = &dedicated_info,
                .handleType = c.VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT,
                .fd = plane.fd,
            });
            const alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
                .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
                .pNext = &import_fd_info,
                .allocationSize = reqs2.memoryRequirements.size,
                .memoryTypeIndex = mem_type_idx,
            });
            if (c.vkAllocateMemory(surface.device, &alloc_info, null, &plane_mems[i]) != c.VK_SUCCESS) {
                closeRemainingPlaneFds(active_planes, imported_flags);
                for (plane_mems) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
                c.vkDestroyImage(surface.device, image, null);
                return null;
            }
            imported_flags[i] = true;
            plane_bind_infos[i] = .{ .planeAspect = plane_aspects[i] };
            bind_infos[i] = .{
                .pNext = &plane_bind_infos[i],
                .image = image,
                .memory = plane_mems[i],
                .memoryOffset = 0,
            };
        }

        if (bind2(surface.device, info.plane_count, @ptrCast(&bind_infos)) != c.VK_SUCCESS) {
            for (plane_mems) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
            c.vkDestroyImage(surface.device, image, null);
            return null;
        }
        primary_memory = plane_mems[0];
        extra_memories[0] = plane_mems[1];
        extra_memories[1] = plane_mems[2];
        extra_memories[2] = plane_mems[3];
    }

    if (!transitionImportedImage(surface, image)) {
        if (primary_memory != null) c.vkFreeMemory(surface.device, primary_memory, null);
        for (extra_memories) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    // Matches WebKit 0026 IPC contract: 0=BT.709, 1=BT.601, 2=BT.2020.
    const ycbcr_model: u32 = switch (info.color_model) {
        0 => c.VK_SAMPLER_YCBCR_MODEL_CONVERSION_YCBCR_709,
        1 => c.VK_SAMPLER_YCBCR_MODEL_CONVERSION_YCBCR_601,
        2 => c.VK_SAMPLER_YCBCR_MODEL_CONVERSION_YCBCR_2020,
        else => blk: {
            std.debug.print("[Z-GRAPHICS] WARN: importTextureDMABufMultiPlane: unknown color_model={d}, defaulting to BT.709\n", .{info.color_model});
            break :blk c.VK_SAMPLER_YCBCR_MODEL_CONVERSION_YCBCR_709;
        },
    };
    const ycbcr_range: u32 = switch (info.color_range) {
        0 => c.VK_SAMPLER_YCBCR_RANGE_ITU_NARROW,
        1 => c.VK_SAMPLER_YCBCR_RANGE_ITU_FULL,
        else => blk: {
            std.debug.print("[Z-GRAPHICS] WARN: importTextureDMABufMultiPlane: unknown color_range={d}, defaulting to ITU_NARROW\n", .{info.color_range});
            break :blk c.VK_SAMPLER_YCBCR_RANGE_ITU_NARROW;
        },
    };

    const ycbcr_key = YcbcrKey{
        .vk_format = vk_format,
        .ycbcr_model = ycbcr_model,
        .ycbcr_range = ycbcr_range,
    };
    const ycbcr_entry = mod_surface.getOrCreateYcbcrEntry(surface, ycbcr_key) orelse {
        if (primary_memory != null) c.vkFreeMemory(surface.device, primary_memory, null);
        for (extra_memories) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };

    var ycbcr_link = c.VkSamplerYcbcrConversionInfo{
        .sType = c.VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_INFO,
        .pNext = null,
        .conversion = ycbcr_entry.conversion,
    };

    const view_info = std.mem.zeroInit(c.VkImageViewCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
        .pNext = &ycbcr_link,
        .image = image,
        .viewType = c.VK_IMAGE_VIEW_TYPE_2D,
        .format = vk_format,
        .components = .{
            .r = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
            .g = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
            .b = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
            .a = @as(u32, c.VK_COMPONENT_SWIZZLE_IDENTITY),
        },
        .subresourceRange = .{
            .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT,
            .baseMipLevel = 0,
            .levelCount = 1,
            .baseArrayLayer = 0,
            .layerCount = 1,
        },
    });
    var view: c.VkImageView = null;
    const view_res = c.vkCreateImageView(surface.device, &view_info, null, &view);
    if (view_res != c.VK_SUCCESS or view == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: importTextureDMABufMultiPlane: vkCreateImageView failed result={d}\n", .{view_res});
        if (primary_memory != null) c.vkFreeMemory(surface.device, primary_memory, null);
        for (extra_memories) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    }

    const descriptor_set = allocateDescriptorSetWithLayout(
        surface,
        ycbcr_entry.descriptor_set_layout,
        null, // sampler is immutable on the YCbCr descriptor set layout
        view,
    ) orelse {
        c.vkDestroyImageView(surface.device, view, null);
        if (primary_memory != null) c.vkFreeMemory(surface.device, primary_memory, null);
        for (extra_memories) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };

    const tex = std.heap.c_allocator.create(VulkanTexture) catch {
        if (surface.descriptor_pool != null) {
            _ = c.vkFreeDescriptorSets(surface.device, surface.descriptor_pool, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&descriptor_set)));
        }
        c.vkDestroyImageView(surface.device, view, null);
        if (primary_memory != null) c.vkFreeMemory(surface.device, primary_memory, null);
        for (extra_memories) |m| if (m != null) c.vkFreeMemory(surface.device, m, null);
        c.vkDestroyImage(surface.device, image, null);
        return null;
    };
    tex.* = .{
        .image = image,
        .memory = primary_memory,
        .extra_memories = extra_memories,
        .view = view,
        .width = info.width,
        .height = info.height,
        .sampler = ycbcr_entry.sampler,
        .descriptor_set = descriptor_set,
        .ycbcr_conversion = ycbcr_entry.conversion,
        .ycbcr_key = ycbcr_key,
        .format = tex_format,
        .vk_format = vk_format,
    };

    surface.retainChild();
    return tex;
}

pub fn destroyTexture(surface: *VulkanSurface, texture: *VulkanTexture) void {
    if (texture.descriptor_set != null and surface.descriptor_pool != null) {
        _ = c.vkFreeDescriptorSets(surface.device, surface.descriptor_pool, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&texture.descriptor_set)));
    }
    // YCbCr textures borrow their immutable sampler and conversion from surface.ycbcr_cache.
    if (texture.ycbcr_key == null) {
        if (texture.sampler != null) c.vkDestroySampler(surface.device, texture.sampler, null);
        if (texture.ycbcr_conversion != null) {
            if (mod_surface.resolveDestroyYcbcrConversion(surface.device)) |fn_destroy| {
                fn_destroy(surface.device, texture.ycbcr_conversion, null);
            }
        }
    }
    if (texture.view != null) c.vkDestroyImageView(surface.device, texture.view, null);
    if (texture.memory != null) c.vkFreeMemory(surface.device, texture.memory, null);
    for (texture.extra_memories) |extra_mem| {
        if (extra_mem != null) c.vkFreeMemory(surface.device, extra_mem, null);
    }
    if (texture.image != null) c.vkDestroyImage(surface.device, texture.image, null);
    std.heap.c_allocator.destroy(texture);
    surface.releaseChild();
}

pub fn setTextureParams(
    surface: *VulkanSurface,
    texture: *VulkanTexture,
    minFilter: u32,
    magFilter: u32,
    wrapS: u32,
    wrapT: u32,
) bool {
    if (builtin.os.tag != .linux) return false;
    if (texture.ycbcr_key != null) {
        std.debug.print("[Z-GRAPHICS] ERROR: setTextureParams rejected on immutable YCbCr texture\n", .{});
        return false;
    }

    const vk_min_filter: u32 = switch (minFilter) {
        0, 2 => 0,
        1, 3 => 1,
        else => return false,
    };
    const vk_mag_filter: u32 = switch (magFilter) {
        0 => 0,
        1 => 1,
        else => return false,
    };
    const vk_mipmap_mode: u32 = switch (minFilter) {
        0, 1 => 0,
        2 => 0,
        3 => 1,
        else => 0,
    };
    const vk_wrap_u: u32 = switch (wrapS) {
        0 => 0,
        1 => 1,
        2 => 2,
        else => return false,
    };
    const vk_wrap_v: u32 = switch (wrapT) {
        0 => 0,
        1 => 1,
        2 => 2,
        else => return false,
    };

    if (texture.sampler != null) {
        c.vkDestroySampler(surface.device, texture.sampler, null);
        texture.sampler = null;
    }

    const sampler_info = std.mem.zeroInit(c.VkSamplerCreateInfo, .{
        .sType = 31,
        .magFilter = vk_mag_filter,
        .minFilter = vk_min_filter,
        .addressModeU = vk_wrap_u,
        .addressModeV = vk_wrap_v,
        .addressModeW = vk_wrap_u,
        .anisotropyEnable = 0,
        .unnormalizedCoordinates = 0,
        .compareEnable = 0,
        .compareOp = 0,
        .mipmapMode = vk_mipmap_mode,
        .minLod = 0,
        .maxLod = 1000,
    });
    var new_sampler: c.VkSampler = null;
    if (c.vkCreateSampler(surface.device, &sampler_info, null, &new_sampler) != c.VK_SUCCESS) {
        return false;
    }
    texture.sampler = new_sampler;

    if (texture.descriptor_set != null) {
        const image_info = c.VkDescriptorImageInfo{
            .sampler = new_sampler,
            .imageView = texture.view,
            .imageLayout = 1,
        };
        const write_info = c.VkWriteDescriptorSet{
            .sType = 35,
            .pNext = null,
            .dstSet = texture.descriptor_set,
            .dstBinding = 0,
            .dstArrayElement = 0,
            .descriptorCount = 1,
            .descriptorType = 1,
            .pImageInfo = @as([*]const c.VkDescriptorImageInfo, @ptrCast(&image_info)),
        };
        c.vkUpdateDescriptorSets(surface.device, 1, @as([*]const c.VkWriteDescriptorSet, @ptrCast(&write_info)), 0, null);
    }

    return true;
}

pub fn readbackTexture(surface: *VulkanSurface, texture: *VulkanTexture, out_buf: ?[*]u8, len: usize) bool {
    if (builtin.os.tag != .linux) return false;
    if (out_buf == null or len == 0) return false;
    if (texture.image == null) return false;

    const log = builtin.mode == .debug;
    const bpp: usize = bytesPerPixel(texture.vk_format);
    const image_size: usize = @as(usize, texture.width) * @as(usize, texture.height) * bpp;
    if (len < image_size) return false;

    const staging_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = @as(u64, image_size),
        .usage = c.VK_BUFFER_USAGE_TRANSFER_DST_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });

    var staging: c.VkBuffer = null;
    var r = c.vkCreateBuffer(surface.device, &staging_info, null, &staging);
    if (log) std.debug.print("[Z-GRAPHICS] readbackTexture: vkCreateBuffer staging result={} handle={any}\n", .{ r, staging });
    if (r != c.VK_SUCCESS) return false;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, staging, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = 0,
    });

    const props = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
    var found: ?u32 = null;
    for (0..mem_props.memoryTypeCount) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
            if ((mem_props.memoryTypes[i].propertyFlags & props) == props) {
                found = @intCast(i);
                break;
            }
        }
    }
    alloc_info.memoryTypeIndex = found orelse {
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    };

    var staging_mem: c.VkDeviceMemory = null;
    r = c.vkAllocateMemory(surface.device, &alloc_info, null, &staging_mem);
    if (r != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }
    r = c.vkBindBufferMemory(surface.device, staging, staging_mem, 0);
    if (r != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    if (surface.transfer_pool == null or surface.transfer_cmd == null) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    waitFenceIfPending(surface);
    waitFenceIfPending(surface);
    _ = c.vkResetCommandPool(surface.device, surface.transfer_pool, 0);

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
        .flags = 1,
    });
    r = c.vkBeginCommandBuffer(surface.transfer_cmd, &begin_info);
    if (log) std.debug.print("[Z-GRAPHICS] readbackTexture: vkBeginCommandBuffer result={}\n", .{r});

    var barrier: c.VkImageMemoryBarrier = .{
        .sType = 45,
        .srcAccessMask = c.VK_ACCESS_SHADER_READ_BIT,
        .dstAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT,
        .oldLayout = c.VK_IMAGE_LAYOUT_GENERAL,
        .newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
        .srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED,
        .image = texture.image,
        .subresourceRange = .{
            .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT,
            .baseMipLevel = 0,
            .levelCount = 1,
            .baseArrayLayer = 0,
            .layerCount = 1,
        },
    };
    c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    var region: c.VkBufferImageCopy = std.mem.zeroes(c.VkBufferImageCopy);
    region.bufferOffset = 0;
    region.bufferRowLength = 0;
    region.bufferImageHeight = 0;
    region.imageSubresource.aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT;
    region.imageSubresource.mipLevel = 0;
    region.imageSubresource.baseArrayLayer = 0;
    region.imageSubresource.layerCount = 1;
    region.imageOffset = .{ .x = 0, .y = 0, .z = 0 };
    region.imageExtent = .{ .width = texture.width, .height = texture.height, .depth = 1 };

    c.vkCmdCopyImageToBuffer(surface.transfer_cmd, texture.image, c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, staging, 1, @ptrCast(&region));

    barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    barrier.newLayout = c.VK_IMAGE_LAYOUT_GENERAL;
    barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_READ_BIT;
    barrier.dstAccessMask = c.VK_ACCESS_SHADER_READ_BIT;
    c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    r = c.vkEndCommandBuffer(surface.transfer_cmd);
    if (log) std.debug.print("[Z-GRAPHICS] readbackTexture: vkEndCommandBuffer result={}\n", .{r});

    const submitted = submitAndWait(surface, surface.transfer_cmd);
    if (log) std.debug.print("[Z-GRAPHICS] readbackTexture: submitAndWait={}\n", .{submitted});
    if (!submitted) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    var data_ptr: ?*anyopaque = null;
    r = c.vkMapMemory(surface.device, staging_mem, 0, @as(u64, image_size), 0, &data_ptr);
    if (log) std.debug.print("[Z-GRAPHICS] readbackTexture: vkMapMemory result={} ptr={any}\n", .{ r, data_ptr });
    if (r != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    const copy_len = @min(len, image_size);
    @memcpy(out_buf.?[0..copy_len], @as([*]const u8, @ptrCast(@alignCast(data_ptr.?)))[0..copy_len]);
    c.vkUnmapMemory(surface.device, staging_mem);

    c.vkFreeMemory(surface.device, staging_mem, null);
    c.vkDestroyBuffer(surface.device, staging, null);

    if (log) std.debug.print("[Z-GRAPHICS] readbackTexture: complete, {} bytes copied\n", .{copy_len});
    return true;
}

pub fn uploadTextureRegion(
    surface: *VulkanSurface,
    texture: *VulkanTexture,
    x: i32,
    y: u32,
    width: u32,
    height: u32,
    data: []const u8,
    rowStride: u32,
    srcOffsetX: u32,
    srcOffsetY: u32,
) bool {
    if (builtin.os.tag != .linux) return false;
    if (data.len == 0 or width == 0 or height == 0) return false;

    const log = builtin.mode == .debug;
    if (log) std.debug.print("[Z-GRAPHICS] uploadTextureRegion: x={} y={} w={} h={} dataLen={} rowStride={} srcOff=({},{})\n", .{ x, y, width, height, data.len, rowStride, srcOffsetX, srcOffsetY });

    const bpp: u32 = bytesPerPixel(texture.vk_format);
    const effective_row_stride = if (rowStride > 0) rowStride else width * bpp;
    const bytes_per_row = effective_row_stride;
    const total_staging_size = @as(u64, bytes_per_row) * @as(u64, height);

    const staging_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = total_staging_size,
        .usage = c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });

    var staging: c.VkBuffer = null;
    var r = c.vkCreateBuffer(surface.device, &staging_info, null, &staging);
    if (log) std.debug.print("[Z-GRAPHICS] uploadTextureRegion: vkCreateBuffer staging result={} handle={any}\n", .{ r, staging });
    if (r != c.VK_SUCCESS) return false;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, staging, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = 0,
    });

    const props = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    var found: ?u32 = null;
    var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
    for (0..mem_props.memoryTypeCount) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
            if ((mem_props.memoryTypes[i].propertyFlags & props) == props) {
                found = @intCast(i);
                break;
            }
        }
    }
    alloc_info.memoryTypeIndex = found orelse {
        if (log) std.debug.print("[Z-GRAPHICS] uploadTextureRegion: ERROR no HOST_VISIBLE|HOST_COHERENT mem type found\n", .{});
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    };

    var staging_mem: c.VkDeviceMemory = null;
    r = c.vkAllocateMemory(surface.device, &alloc_info, null, &staging_mem);
    if (r != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }
    r = c.vkBindBufferMemory(surface.device, staging, staging_mem, 0);
    if (r != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    var data_ptr: ?*anyopaque = null;
    r = c.vkMapMemory(surface.device, staging_mem, 0, total_staging_size, 0, &data_ptr);
    if (r != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    const dst = @as([*]u8, @ptrCast(@alignCast(data_ptr)));
    const src = data.ptr;

    var row: u32 = 0;
    while (row < height) : (row += 1) {
        const src_row_start = @as(u64, srcOffsetY + row) * @as(u64, effective_row_stride) + @as(u64, srcOffsetX) * @as(u64, bpp);
        const dst_row_start = @as(u64, row) * @as(u64, bytes_per_row);
        const copy_bytes = @as(u64, width) * @as(u64, bpp);
        if (src_row_start + copy_bytes <= data.len and dst_row_start + copy_bytes <= total_staging_size) {
            @memcpy(dst[dst_row_start .. dst_row_start + copy_bytes], src[src_row_start .. src_row_start + copy_bytes]);
        }
    }

    if (log) {
        const check_ptr = @as([*]const u8, @ptrCast(@alignCast(data_ptr)));
        std.debug.print("[Z-GRAPHICS] uploadTextureRegion: staging[0..4] = 0x{x} 0x{x} 0x{x} 0x{x}\n", .{ check_ptr[0], check_ptr[1], check_ptr[2], check_ptr[3] });
    }
    c.vkUnmapMemory(surface.device, staging_mem);

    if (surface.transfer_pool == null or surface.transfer_cmd == null) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    waitFenceIfPending(surface);
    _ = c.vkResetCommandPool(surface.device, surface.transfer_pool, 0);

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 1 }); // VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT
    r = c.vkBeginCommandBuffer(surface.transfer_cmd, &begin_info);
    if (r != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    var barrier: c.VkImageMemoryBarrier = undefined;
    barrier.sType = 45;
    barrier.pNext = null;
    barrier.srcAccessMask = 0;
    barrier.dstAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT;
    barrier.oldLayout = c.VK_IMAGE_LAYOUT_UNDEFINED;
    barrier.newLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
    barrier.srcQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED;
    barrier.dstQueueFamilyIndex = c.VK_QUEUE_FAMILY_IGNORED;
    barrier.image = texture.image;
    barrier.subresourceRange = .{ .aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT, .baseMipLevel = 0, .levelCount = 1, .baseArrayLayer = 0, .layerCount = 1 };

    c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, c.VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    var region: c.VkBufferImageCopy = std.mem.zeroes(c.VkBufferImageCopy);
    region.bufferOffset = 0;
    region.bufferRowLength = effective_row_stride / bpp;
    region.bufferImageHeight = height;
    region.imageSubresource.aspectMask = c.VK_IMAGE_ASPECT_COLOR_BIT;
    region.imageSubresource.mipLevel = 0;
    region.imageSubresource.baseArrayLayer = 0;
    region.imageSubresource.layerCount = 1;
    region.imageOffset = .{ .x = x, .y = @as(i32, @intCast(y)), .z = 0 };
    region.imageExtent = .{ .width = width, .height = height, .depth = 1 };

    if (log) std.debug.print("[Z-GRAPHICS] uploadTextureRegion: CopyBufferToImage staging={any} image={any} extent={}x{} offset={}x{} bufRowLength={}\n", .{ staging, texture.image, width, height, x, y, region.bufferRowLength });
    c.vkCmdCopyBufferToImage(surface.transfer_cmd, staging, texture.image, c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, @ptrCast(&region));

    barrier.oldLayout = c.VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
    barrier.newLayout = c.VK_IMAGE_LAYOUT_GENERAL;
    barrier.srcAccessMask = c.VK_ACCESS_TRANSFER_WRITE_BIT;
    barrier.dstAccessMask = c.VK_ACCESS_SHADER_READ_BIT;
    c.vkCmdPipelineBarrier(surface.transfer_cmd, c.VK_PIPELINE_STAGE_TRANSFER_BIT, c.VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, @ptrCast(&barrier));

    r = c.vkEndCommandBuffer(surface.transfer_cmd);

    const submitted = submitAndWait(surface, surface.transfer_cmd);

    if (log) std.debug.print("[Z-GRAPHICS] uploadTextureRegion: upload complete, image={any}\n", .{texture.image});

    c.vkFreeMemory(surface.device, staging_mem, null);
    c.vkDestroyBuffer(surface.device, staging, null);

    return submitted;
}
