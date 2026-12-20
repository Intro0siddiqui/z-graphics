const std = @import("std");
const zgraphics = @import("../lib.zig");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_types = @import("types.zig");
const waitFenceIfPending = mod_types.waitFenceIfPending;
const submitAndWait = mod_types.submitAndWait;
const VulkanComputePipeline = mod_types.VulkanComputePipeline;
const VulkanSurface = mod_types.VulkanSurface;
const VulkanBuffer = mod_types.VulkanBuffer;
const VulkanCommandBuffer = mod_types.VulkanCommandBuffer;

pub fn createBuffer(surface: *VulkanSurface, size: usize, buffer_type: u32) ?*VulkanBuffer {
    const usage_flags = blk: {
        var flags: u32 = 0;
        if (buffer_type == @intFromEnum(zgraphics.BufferType.Vertex)) flags |= c.VK_BUFFER_USAGE_VERTEX_BUFFER_BIT | c.VK_BUFFER_USAGE_TRANSFER_DST_BIT;
        if (buffer_type == @intFromEnum(zgraphics.BufferType.Index)) flags |= c.VK_BUFFER_USAGE_INDEX_BUFFER_BIT | c.VK_BUFFER_USAGE_TRANSFER_DST_BIT;
        if (buffer_type == @intFromEnum(zgraphics.BufferType.Uniform)) flags |= c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT;
        break :blk flags;
    };

    const buffer_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = @as(u64, size),
        .usage = usage_flags,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });

    var buffer: c.VkBuffer = null;
    if (c.vkCreateBuffer(surface.device, &buffer_info, null, &buffer) != c.VK_SUCCESS) return null;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, buffer, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = undefined,
    });

    const props = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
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
    if (found == null) {
        for (0..32) |i| {
            if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
                var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
                c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
                if ((mem_props.memoryTypes[i].propertyFlags & c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT) != 0) {
                    found = @intCast(i);
                    break;
                }
            }
        }
    }
    if (found == null) {
        for (0..32) |i| {
            if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
                var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
                c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
                if ((mem_props.memoryTypes[i].propertyFlags & c.VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) != 0) {
                    found = @intCast(i);
                    break;
                }
            }
        }
    }
    alloc_info.memoryTypeIndex = found orelse {
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    };

    var memory: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(surface.device, &alloc_info, null, &memory) != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    }
    if (c.vkBindBufferMemory(surface.device, buffer, memory, 0) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    }

    const buf = std.heap.page_allocator.create(VulkanBuffer) catch {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    };
    buf.* = .{ .buffer = buffer, .memory = memory, .size = size };
    surface.retainChild();
    return buf;
}

pub fn destroyBuffer(surface: *VulkanSurface, buffer: *VulkanBuffer) void {
    if (buffer.buffer != null) c.vkDestroyBuffer(surface.device, buffer.buffer, null);
    if (buffer.memory != null) c.vkFreeMemory(surface.device, buffer.memory, null);
    std.heap.page_allocator.destroy(buffer);
    surface.releaseChild();
}

