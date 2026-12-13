const std = @import("std");
const builtin = @import("builtin");
const c_abi = @import("c_abi.zig");
const c = c_abi.c;
const VertexBinding = c_abi.VertexBinding;
const VertexAttribute = c_abi.VertexAttribute;
const mod_types = @import("types.zig");
const VulkanComputePipeline = mod_types.VulkanComputePipeline;
const VulkanSurface = mod_types.VulkanSurface;
const VulkanShaderModule = mod_types.VulkanShaderModule;
const VulkanPipeline = mod_types.VulkanPipeline;
const VulkanCommandBuffer = mod_types.VulkanCommandBuffer;
const StorageBinding = mod_types.StorageBinding;
const LayerPushConstants = mod_types.LayerPushConstants;

/// Copies SPIR-V bytes for long-term retention (pipeline lazy rebuild /
/// shader-module record). Caller owns the result (page_allocator).
pub fn duplicateSpirv(code: []const u8) ?[]u8 {
    const copy = std.heap.page_allocator.alloc(u8, code.len) catch return null;
    @memcpy(copy, code);
    return copy;
}

/// Depth attachment format of createMainRenderPass (types.zig) at the
/// surface's current sample count: D32 under MSAA, none at 1x. The surface
/// render pass color format is always R8G8B8A8_UNORM there.
fn surfaceDepthFormat(surface: *VulkanSurface) c.VkFormat {
    return if (surface.msaa_samples > 1) c.VK_FORMAT_D32_SFLOAT else 0;
}

fn storeSurfaceSnapshot(pipeline: *VulkanPipeline, surface: *VulkanSurface) void {
    pipeline.surface = surface;
    pipeline.render_pass = surface.render_pass;
    pipeline.msaa_samples = surface.msaa_samples;
    pipeline.color_format = c.VK_FORMAT_R8G8B8A8_UNORM;
    pipeline.depth_format = surfaceDepthFormat(surface);
}

fn storeBlendState(pipeline: *VulkanPipeline, desc: ?*const @import("../lib.zig").PipelineDesc) void {
    if (desc) |d| {
        pipeline.blend_enable = d.blend_enable;
        pipeline.src_color_blend_factor = d.src_color_blend_factor;
        pipeline.dst_color_blend_factor = d.dst_color_blend_factor;
        pipeline.color_blend_op = d.color_blend_op;
        pipeline.src_alpha_blend_factor = d.src_alpha_blend_factor;
        pipeline.dst_alpha_blend_factor = d.dst_alpha_blend_factor;
        pipeline.alpha_blend_op = d.alpha_blend_op;
    }
}

