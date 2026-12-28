const std = @import("std");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const mod_types = @import("types.zig");
const VulkanSurface = mod_types.VulkanSurface;
const VulkanCommandBuffer = mod_types.VulkanCommandBuffer;
const VulkanTimerQuery = mod_types.VulkanTimerQuery;

pub fn createTimerQuery(surface: *VulkanSurface) ?*VulkanTimerQuery {
    if (builtin.os.tag != .linux) return null;

    var props: c.VkPhysicalDeviceProperties = std.mem.zeroes(c.VkPhysicalDeviceProperties);
    c.vkGetPhysicalDeviceProperties(surface.physical_device, &props);

    const raw_limits = @as([*]const u8, @ptrCast(&props.limits));
    const real_timestamp_period_offset: usize = 424;
    const period_ns = @as(*const f32, @ptrCast(@alignCast(@constCast(&raw_limits[real_timestamp_period_offset])))).*;

    var queue_count: u32 = 0;
    c.vkGetPhysicalDeviceQueueFamilyProperties(surface.physical_device, &queue_count, null);
    var queue_props: [1]c.VkQueueFamilyProperties = undefined;
    c.vkGetPhysicalDeviceQueueFamilyProperties(surface.physical_device, &queue_count, &queue_props);
    const valid_bits = if (queue_count > 0) queue_props[0].timestampValidBits else 0;

    if (valid_bits == 0) {
        std.debug.print("[Z-GRAPHICS] createTimerQuery: timestamp not supported (valid_bits=0)\n", .{});
        return null;
    }

    const pool_info = std.mem.zeroInit(c.VkQueryPoolCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO,
        .queryType = 0,
        .queryCount = 2,
    });
    var query_pool: c.VkQueryPool = null;
    const result = c.vkCreateQueryPool(surface.device, &pool_info, null, &query_pool);
    if (result != 0) {
        std.debug.print("[Z-GRAPHICS] createTimerQuery: vkCreateQueryPool failed result={d}\n", .{result});
        return null;
    }

    const buf_size: u64 = @sizeOf(u64) * 2;
    const buf_info = std.mem.zeroInit(c.VkBufferCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        .size = buf_size,
        .usage = c.VK_BUFFER_USAGE_TRANSFER_DST_BIT,
        .sharingMode = c.VK_SHARING_MODE_EXCLUSIVE,
    });
    var result_buffer: c.VkBuffer = null;
    if (c.vkCreateBuffer(surface.device, &buf_info, null, &result_buffer) != c.VK_SUCCESS) {
        c.vkDestroyQueryPool(surface.device, query_pool, null);
        return null;
    }

    var mem_reqs: c.VkMemoryRequirements = undefined;
    c.vkGetBufferMemoryRequirements(surface.device, result_buffer, &mem_reqs);
    const props2 = c.VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | c.VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    var mem_type: ?u32 = null;
    var mem_props: c.VkPhysicalDeviceMemoryProperties = undefined;
    c.vkGetPhysicalDeviceMemoryProperties(surface.physical_device, &mem_props);
    for (0..mem_props.memoryTypeCount) |i| {
        if ((mem_reqs.memoryTypeBits & (@as(u32, 1) << @intCast(i))) != 0) {
            if ((mem_props.memoryTypes[i].propertyFlags & props2) == props2) {
                mem_type = @intCast(i);
                break;
            }
        }
    }
    const mem_type_idx = mem_type orelse {
        c.vkDestroyBuffer(surface.device, result_buffer, null);
        c.vkDestroyQueryPool(surface.device, query_pool, null);
        return null;
    };
    var result_memory: c.VkDeviceMemory = null;
    const alloc_info = std.mem.zeroInit(c.VkMemoryAllocateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        .allocationSize = mem_reqs.size,
        .memoryTypeIndex = mem_type_idx,
    });
    if (c.vkAllocateMemory(surface.device, &alloc_info, null, &result_memory) != c.VK_SUCCESS) {
        c.vkDestroyBuffer(surface.device, result_buffer, null);
        c.vkDestroyQueryPool(surface.device, query_pool, null);
        return null;
    }
    _ = c.vkBindBufferMemory(surface.device, result_buffer, result_memory, 0);

    const period_f64: f64 = if (period_ns > 0.0) @floatCast(period_ns) else 1.0;
    const query = std.heap.page_allocator.create(VulkanTimerQuery) catch {
        c.vkFreeMemory(surface.device, result_memory, null);
        c.vkDestroyBuffer(surface.device, result_buffer, null);
        c.vkDestroyQueryPool(surface.device, query_pool, null);
        return null;
    };
    query.* = .{
        .query_pool = query_pool,
        .timestamp_period_ns = period_f64,
        .timestamp_valid_bits = valid_bits,
        .result_buffer = result_buffer,
        .result_memory = result_memory,
    };
    std.debug.print("[Z-GRAPHICS] createTimerQuery: period_ns={d:.6} valid_bits={d}\n", .{ period_f64, valid_bits });
    surface.retainChild();
    return query;
}

pub fn destroyTimerQuery(surface: *VulkanSurface, query: *VulkanTimerQuery) void {
    if (query.result_memory != null) c.vkFreeMemory(surface.device, query.result_memory, null);
    if (query.result_buffer != null) c.vkDestroyBuffer(surface.device, query.result_buffer, null);
    if (query.query_pool != null) c.vkDestroyQueryPool(surface.device, query.query_pool, null);
    std.heap.page_allocator.destroy(query);
    surface.releaseChild();
}

pub fn cmdResetQueryPool(cmd: *VulkanCommandBuffer, query: *VulkanTimerQuery) void {
    c.vkCmdResetQueryPool(cmd.cmd, query.query_pool, 0, 2);
    c.vkCmdWriteTimestamp(cmd.cmd, c.VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, query.query_pool, 0);
}

pub fn cmdWriteTimestamp(cmd: *VulkanCommandBuffer, query: *VulkanTimerQuery, stage: u32, query_index: u32) void {
    c.vkCmdWriteTimestamp(cmd.cmd, stage, query.query_pool, query_index);
}

pub fn cmdWriteTimestampEnd(cmd: *VulkanCommandBuffer, query: *VulkanTimerQuery) void {
    c.vkCmdWriteTimestamp(cmd.cmd, c.VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, query.query_pool, 1);
}

pub fn getTimerQueryResults(surface: *VulkanSurface, query: *VulkanTimerQuery) ?f64 {
    _ = c.vkQueueWaitIdle(surface.graphics_queue);

    var timestamps: [2]u64 = undefined;
    const result = c.vkGetQueryPoolResults(
        surface.device,
        query.query_pool,
        0,
        2,
        @sizeOf(u64) * 2,
        @ptrCast(&timestamps),
        @sizeOf(u64),
        0x1,
    );
    if (result != 0) {
        std.debug.print("[Z-GRAPHICS] getTimerQueryResults: vkGetQueryPoolResults result={d} (queries may not be supported by GPU driver)\n", .{result});
        return null;
    }

    std.debug.print("[Z-GRAPHICS] getTimerQueryResults: begin={d} end={d} period={d:.6}\n", .{ timestamps[0], timestamps[1], query.timestamp_period_ns });

    if (timestamps[1] == 0 or timestamps[1] <= timestamps[0]) {
        std.debug.print("[Z-GRAPHICS] getTimerQueryResults: timestamps not ready or invalid\n", .{});
        return null;
    }

    const delta = @as(f64, @floatFromInt(timestamps[1] - timestamps[0]));
    return delta * query.timestamp_period_ns;
}