pub fn uploadBuffer(surface: *VulkanSurface, buffer: *VulkanBuffer, data: ?*const anyopaque, dataLen: usize) bool {
    if (builtin.os.tag != .linux) return false;
    if (data == null or dataLen == 0) return false;

    const staging_size = dataLen;
    const staging_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = staging_size,
        .usage = c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });

    var staging: c.VkBuffer = null;
    if (c.vkCreateBuffer(surface.device, &staging_info, null, &staging) != c.VK_SUCCESS) return false;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, staging, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = undefined,
    });

    const props = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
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
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    };

    var staging_mem: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(surface.device, &alloc_info, null, &staging_mem) != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }
    if (c.vkBindBufferMemory(surface.device, staging, staging_mem, 0) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    var data_ptr: ?*anyopaque = null;
    if (c.vkMapMemory(surface.device, staging_mem, 0, staging_size, 0, @ptrCast(&data_ptr)) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    const copy_n = @min(dataLen, staging_size);
    @memcpy(@as([*]u8, @ptrCast(@alignCast(data_ptr)))[0..copy_n], @as([*]const u8, @ptrCast(@alignCast(data)))[0..copy_n]);

    const mapped_range = std.mem.zeroInit(c.VkMappedMemoryRange, .{
        .sType = c.VK_STRUCTURE_TYPE_MAPPED_MEMORY_RANGE,
        .memory = staging_mem,
        .offset = 0,
        .size = staging_size,
    });
    _ = c.vkFlushMappedMemoryRanges(surface.device, 1, @as([*]const c.VkMappedMemoryRange, @ptrCast(&mapped_range)));
    c.vkUnmapMemory(surface.device, staging_mem);

    const copy_region = std.mem.zeroInit(c.VkBufferCopy, .{
        .srcOffset = 0,
        .dstOffset = 0,
        .size = staging_size,
    });

    if (surface.transfer_pool == null or surface.transfer_cmd == null) {
        c.vkFreeMemory(surface.device, staging_mem, null);
        c.vkDestroyBuffer(surface.device, staging, null);
        return false;
    }

    waitFenceIfPending(surface);
    waitFenceIfPending(surface);
    _ = c.vkResetCommandPool(surface.device, surface.transfer_pool, 0);

    const begin_info = std.mem.zeroInit(c.VkCommandBufferBeginInfo, .{ .sType = c.VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = 1 }); // VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT
    _ = c.vkBeginCommandBuffer(surface.transfer_cmd, &begin_info);
    c.vkCmdCopyBuffer(surface.transfer_cmd, staging, buffer.buffer, 1, @as([*]const c.VkBufferCopy, @ptrCast(&copy_region)));
    _ = c.vkEndCommandBuffer(surface.transfer_cmd);

    const submitted = submitAndWait(surface, surface.transfer_cmd);
    c.vkFreeMemory(surface.device, staging_mem, null);
    c.vkDestroyBuffer(surface.device, staging, null);

    return submitted;
}

pub fn getBufferSize(buffer: *VulkanBuffer) usize {
    return buffer.size;
}

pub fn createUniformBuffer(surface: *VulkanSurface, size: usize) ?*VulkanBuffer {
    if (builtin.os.tag != .linux) return null;

    const buffer_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = @as(u64, size),
        .usage = c.VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });

    var buffer: c.VkBuffer = null;
    if (c.vkCreateBuffer(surface.device, &buffer_info, null, &buffer) != c.VK_SUCCESS) return null;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, buffer, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = undefined,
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
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    };

    var memory: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(surface.device, &alloc_info, null, &memory) != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    }
    if (c.vkBindBufferMemory(surface.device, buffer, memory, 0) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    }

    const buf = std.heap.page_allocator.create(VulkanBuffer) catch {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    };
    buf.* = .{ .buffer = buffer, .memory = memory, .size = size };
    surface.retainChild();
    return buf;
}

pub fn uploadUniformBuffer(surface: *VulkanSurface, buffer: *VulkanBuffer, data: ?[*]const u8, len: usize) bool {
    if (builtin.os.tag != .linux) return false;
    if (data == null or len == 0) return false;
    if (len > buffer.size) return false;

    var data_ptr: ?*anyopaque = null;
    if (c.vkMapMemory(surface.device, buffer.memory, 0, @as(u64, len), 0, @ptrCast(&data_ptr)) != c.VK_SUCCESS) return false;

    @memcpy(@as([*]u8, @ptrCast(@alignCast(data_ptr)))[0..len], data.?[0..len]);

    const mapped_range = std.mem.zeroInit(c.VkMappedMemoryRange, .{
        .sType = c.VK_STRUCTURE_TYPE_MAPPED_MEMORY_RANGE,
        .memory = buffer.memory,
        .offset = 0,
        .size = @as(u64, len),
    });
    _ = c.vkFlushMappedMemoryRanges(surface.device, 1, @as([*]const c.VkMappedMemoryRange, @ptrCast(&mapped_range)));
    c.vkUnmapMemory(surface.device, buffer.memory);
    return true;
}