/// Rebuilds pipeline.pipeline for a different render-pass signature,
/// reusing pipeline.layout (render-pass independent). The new pipeline is
/// created before the old one is destroyed; the device is idled before the
/// destroy because the old handle may still be referenced by an in-flight
/// command buffer. This only runs on the first bind after the signature
/// changed (e.g. ZG_SetMSAA), mirroring the vkDeviceWaitIdle already used
/// for render-pass/framebuffer teardown in surface.zig. On failure the old
/// pipeline and snapshot are left untouched so a later bind can retry.
fn rebuildPipeline(
    surface: *VulkanSurface,
    pipeline: *VulkanPipeline,
    target_render_pass: c.VkRenderPass,
    target_samples: u32,
    target_color_format: c.VkFormat,
    target_depth_format: c.VkFormat,
) bool {
    const vert_code = pipeline.vert_spirv orelse return false;
    const frag_code = pipeline.frag_spirv orelse return false;
    const vert_module = createShaderModule(surface.device, vert_code) orelse return false;
    defer c.vkDestroyShaderModule(surface.device, vert_module, null);
    const frag_module = createShaderModule(surface.device, frag_code) orelse return false;
    defer c.vkDestroyShaderModule(surface.device, frag_module, null);

    const shader_stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vert_module, .pName = "main" },
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = frag_module, .pName = "main" },
    };
    var vertex_input_info: c.VkPipelineVertexInputStateCreateInfo = undefined;
    vertex_input_info.sType = 19;
    vertex_input_info.pNext = null;
    vertex_input_info.flags = 0;
    vertex_input_info.vertexBindingDescriptionCount = pipeline.binding_count;
    vertex_input_info.vertexAttributeDescriptionCount = pipeline.attribute_count;
    vertex_input_info.pVertexBindingDescriptions = if (pipeline.binding_count > 0) @ptrCast(&pipeline.vertex_bindings) else null;
    vertex_input_info.pVertexAttributeDescriptions = if (pipeline.attribute_count > 0) @ptrCast(&pipeline.vertex_attributes) else null;

    const input_assembly = std.mem.zeroInit(c.VkPipelineInputAssemblyStateCreateInfo, .{ .sType = 20, .topology = c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, .primitiveRestartEnable = 0 });
    const dynamic_states = [_]u32{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    var dynamic_state_info = c.VkPipelineDynamicStateCreateInfo{
        .sType = 27,
        .dynamicStateCount = 2,
        .pDynamicStates = @as([*]const u32, @ptrCast(&dynamic_states)),
    };
    const viewport_state = std.mem.zeroInit(c.VkPipelineViewportStateCreateInfo, .{ .sType = 22, .viewportCount = 1, .scissorCount = 1 });
    const rasterizer = std.mem.zeroInit(c.VkPipelineRasterizationStateCreateInfo, .{ .sType = 23, .depthClampEnable = 0, .rasterizerDiscardEnable = 0, .polygonMode = c.VK_POLYGON_MODE_FILL, .lineWidth = 1, .cullMode = c.VK_CULL_MODE_NONE, .frontFace = c.VK_FRONT_FACE_CLOCKWISE, .depthBiasEnable = 0 });
    const multisampling = std.mem.zeroInit(c.VkPipelineMultisampleStateCreateInfo, .{ .sType = 24, .sampleShadingEnable = if (target_samples > 1) @as(u32, 1) else 0, .minSampleShading = if (target_samples > 1) @as(f32, 0.25) else 0, .rasterizationSamples = target_samples });
    const color_blend_attachment = std.mem.zeroInit(c.VkPipelineColorBlendAttachmentState, .{
        .colorWriteMask = 0xF,
        .blendEnable = pipeline.blend_enable,
        .srcColorBlendFactor = pipeline.src_color_blend_factor,
        .dstColorBlendFactor = pipeline.dst_color_blend_factor,
        .colorBlendOp = pipeline.color_blend_op,
        .srcAlphaBlendFactor = pipeline.src_alpha_blend_factor,
        .dstAlphaBlendFactor = pipeline.dst_alpha_blend_factor,
        .alphaBlendOp = pipeline.alpha_blend_op,
    });
    const color_blending = std.mem.zeroInit(c.VkPipelineColorBlendStateCreateInfo, .{ .sType = 26, .logicOpEnable = 0, .attachmentCount = 1, .pAttachments = @as([*]const c.VkPipelineColorBlendAttachmentState, @ptrCast(&color_blend_attachment)) });
    const depth_stencil_state = c.VkPipelineDepthStencilStateCreateInfo{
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

    const pipeline_info = c.VkGraphicsPipelineCreateInfo{
        .sType = 28,
        .pNext = null,
        .flags = 0,
        .stageCount = 2,
        .pStages = @as([*]const c.VkPipelineShaderStageCreateInfo, @ptrCast(&shader_stages)),
        .pVertexInputState = &vertex_input_info,
        .pInputAssemblyState = &input_assembly,
        .pViewportState = &viewport_state,
        .pRasterizationState = &rasterizer,
        .pMultisampleState = &multisampling,
        .pDepthStencilState = if (pipeline.stencil) @as(?*const anyopaque, @ptrCast(&depth_stencil_state)) else null,
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = pipeline.layout,
        .renderPass = target_render_pass,
        .subpass = 0,
    };
    var new_pipeline: c.VkPipeline = null;
    if (c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &new_pipeline) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] cmdBindPipeline: pipeline rebuild failed (renderPass={any} samples={d})\n", .{ target_render_pass, target_samples });
        return false;
    }

    _ = c.vkDeviceWaitIdle(surface.device);
    if (pipeline.pipeline != null) c.vkDestroyPipeline(surface.device, pipeline.pipeline, null);
    pipeline.pipeline = new_pipeline;
    pipeline.surface = surface;
    pipeline.render_pass = target_render_pass;
    pipeline.msaa_samples = target_samples;
    pipeline.color_format = target_color_format;
    pipeline.depth_format = target_depth_format;
    return true;
}

pub fn createShaderModule(device: c.VkDevice, code: []const u8) ?c.VkShaderModule {
    const aligned_count = (code.len + 3) / 4;
    const aligned_code = std.heap.page_allocator.alloc(u32, aligned_count) catch return null;
    defer std.heap.page_allocator.free(aligned_code);
    @memcpy(std.mem.sliceAsBytes(aligned_code)[0..code.len], code);

    const info = c.VkShaderModuleCreateInfo{
        .sType = 16, // VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO
        .pNext = null,
        .flags = 0,
        .codeSize = code.len,
        .pCode = aligned_code.ptr,
    };
    var module: c.VkShaderModule = null;
    if (c.vkCreateShaderModule(device, &info, null, &module) != c.VK_SUCCESS) return null;
    return module;
}

pub fn createPipeline(surface: *VulkanSurface, desc: *const @import("../lib.zig").PipelineDesc) ?*VulkanPipeline {
    if (builtin.os.tag != .linux) return null;
    const vert_code = desc.vertex_shader.?[0..desc.vertex_shader_len];
    const frag_code = desc.pixel_shader.?[0..desc.pixel_shader_len];
    const vert_module = createShaderModule(surface.device, vert_code) orelse {
        std.debug.print("[Z-GRAPHICS] createPipeline: failed to create vert_module\n", .{});
        return null;
    };
    const frag_module = createShaderModule(surface.device, frag_code) orelse {
        std.debug.print("[Z-GRAPHICS] createPipeline: failed to create frag_module\n", .{});
        return null;
    };
    defer c.vkDestroyShaderModule(surface.device, vert_module, null);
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
    var dynamic_state_info = c.VkPipelineDynamicStateCreateInfo{
        .sType = 27,
        .dynamicStateCount = 2,
        .pDynamicStates = @as([*]const u32, @ptrCast(&dynamic_states)),
    };
    const viewport_state = std.mem.zeroInit(c.VkPipelineViewportStateCreateInfo, .{ .sType = 22, .viewportCount = 1, .scissorCount = 1 });
    const rasterizer = std.mem.zeroInit(c.VkPipelineRasterizationStateCreateInfo, .{ .sType = 23, .depthClampEnable = 0, .rasterizerDiscardEnable = 0, .polygonMode = c.VK_POLYGON_MODE_FILL, .lineWidth = 1, .cullMode = c.VK_CULL_MODE_NONE, .frontFace = c.VK_FRONT_FACE_CLOCKWISE, .depthBiasEnable = 0 });
    const msaa_rasterization_samples: u32 = surface.msaa_samples;
    const msaa_sample_shading_enable: u32 = if (surface.msaa_samples > 1) @as(u32, 1) else 0;
    const msaa_min_sample_shading: f32 = if (surface.msaa_samples > 1) 0.25 else 0;
    const multisampling = std.mem.zeroInit(c.VkPipelineMultisampleStateCreateInfo, .{ .sType = 24, .sampleShadingEnable = msaa_sample_shading_enable, .minSampleShading = msaa_min_sample_shading, .rasterizationSamples = msaa_rasterization_samples });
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

    const descriptor_set_layout_bindings = [_]c.VkDescriptorSetLayoutBinding{
        .{
            .binding = 0,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        },
        .{
            .binding = 1,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        },
    };
    const descriptor_set_layout_info = c.VkDescriptorSetLayoutCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
        .pNext = null,
        .flags = 0,
        .bindingCount = descriptor_set_layout_bindings.len,
        .pBindings = @as([*]const c.VkDescriptorSetLayoutBinding, @ptrCast(&descriptor_set_layout_bindings)),
    };
    var descriptor_set_layout: c.VkDescriptorSetLayout = null;
    if (c.vkCreateDescriptorSetLayout(surface.device, &descriptor_set_layout_info, null, &descriptor_set_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipeline: vkCreateDescriptorSetLayout failed\n", .{});
        return null;
    }

    const layer_push_constant_range = c.VkPushConstantRange{
        .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        .offset = 0,
        .size = @sizeOf(LayerPushConstants),
    };

    const pipeline_layout_info = c.VkPipelineLayoutCreateInfo{
        .sType = 30,
        .pNext = null,
        .flags = 0,
        .setLayoutCount = 1,
        .pSetLayouts = @as(?*const anyopaque, @ptrCast(&descriptor_set_layout)),
        .pushConstantRangeCount = 1,
        .pPushConstantRanges = @as(?*const anyopaque, @ptrCast(&layer_push_constant_range)),
    };
    surface.descriptor_set_layout = descriptor_set_layout;

    var pipeline_layout: c.VkPipelineLayout = null;

    if (c.vkCreatePipelineLayout(surface.device, &pipeline_layout_info, null, &pipeline_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipeline: vkCreatePipelineLayout failed\n", .{});
        return null;
    }

    const pipeline_info = c.VkGraphicsPipelineCreateInfo{
        .sType = 28, // VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO
        .pNext = null,
        .flags = 0,
        .stageCount = 2,
        .pStages = @as([*]const c.VkPipelineShaderStageCreateInfo, @ptrCast(&shader_stages)),
        .pVertexInputState = &vertex_input_info,
        .pInputAssemblyState = &input_assembly,
        .pViewportState = &viewport_state,
        .pRasterizationState = &rasterizer,
        .pMultisampleState = &multisampling,
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = pipeline_layout,
        .renderPass = surface.render_pass,
        .subpass = 0,
    };
    var graphics_pipeline: c.VkPipeline = null;
    if (c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &graphics_pipeline) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipeline: vkCreateGraphicsPipelines failed\n", .{});
        return null;
    }

    const vulkan_pipeline = std.heap.page_allocator.create(VulkanPipeline) catch return null;
    vulkan_pipeline.* = .{ .pipeline = graphics_pipeline, .layout = pipeline_layout, .vert_spirv = duplicateSpirv(vert_code), .frag_spirv = duplicateSpirv(frag_code) };
    storeSurfaceSnapshot(vulkan_pipeline, surface);
    storeBlendState(vulkan_pipeline, desc);
    surface.retainChild();
    std.debug.print("[ZG-DIAG] createPipeline OK: pipeline={any} layout={any} msaa={d} dyn_states=2\n", .{ graphics_pipeline, pipeline_layout, surface.msaa_samples });
    return vulkan_pipeline;
}