pub fn cmdBindUniformBuffer(cmd: *VulkanCommandBuffer, buffer: *VulkanBuffer, binding: u32, offset: u64) void {
    if (builtin.os.tag != .linux) return;
    if (cmd.pipeline_layout == null) return;
    const desc_set = cmd.current_descriptor_set orelse return;

    var props: c.VkPhysicalDeviceProperties = undefined;
    c.vkGetPhysicalDeviceProperties(cmd.surface.physical_device, &props);
    const alignment = props.limits.minUniformBufferOffsetAlignment;
    const aligned_offset = (offset / alignment) * alignment;
    if (aligned_offset != offset) {
        std.debug.print("[Z-GRAPHICS] cmdBindUniformBuffer: WARNING offset={d} is not aligned to minUniformBufferOffsetAlignment={d}. Using aligned offset {d}.\n", .{ offset, alignment, aligned_offset });
    }

    if (cmd.last_descriptor_set != desc_set) {
        cmd.last_descriptor_set = desc_set;
        inline for (0..16) |i| {
            cmd.last_bound_buffers[i] = null;
            cmd.last_bound_offsets[i] = 0;
        }
    }

    if (binding < 16 and cmd.last_bound_buffers[binding] == buffer and cmd.last_bound_offsets[binding] == aligned_offset) {
        const sets = [_]c.VkDescriptorSet{desc_set};
        c.vkCmdBindDescriptorSets(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, cmd.pipeline_layout.?, 0, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&sets)), 0, null);
        return;
    }

    const buffer_info = c.VkDescriptorBufferInfo{
        .buffer = buffer.buffer,
        .offset = aligned_offset,
        .range = buffer.size - aligned_offset,
    };
    const write_info = c.VkWriteDescriptorSet{
        .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
        .pNext = null,
        .dstSet = desc_set,
        .dstBinding = binding,
        .dstArrayElement = 0,
        .descriptorCount = 1,
        .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER,
        .pImageInfo = null,
        .pBufferInfo = @as([*]const c.VkDescriptorBufferInfo, @ptrCast(&buffer_info)),
        .pTexelBufferView = null,
    };
    c.vkUpdateDescriptorSets(cmd.surface.device, 1, @as([*]const c.VkWriteDescriptorSet, @ptrCast(&write_info)), 0, null);

    if (binding < 16) {
        cmd.last_bound_buffers[binding] = buffer;
        cmd.last_bound_offsets[binding] = aligned_offset;
    }

    const sets = [_]c.VkDescriptorSet{desc_set};
    c.vkCmdBindDescriptorSets(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, cmd.pipeline_layout.?, 0, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&sets)), 0, null);
}

pub fn createStorageBuffer(surface: *VulkanSurface, size: u32) ?*VulkanBuffer {
    if (builtin.os.tag != .linux) return null;

    const buffer_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = @as(u64, size),
        .usage = c.VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | c.VK_BUFFER_USAGE_TRANSFER_SRC_BIT | c.VK_BUFFER_USAGE_TRANSFER_DST_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });

    var buffer: c.VkBuffer = null;
    if (c.vkCreateBuffer(surface.device, &buffer_info, null, &buffer) != c.VK_SUCCESS) return null;

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, buffer, &mem_reqs);

    var alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = undefined,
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
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    };

    var memory: c.VkDeviceMemory = null;
    if (c.vkAllocateMemory(surface.device, &alloc_info, null, &memory) != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    }
    if (c.vkBindBufferMemory(surface.device, buffer, memory, 0) != c.VK_SUCCESS) {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    }

    const buf = std.heap.page_allocator.create(VulkanBuffer) catch {
        c.vkFreeMemory(surface.device, memory, null);
        c.vkDestroyBuffer(surface.device, buffer, null);
        return null;
    };
    buf.* = .{ .buffer = buffer, .memory = memory, .size = size };
    surface.retainChild();
    return buf;
}

pub fn bindStorageBuffer(cmd: *VulkanCommandBuffer, pipeline: *VulkanComputePipeline, buffer: *VulkanBuffer, binding: u32) void {
    if (builtin.os.tag != .linux) return;
    if (pipeline.descriptor_set == null) return;

    const buffer_info = c.VkDescriptorBufferInfo{
        .buffer = buffer.buffer,
        .offset = 0,
        .range = buffer.size,
    };
    const write_info = c.VkWriteDescriptorSet{
        .sType = c.VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
        .pNext = null,
        .dstSet = pipeline.descriptor_set,
        .dstBinding = binding,
        .dstArrayElement = 0,
        .descriptorCount = 1,
        .descriptorType = c.VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
        .pImageInfo = null,
        .pBufferInfo = @as(?*const anyopaque, @ptrCast(&buffer_info)),
        .pTexelBufferView = null,
    };
    c.vkUpdateDescriptorSets(pipeline.surface.device, 1, @as([*]const c.VkWriteDescriptorSet, @ptrCast(&write_info)), 0, null);

    const sets = [_]c.VkDescriptorSet{pipeline.descriptor_set};
    c.vkCmdBindDescriptorSets(cmd.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, pipeline.layout, 0, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&sets)), 0, null);
}