pub fn destroyPipeline(surface: *VulkanSurface, pipeline: *VulkanPipeline) void {
    if (builtin.os.tag != .linux) return;
    if (pipeline.pipeline != null) c.vkDestroyPipeline(surface.device, pipeline.pipeline, null);
    if (pipeline.layout != null) c.vkDestroyPipelineLayout(surface.device, pipeline.layout, null);
    if (pipeline.vert_spirv) |code| std.heap.page_allocator.free(code);
    if (pipeline.frag_spirv) |code| std.heap.page_allocator.free(code);
    std.heap.page_allocator.destroy(pipeline);
    surface.releaseChild();
}

pub fn cmdBindPipeline(cmd: *VulkanCommandBuffer, pipeline: *VulkanPipeline) void {
    if (builtin.os.tag != .linux) return;
    const surface = cmd.surface;

    // Target signature: the render pass actually begun on this command
    // buffer when known (surface pass via cmdClearColor, offscreen pass
    // via cmdBindFramebuffer, MRT/stencil passes), otherwise the surface's
    // current render pass/samples. Comparing signatures rather than
    // render-pass handles keeps compatible passes (e.g. 1x surface vs 1x
    // offscreen with the same formats) rebuild-free.
    var target_render_pass = surface.render_pass;
    var target_samples = surface.msaa_samples;
    var target_color_format: c.VkFormat = c.VK_FORMAT_R8G8B8A8_UNORM;
    var target_depth_format = surfaceDepthFormat(surface);
    if (cmd.has_active_render_pass and cmd.active_render_pass != null) {
        target_render_pass = cmd.active_render_pass;
        target_samples = cmd.active_samples;
        target_color_format = cmd.active_color_format;
        target_depth_format = cmd.active_depth_format;
    }

    // Signature-only comparison: a different-but-compatible render-pass
    // handle (same samples/formats) can legally use this pipeline, so only
    // a signature change (ZG_SetMSAA always changes samples together with
    // the handle) makes it stale.
    const stale = pipeline.msaa_samples != target_samples or
        pipeline.color_format != target_color_format or
        pipeline.depth_format != target_depth_format;
    if (stale) {
        // A pipeline built for another render pass/MSAA (notably after
        // ZG_SetMSAA) must not be bound as-is: that is a Vulkan validation
        // error. Rebuild from the retained SPIR-V when possible; if the
        // pipeline carries no retained SPIR-V (or the rebuild fails) skip
        // the bind instead of binding an incompatible pipeline.
        if (pipeline.vert_spirv == null or pipeline.frag_spirv == null) {
            std.debug.print("[Z-GRAPHICS] ERROR: ZG_CmdBindPipeline: pipeline is incompatible with the active render pass (built for renderPass={any} samples={d} color={d} depth={d}, active renderPass={any} samples={d} color={d} depth={d}) and cannot be rebuilt (no retained SPIR-V); recreate the pipeline after ZG_SetMSAA. Bind skipped.\n", .{ pipeline.render_pass, pipeline.msaa_samples, pipeline.color_format, pipeline.depth_format, target_render_pass, target_samples, target_color_format, target_depth_format });
            return;
        }
        if (!rebuildPipeline(surface, pipeline, target_render_pass, target_samples, target_color_format, target_depth_format)) return;
    }

    c.vkCmdBindPipeline(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline.pipeline);
    cmd.pipeline_layout = pipeline.layout;
}

pub fn createComputePipeline(
    surface: *VulkanSurface,
    comp_module: c.VkShaderModule,
    storage_bindings: []const StorageBinding,
) ?*VulkanComputePipeline {
    if (builtin.os.tag != .linux) return null;

    var vk_bindings: [16]c.VkDescriptorSetLayoutBinding = undefined;
    const binding_count = @min(storage_bindings.len, @as(usize, 16));
    for (storage_bindings[0..binding_count], 0..) |sb, i| {
        vk_bindings[i] = .{
            .binding = sb.binding,
            .descriptorType = sb.descriptor_type,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_COMPUTE_BIT,
        };
    }

    const descriptor_set_layout_info = c.VkDescriptorSetLayoutCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
        .pNext = null,
        .flags = 0,
        .bindingCount = @intCast(binding_count),
        .pBindings = @as([*]const c.VkDescriptorSetLayoutBinding, @ptrCast(&vk_bindings)),
    };
    var descriptor_set_layout: c.VkDescriptorSetLayout = null;
    if (c.vkCreateDescriptorSetLayout(surface.device, &descriptor_set_layout_info, null, &descriptor_set_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createComputePipeline: vkCreateDescriptorSetLayout failed\n", .{});
        return null;
    }

    const pipeline_layout_info = c.VkPipelineLayoutCreateInfo{
        .sType = 30,
        .pNext = null,
        .flags = 0,
        .setLayoutCount = 1,
        .pSetLayouts = @as(?*const anyopaque, @ptrCast(&descriptor_set_layout)),
        .pushConstantRangeCount = 0,
        .pPushConstantRanges = null,
    };
    var pipeline_layout: c.VkPipelineLayout = null;
    if (c.vkCreatePipelineLayout(surface.device, &pipeline_layout_info, null, &pipeline_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createComputePipeline: vkCreatePipelineLayout failed\n", .{});
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    const stage_info = c.VkPipelineShaderStageCreateInfo{
        .sType = 18,
        .pNext = null,
        .flags = 0,
        .stage = c.VK_SHADER_STAGE_COMPUTE_BIT,
        .module = comp_module,
        .pName = "main",
    };

    const compute_info = c.VkComputePipelineCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO,
        .pNext = null,
        .flags = 0,
        .stage = stage_info,
        .layout = pipeline_layout,
    };

    var compute_pipeline: c.VkPipeline = null;
    if (c.vkCreateComputePipelines(surface.device, null, 1, @as([*]const c.VkComputePipelineCreateInfo, @ptrCast(&compute_info)), null, @ptrCast(&compute_pipeline)) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createComputePipeline: vkCreateComputePipelines failed\n", .{});
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    var descriptor_set: c.VkDescriptorSet = null;
    const alloc_info = c.VkDescriptorSetAllocateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
        .pNext = null,
        .descriptorPool = surface.descriptor_pool,
        .descriptorSetCount = 1,
        .pSetLayouts = @as([*]const c.VkDescriptorSetLayout, @ptrCast(&descriptor_set_layout)),
    };
    _ = c.vkAllocateDescriptorSets(surface.device, &alloc_info, &descriptor_set);

    const pipeline = std.heap.page_allocator.create(VulkanComputePipeline) catch {
        c.vkDestroyPipeline(surface.device, compute_pipeline, null);
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    };
    pipeline.* = .{
        .pipeline = compute_pipeline,
        .layout = pipeline_layout,
        .descriptor_set_layout = descriptor_set_layout,
        .descriptor_set = descriptor_set,
        .surface = surface,
    };
    surface.retainChild();
    return pipeline;
}

pub fn destroyComputePipeline(surface: *VulkanSurface, pipeline: *VulkanComputePipeline) void {
    if (builtin.os.tag != .linux) return;
    if (pipeline.pipeline != null) c.vkDestroyPipeline(surface.device, pipeline.pipeline, null);
    if (pipeline.layout != null) c.vkDestroyPipelineLayout(surface.device, pipeline.layout, null);
    if (pipeline.descriptor_set_layout != null) c.vkDestroyDescriptorSetLayout(surface.device, pipeline.descriptor_set_layout, null);
    std.heap.page_allocator.destroy(pipeline);
    surface.releaseChild();
}

pub fn cmdBindComputePipeline(cmd: *VulkanCommandBuffer, pipeline: *VulkanComputePipeline) void {
    if (builtin.os.tag != .linux) return;
    c.vkCmdBindPipeline(cmd.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, pipeline.pipeline);
    if (pipeline.descriptor_set != null) {
        const sets = [_]c.VkDescriptorSet{pipeline.descriptor_set};
        c.vkCmdBindDescriptorSets(cmd.cmd, c.VK_PIPELINE_BIND_POINT_COMPUTE, pipeline.layout, 0, 1, @as([*]const c.VkDescriptorSet, @ptrCast(&sets)), 0, null);
    }
}

pub fn cmdDispatch(cmd: *VulkanCommandBuffer, x: u32, y: u32, z: u32) void {
    if (builtin.os.tag != .linux) return;
    c.vkCmdDispatch(cmd.cmd, x, y, z);
}

pub fn createShaderModulePublic(surface: *VulkanSurface, spirv: [*]const u8, spirv_len: usize) ?*VulkanShaderModule {
    if (builtin.os.tag != .linux) return null;
    const code = spirv[0..spirv_len];
    const vk_module = createShaderModule(surface.device, code) orelse return null;
    // Retain a copy of the SPIR-V so pipelines built from this module can
    // later copy it for lazy rebuild after ZG_SetMSAA, even if this module
    // wrapper is destroyed first (VulkanShaderModule.spirv_owned).
    const spirv_owned = duplicateSpirv(code) orelse {
        c.vkDestroyShaderModule(surface.device, vk_module, null);
        return null;
    };
    const sm = std.heap.page_allocator.create(VulkanShaderModule) catch {
        std.heap.page_allocator.free(spirv_owned);
        c.vkDestroyShaderModule(surface.device, vk_module, null);
        return null;
    };
    sm.* = .{ .module = vk_module, .spirv_owned = spirv_owned };
    surface.retainChild();
    return sm;
}

pub fn destroyShaderModulePublic(surface: *VulkanSurface, module: *VulkanShaderModule) void {
    if (builtin.os.tag != .linux) return;
    if (module.module != null) c.vkDestroyShaderModule(surface.device, module.module, null);
    if (module.spirv_owned) |code| std.heap.page_allocator.free(code);
    std.heap.page_allocator.destroy(module);
    surface.releaseChild();
}

pub fn createPipelineFromShadersPublic(surface: *VulkanSurface, vert: *VulkanShaderModule, frag: *VulkanShaderModule, desc: ?*const @import("../lib.zig").PipelineDesc) ?*VulkanPipeline {
    if (builtin.os.tag != .linux) return null;

    const shader_stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vert.module, .pName = "main" },
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = frag.module, .pName = "main" },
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
    var dynamic_state_info = c.VkPipelineDynamicStateCreateInfo{
        .sType = 27,
        .dynamicStateCount = 2,
        .pDynamicStates = @as([*]const u32, @ptrCast(&dynamic_states)),
    };
    const viewport_state = std.mem.zeroInit(c.VkPipelineViewportStateCreateInfo, .{ .sType = 22, .viewportCount = 1, .scissorCount = 1 });
    const rasterizer = std.mem.zeroInit(c.VkPipelineRasterizationStateCreateInfo, .{ .sType = 23, .depthClampEnable = 0, .rasterizerDiscardEnable = 0, .polygonMode = c.VK_POLYGON_MODE_FILL, .lineWidth = 1, .cullMode = c.VK_CULL_MODE_NONE, .frontFace = c.VK_FRONT_FACE_CLOCKWISE, .depthBiasEnable = 0 });
    const msaa_rasterization_samples: u32 = surface.msaa_samples;
    const msaa_sample_shading_enable: u32 = if (surface.msaa_samples > 1) @as(u32, 1) else 0;
    const msaa_min_sample_shading: f32 = if (surface.msaa_samples > 1) 0.25 else 0;
    const multisampling = std.mem.zeroInit(c.VkPipelineMultisampleStateCreateInfo, .{ .sType = 24, .sampleShadingEnable = msaa_sample_shading_enable, .minSampleShading = msaa_min_sample_shading, .rasterizationSamples = msaa_rasterization_samples });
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

    const descriptor_set_layout_bindings = [_]c.VkDescriptorSetLayoutBinding{
        .{
            .binding = 0,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        },
        .{
            .binding = 1,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        },
    };
    const descriptor_set_layout_info = c.VkDescriptorSetLayoutCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
        .pNext = null,
        .flags = 0,
        .bindingCount = descriptor_set_layout_bindings.len,
        .pBindings = @as([*]const c.VkDescriptorSetLayoutBinding, @ptrCast(&descriptor_set_layout_bindings)),
    };
    var descriptor_set_layout: c.VkDescriptorSetLayout = null;
    if (c.vkCreateDescriptorSetLayout(surface.device, &descriptor_set_layout_info, null, &descriptor_set_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipelineFromShaders: vkCreateDescriptorSetLayout failed\n", .{});
        return null;
    }

    const layer_push_constant_range = c.VkPushConstantRange{
        .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        .offset = 0,
        .size = @sizeOf(LayerPushConstants),
    };

    const pipeline_layout_info = c.VkPipelineLayoutCreateInfo{
        .sType = 30,
        .pNext = null,
        .flags = 0,
        .setLayoutCount = 1,
        .pSetLayouts = @as(?*const anyopaque, @ptrCast(&descriptor_set_layout)),
        .pushConstantRangeCount = 1,
        .pPushConstantRanges = @as(?*const anyopaque, @ptrCast(&layer_push_constant_range)),
    };

    surface.descriptor_set_layout = descriptor_set_layout;

    var pipeline_layout: c.VkPipelineLayout = null;
    if (c.vkCreatePipelineLayout(surface.device, &pipeline_layout_info, null, &pipeline_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipelineFromShaders: vkCreatePipelineLayout failed\n", .{});
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    const pipeline_info = c.VkGraphicsPipelineCreateInfo{
        .sType = 28,
        .pNext = null,
        .flags = 0,
        .stageCount = 2,
        .pStages = @as([*]const c.VkPipelineShaderStageCreateInfo, @ptrCast(&shader_stages)),
        .pVertexInputState = &vertex_input_info,
        .pInputAssemblyState = &input_assembly,
        .pViewportState = &viewport_state,
        .pRasterizationState = &rasterizer,
        .pMultisampleState = &multisampling,
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = pipeline_layout,
        .renderPass = surface.render_pass,
        .subpass = 0,
    };
    var graphics_pipeline: c.VkPipeline = null;
    if (c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &graphics_pipeline) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipelineFromShaders: vkCreateGraphicsPipelines failed\n", .{});
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    const vulkan_pipeline = std.heap.page_allocator.create(VulkanPipeline) catch return null;
    // Pipeline owns its SPIR-V copies (from the modules' retained copies),
    // so it stays rebuildable after the caller destroys vert/frag modules.
    // Missing copies leave the pipeline non-rebuildable; cmdBindPipeline
    // then refuses to bind it after a signature change instead of UB.
    vulkan_pipeline.* = .{
        .pipeline = graphics_pipeline,
        .layout = pipeline_layout,
        .vert_spirv = if (vert.spirv_owned) |code| duplicateSpirv(code) else null,
        .frag_spirv = if (frag.spirv_owned) |code| duplicateSpirv(code) else null,
    };
    storeSurfaceSnapshot(vulkan_pipeline, surface);
    storeBlendState(vulkan_pipeline, desc);
    surface.retainChild();
    return vulkan_pipeline;
}

pub fn createPipelineFromShadersWithLayout(
    surface: *VulkanSurface,
    vert: *VulkanShaderModule,
    frag: *VulkanShaderModule,
    bindings: ?[]const VertexBinding,
    attributes: ?[]const VertexAttribute,
    desc: ?*const @import("../lib.zig").PipelineDesc,
) ?*VulkanPipeline {
    if (builtin.os.tag != .linux) return null;

    const shader_stages = [_]c.VkPipelineShaderStageCreateInfo{
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_VERTEX_BIT, .module = vert.module, .pName = "main" },
        .{ .sType = 18, .stage = c.VK_SHADER_STAGE_FRAGMENT_BIT, .module = frag.module, .pName = "main" },
    };

    var vk_bindings_buf: [16]c.VkVertexInputBindingDescription = undefined;
    var vk_attrs_buf: [16]c.VkVertexInputAttributeDescription = undefined;
    var binding_count: u32 = 0;
    var attr_count: u32 = 0;

    if (bindings) |b| {
        for (b, 0..) |vb, i| {
            vk_bindings_buf[i] = .{
                .binding = vb.binding,
                .stride = vb.stride,
                .inputRate = vb.input_rate,
            };
        }
        binding_count = @intCast(@min(b.len, 16));
    }
    if (attributes) |a| {
        for (a, 0..) |va, i| {
            vk_attrs_buf[i] = .{
                .location = va.location,
                .binding = va.binding,
                .format = va.format,
                .offset = va.offset,
            };
        }
        attr_count = @intCast(@min(a.len, 16));
    }

    var vertex_input_info: c.VkPipelineVertexInputStateCreateInfo = undefined;
    vertex_input_info.sType = 19;
    vertex_input_info.pNext = null;
    vertex_input_info.flags = 0;
    vertex_input_info.vertexBindingDescriptionCount = binding_count;
    vertex_input_info.vertexAttributeDescriptionCount = attr_count;
    vertex_input_info.pVertexBindingDescriptions = if (binding_count > 0) @ptrCast(&vk_bindings_buf) else null;
    vertex_input_info.pVertexAttributeDescriptions = if (attr_count > 0) @ptrCast(&vk_attrs_buf) else null;

    const input_assembly = std.mem.zeroInit(c.VkPipelineInputAssemblyStateCreateInfo, .{ .sType = 20, .topology = c.VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, .primitiveRestartEnable = 0 });
    const dynamic_states = [_]u32{ c.VK_DYNAMIC_STATE_VIEWPORT, c.VK_DYNAMIC_STATE_SCISSOR };
    var dynamic_state_info = c.VkPipelineDynamicStateCreateInfo{
        .sType = 27,
        .dynamicStateCount = 2,
        .pDynamicStates = @as([*]const u32, @ptrCast(&dynamic_states)),
    };
    const viewport_state = std.mem.zeroInit(c.VkPipelineViewportStateCreateInfo, .{ .sType = 22, .viewportCount = 1, .scissorCount = 1 });
    const rasterizer = std.mem.zeroInit(c.VkPipelineRasterizationStateCreateInfo, .{ .sType = 23, .depthClampEnable = 0, .rasterizerDiscardEnable = 0, .polygonMode = c.VK_POLYGON_MODE_FILL, .lineWidth = 1, .cullMode = c.VK_CULL_MODE_NONE, .frontFace = c.VK_FRONT_FACE_CLOCKWISE, .depthBiasEnable = 0 });
    const msaa_rasterization_samples: u32 = surface.msaa_samples;
    const msaa_sample_shading_enable: u32 = if (surface.msaa_samples > 1) @as(u32, 1) else 0;
    const msaa_min_sample_shading: f32 = if (surface.msaa_samples > 1) 0.25 else 0;
    const multisampling = std.mem.zeroInit(c.VkPipelineMultisampleStateCreateInfo, .{ .sType = 24, .sampleShadingEnable = msaa_sample_shading_enable, .minSampleShading = msaa_min_sample_shading, .rasterizationSamples = msaa_rasterization_samples });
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

    const descriptor_set_layout_bindings = [_]c.VkDescriptorSetLayoutBinding{
        .{
            .binding = 0,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        },
        .{
            .binding = 1,
            .descriptorType = c.VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER,
            .descriptorCount = 1,
            .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        },
    };
    const descriptor_set_layout_info = c.VkDescriptorSetLayoutCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
        .pNext = null,
        .flags = 0,
        .bindingCount = descriptor_set_layout_bindings.len,
        .pBindings = @as([*]const c.VkDescriptorSetLayoutBinding, @ptrCast(&descriptor_set_layout_bindings)),
    };
    var descriptor_set_layout: c.VkDescriptorSetLayout = null;
    if (c.vkCreateDescriptorSetLayout(surface.device, &descriptor_set_layout_info, null, &descriptor_set_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipelineWithLayout: vkCreateDescriptorSetLayout failed\n", .{});
        return null;
    }

    const layer_push_constant_range = c.VkPushConstantRange{
        .stageFlags = c.VK_SHADER_STAGE_VERTEX_BIT | c.VK_SHADER_STAGE_FRAGMENT_BIT,
        .offset = 0,
        .size = @sizeOf(LayerPushConstants),
    };

    const pipeline_layout_info = c.VkPipelineLayoutCreateInfo{
        .sType = 30,
        .pNext = null,
        .flags = 0,
        .setLayoutCount = 1,
        .pSetLayouts = @as(?*const anyopaque, @ptrCast(&descriptor_set_layout)),
        .pushConstantRangeCount = 1,
        .pPushConstantRanges = @as(?*const anyopaque, @ptrCast(&layer_push_constant_range)),
    };

    surface.descriptor_set_layout = descriptor_set_layout;

    var pipeline_layout: c.VkPipelineLayout = null;
    if (c.vkCreatePipelineLayout(surface.device, &pipeline_layout_info, null, &pipeline_layout) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipelineWithLayout: vkCreatePipelineLayout failed\n", .{});
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    const pipeline_info = c.VkGraphicsPipelineCreateInfo{
        .sType = 28,
        .pNext = null,
        .flags = 0,
        .stageCount = 2,
        .pStages = @as([*]const c.VkPipelineShaderStageCreateInfo, @ptrCast(&shader_stages)),
        .pVertexInputState = &vertex_input_info,
        .pInputAssemblyState = &input_assembly,
        .pViewportState = &viewport_state,
        .pRasterizationState = &rasterizer,
        .pMultisampleState = &multisampling,
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = pipeline_layout,
        .renderPass = surface.render_pass,
        .subpass = 0,
    };
    var graphics_pipeline: c.VkPipeline = null;
    if (c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &graphics_pipeline) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipelineWithLayout: vkCreateGraphicsPipelines failed\n", .{});
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    const vulkan_pipeline = std.heap.page_allocator.create(VulkanPipeline) catch return null;
    vulkan_pipeline.* = .{
        .pipeline = graphics_pipeline,
        .layout = pipeline_layout,
        .vert_spirv = if (vert.spirv_owned) |code| duplicateSpirv(code) else null,
        .frag_spirv = if (frag.spirv_owned) |code| duplicateSpirv(code) else null,
        .vertex_bindings = vk_bindings_buf,
        .vertex_attributes = vk_attrs_buf,
        .binding_count = binding_count,
        .attribute_count = attr_count,
    };
    storeSurfaceSnapshot(vulkan_pipeline, surface);
    storeBlendState(vulkan_pipeline, desc);
    surface.retainChild();
    return vulkan_pipeline;
}
