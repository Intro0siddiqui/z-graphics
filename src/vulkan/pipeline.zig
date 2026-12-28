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
const PipelineSignature = mod_types.PipelineSignature;
const PipelineVariant = mod_types.PipelineVariant;
const VulkanCommandBuffer = mod_types.VulkanCommandBuffer;
const StorageBinding = mod_types.StorageBinding;
const LayerPushConstants = mod_types.LayerPushConstants;
const MAX_YCBCR_CONFIGS = mod_types.MAX_YCBCR_CONFIGS;
const YcbcrKey = mod_types.YcbcrKey;
const YcbcrPipelineVariant = mod_types.YcbcrPipelineVariant;
const mod_surface = @import("surface.zig");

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
    pipeline.color_attachment_count = 1;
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

/// Default disabled depth/stencil state required by Vulkan whenever a
/// graphics pipeline is created against a render pass with a depth/stencil
/// attachment (passing null for pDepthStencilState is a validation error).
pub fn defaultDisabledDepthStencilState() c.VkPipelineDepthStencilStateCreateInfo {
    return std.mem.zeroInit(c.VkPipelineDepthStencilStateCreateInfo, .{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = 0,
        .depthWriteEnable = 0,
        .depthCompareOp = c.VK_COMPARE_OP_ALWAYS,
        .depthBoundsTestEnable = 0,
        .stencilTestEnable = 0,
        .minDepthBounds = 0,
        .maxDepthBounds = 1,
    });
}

/// Selects the pDepthStencilState pointer for a graphics pipeline:
/// stencil pipelines use `stencil_state`, non-stencil pipelines on
/// depth-bearing passes use `default_disabled_state`, and color-only passes
/// use `null`.
pub fn selectDepthStencilState(
    stencil: bool,
    target_depth_format: c.VkFormat,
    stencil_state: *const c.VkPipelineDepthStencilStateCreateInfo,
    default_disabled_state: *const c.VkPipelineDepthStencilStateCreateInfo,
) ?*const anyopaque {
    if (stencil) return @ptrCast(stencil_state);
    if (target_depth_format != 0) return @ptrCast(default_disabled_state);
    return null;
}

/// Builds color blend state matching `target_color_attachment_count` (0..8).
/// Depth-only passes (`0`) produce `attachmentCount = 0` and
/// `pAttachments = null`.
pub fn buildColorBlendState(
    pipeline: *const VulkanPipeline,
    target_color_attachment_count: u32,
    attachments_buf: *[8]c.VkPipelineColorBlendAttachmentState,
) c.VkPipelineColorBlendStateCreateInfo {
    const count: u32 = @min(target_color_attachment_count, @as(u32, attachments_buf.len));
    const template = std.mem.zeroInit(c.VkPipelineColorBlendAttachmentState, .{
        .colorWriteMask = 0xF,
        .blendEnable = pipeline.blend_enable,
        .srcColorBlendFactor = pipeline.src_color_blend_factor,
        .dstColorBlendFactor = pipeline.dst_color_blend_factor,
        .colorBlendOp = pipeline.color_blend_op,
        .srcAlphaBlendFactor = pipeline.src_alpha_blend_factor,
        .dstAlphaBlendFactor = pipeline.dst_alpha_blend_factor,
        .alphaBlendOp = pipeline.alpha_blend_op,
    });
    for (0..count) |i| {
        attachments_buf[i] = template;
    }
    return std.mem.zeroInit(c.VkPipelineColorBlendStateCreateInfo, .{
        .sType = 26,
        .logicOpEnable = 0,
        .attachmentCount = count,
        .pAttachments = if (count > 0) @as([*]const c.VkPipelineColorBlendAttachmentState, @ptrCast(attachments_buf)) else null,
    });
}

/// Compiles a new VkPipeline variant for `target_sig`, reusing
/// `pipeline.layout` (render-pass independent), and caches the previous active
/// handle in `pipeline.variants` instead of destroying it mid-command-buffer.
/// All compiled variants are destroyed together in `destroyPipeline` after
/// `vkDeviceWaitIdle`. On failure the existing active pipeline and cache are
/// left untouched.
fn compileGraphicsPipelineWithLayout(
    surface: *VulkanSurface,
    pipeline: *const VulkanPipeline,
    pipeline_layout: c.VkPipelineLayout,
    target_render_pass: c.VkRenderPass,
    target_sig: PipelineSignature,
) ?c.VkPipeline {
    const vert_code = pipeline.vert_spirv orelse return null;
    const frag_code = pipeline.frag_spirv orelse return null;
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
    const enable_sample_shading = surface.sample_rate_shading_enabled and target_sig.samples > 1;
    const multisampling = std.mem.zeroInit(c.VkPipelineMultisampleStateCreateInfo, .{ .sType = 24, .sampleShadingEnable = if (enable_sample_shading) @as(u32, 1) else 0, .minSampleShading = if (enable_sample_shading) @as(f32, 0.25) else 0, .rasterizationSamples = target_sig.samples });
    var color_blend_attachments: [8]c.VkPipelineColorBlendAttachmentState = undefined;
    const color_blending = buildColorBlendState(pipeline, target_sig.color_attachment_count, &color_blend_attachments);
    const stencil_depth_state = c.VkPipelineDepthStencilStateCreateInfo{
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
    const default_depth_stencil_state = defaultDisabledDepthStencilState();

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
        .pDepthStencilState = selectDepthStencilState(pipeline.stencil, target_sig.depth_format, &stencil_depth_state, &default_depth_stencil_state),
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = pipeline_layout,
        .renderPass = target_render_pass,
        .subpass = 0,
    };
    var new_pipeline: c.VkPipeline = null;
    const res = c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &new_pipeline);
    if (res != c.VK_SUCCESS or new_pipeline == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: compileGraphicsPipelineWithLayout failed result={d} (renderPass={any} samples={d} color_attachments={d})\n", .{ res, target_render_pass, target_sig.samples, target_sig.color_attachment_count });
        return null;
    }
    return new_pipeline;
}

fn rebuildPipeline(
    surface: *VulkanSurface,
    pipeline: *VulkanPipeline,
    target_render_pass: c.VkRenderPass,
    target_sig: PipelineSignature,
) bool {
    const new_pipeline = compileGraphicsPipelineWithLayout(surface, pipeline, pipeline.layout, target_render_pass, target_sig) orelse return false;

    pipeline.installVariant(std.heap.page_allocator, target_sig, target_render_pass, new_pipeline) catch {
        // new_pipeline has never been bound to any command buffer, so it is
        // safe to destroy on OOM while keeping the existing active handle live.
        c.vkDestroyPipeline(surface.device, new_pipeline, null);
        return false;
    };
    pipeline.surface = surface;
    return true;
}

pub const YcbcrBoundPipeline = struct {
    pipeline: c.VkPipeline,
    layout: c.VkPipelineLayout,
};

pub fn getOrCreateYcbcrPipelineForCmd(
    cmd: *const VulkanCommandBuffer,
    pipeline: *VulkanPipeline,
    key: YcbcrKey,
) ?YcbcrBoundPipeline {
    const surface = cmd.surface;
    var target_render_pass = surface.render_pass;
    var target_sig = PipelineSignature{
        .samples = surface.msaa_samples,
        .color_format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .depth_format = surfaceDepthFormat(surface),
        .color_attachment_count = 1,
    };
    if (cmd.has_active_render_pass and cmd.active_render_pass != null) {
        target_render_pass = cmd.active_render_pass;
        target_sig = .{
            .samples = cmd.active_samples,
            .color_format = cmd.active_color_format,
            .depth_format = cmd.active_depth_format,
            .color_attachment_count = cmd.active_color_attachment_count,
        };
    }

    for (pipeline.ycbcr_variants[0..pipeline.ycbcr_variant_count]) |variant| {
        if (variant.key.eql(key) and variant.sig.eql(target_sig)) {
            return .{ .pipeline = variant.pipeline, .layout = variant.layout };
        }
    }

    if (pipeline.ycbcr_variant_count >= MAX_YCBCR_CONFIGS) {
        std.debug.print(
            "[Z-GRAPHICS] ERROR: getOrCreateYcbcrPipelineForCmd: variant cache full ({d}/{d})\n",
            .{ pipeline.ycbcr_variant_count, MAX_YCBCR_CONFIGS },
        );
        return null;
    }

    if (pipeline.vert_spirv == null or pipeline.frag_spirv == null) {
        std.debug.print("[Z-GRAPHICS] ERROR: getOrCreateYcbcrPipelineForCmd: pipeline has no retained SPIR-V; cannot derive YCbCr variant\n", .{});
        return null;
    }

    const entry = mod_surface.getOrCreateYcbcrEntry(surface, key) orelse return null;
    const vk_pipe = compileGraphicsPipelineWithLayout(surface, pipeline, entry.pipeline_layout, target_render_pass, target_sig) orelse return null;

    pipeline.ycbcr_variants[pipeline.ycbcr_variant_count] = .{
        .key = key,
        .sig = target_sig,
        .pipeline = vk_pipe,
        .layout = entry.pipeline_layout,
    };
    pipeline.ycbcr_variant_count += 1;
    std.debug.print(
        "[Z-GRAPHICS] Compiled YCbCr pipeline variant {d}/{d}: format={d} model={d} range={d} samples={d}\n",
        .{ pipeline.ycbcr_variant_count, MAX_YCBCR_CONFIGS, key.vk_format, key.ycbcr_model, key.ycbcr_range, target_sig.samples },
    );
    return .{ .pipeline = vk_pipe, .layout = entry.pipeline_layout };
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
    const vert_len = @min(desc.vertex_shader_len, 16 * 1024 * 1024);
    const vert_code = desc.vertex_shader.?[0..vert_len];
    const frag_len = @min(desc.pixel_shader_len, 16 * 1024 * 1024);
    const frag_code = desc.pixel_shader.?[0..frag_len];
    const vert_module = createShaderModule(surface.device, vert_code) orelse {
        std.debug.print("[Z-GRAPHICS] createPipeline: failed to create vert_module\n", .{});
        return null;
    };
    defer c.vkDestroyShaderModule(surface.device, vert_module, null);
    const frag_module = createShaderModule(surface.device, frag_code) orelse {
        std.debug.print("[Z-GRAPHICS] createPipeline: failed to create frag_module\n", .{});
        return null;
    };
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
    const msaa_sample_shading_enable: u32 = if (surface.sample_rate_shading_enabled and surface.msaa_samples > 1) @as(u32, 1) else 0;
    const msaa_min_sample_shading: f32 = if (msaa_sample_shading_enable != 0) 0.25 else 0;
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
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    const default_depth_stencil_state = defaultDisabledDepthStencilState();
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
        .pDepthStencilState = if (surfaceDepthFormat(surface) != 0) @as(?*const anyopaque, @ptrCast(&default_depth_stencil_state)) else null,
        .pColorBlendState = &color_blending,
        .pDynamicState = &dynamic_state_info,
        .layout = pipeline_layout,
        .renderPass = surface.render_pass,
        .subpass = 0,
    };
    var graphics_pipeline: c.VkPipeline = null;
    if (c.vkCreateGraphicsPipelines(surface.device, null, 1, @as([*]const c.VkGraphicsPipelineCreateInfo, @ptrCast(&pipeline_info)), null, &graphics_pipeline) != c.VK_SUCCESS) {
        std.debug.print("[Z-GRAPHICS] createPipeline: vkCreateGraphicsPipelines failed\n", .{});
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    }

    const vulkan_pipeline = std.heap.page_allocator.create(VulkanPipeline) catch {
        c.vkDestroyPipeline(surface.device, graphics_pipeline, null);
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    };
    vulkan_pipeline.* = .{ .pipeline = graphics_pipeline, .layout = pipeline_layout, .vert_spirv = duplicateSpirv(vert_code), .frag_spirv = duplicateSpirv(frag_code) };
    storeSurfaceSnapshot(vulkan_pipeline, surface);
    storeBlendState(vulkan_pipeline, desc);
    surface.retainChild();
    std.debug.print("[ZG-DIAG] createPipeline OK: pipeline={any} layout={any} msaa={d} dyn_states=2\n", .{ graphics_pipeline, pipeline_layout, surface.msaa_samples });
    return vulkan_pipeline;
}

pub fn destroyPipeline(surface: *VulkanSurface, pipeline: *VulkanPipeline) void {
    if (builtin.os.tag != .linux) return;
    if (surface.device != null) {
        _ = c.vkDeviceWaitIdle(surface.device);
        if (pipeline.pipeline != null) c.vkDestroyPipeline(surface.device, pipeline.pipeline, null);
        for (pipeline.variants.items) |variant| {
            if (variant.pipeline != null and variant.pipeline != pipeline.pipeline) {
                c.vkDestroyPipeline(surface.device, variant.pipeline, null);
            }
        }
        for (pipeline.ycbcr_variants[0..pipeline.ycbcr_variant_count]) |*variant| {
            if (variant.pipeline != null) c.vkDestroyPipeline(surface.device, variant.pipeline, null);
            variant.* = .{};
        }
        pipeline.ycbcr_variant_count = 0;
        if (pipeline.layout != null) c.vkDestroyPipelineLayout(surface.device, pipeline.layout, null);
    }
    pipeline.variants.deinit(std.heap.page_allocator);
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
    var target_sig = PipelineSignature{
        .samples = surface.msaa_samples,
        .color_format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .depth_format = surfaceDepthFormat(surface),
        .color_attachment_count = 1,
    };
    if (cmd.has_active_render_pass and cmd.active_render_pass != null) {
        target_render_pass = cmd.active_render_pass;
        target_sig = .{
            .samples = cmd.active_samples,
            .color_format = cmd.active_color_format,
            .depth_format = cmd.active_depth_format,
            .color_attachment_count = cmd.active_color_attachment_count,
        };
    }

    // Signature-only comparison: a different-but-compatible render-pass
    // handle (same samples/formats/color attachment count) can legally use
    // this pipeline. On mismatch, first reuse a cached variant if we already
    // compiled one for `target_sig`, otherwise compile and cache a new variant
    // without destroying any previously bound handle mid-command-buffer.
    if (!pipeline.activeSignature().eql(target_sig)) {
        if (!pipeline.activateCachedVariant(target_sig)) {
            if (pipeline.vert_spirv == null or pipeline.frag_spirv == null) {
                std.debug.print("[Z-GRAPHICS] ERROR: ZG_CmdBindPipeline: pipeline is incompatible with the active render pass (built for renderPass={any} samples={d} color={d} depth={d} color_attachments={d}, active renderPass={any} samples={d} color={d} depth={d} color_attachments={d}) and cannot be rebuilt (no retained SPIR-V); recreate the pipeline after ZG_SetMSAA. Bind skipped.\n", .{ pipeline.render_pass, pipeline.msaa_samples, pipeline.color_format, pipeline.depth_format, pipeline.color_attachment_count, target_render_pass, target_sig.samples, target_sig.color_format, target_sig.depth_format, target_sig.color_attachment_count });
                return;
            }
            if (!rebuildPipeline(surface, pipeline, target_render_pass, target_sig)) return;
        }
    }

    c.vkCmdBindPipeline(cmd.cmd, c.VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline.pipeline);
    cmd.pipeline_layout = pipeline.layout;
    cmd.active_pipeline = pipeline;
    cmd.active_standard_pipeline = pipeline.pipeline;
    cmd.active_standard_layout = pipeline.layout;
    cmd.active_ycbcr_key = null;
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
    const code = spirv[0..@min(spirv_len, 16 * 1024 * 1024)];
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
    const msaa_sample_shading_enable: u32 = if (surface.sample_rate_shading_enabled and surface.msaa_samples > 1) @as(u32, 1) else 0;
    const msaa_min_sample_shading: f32 = if (msaa_sample_shading_enable != 0) 0.25 else 0;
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

    const default_depth_stencil_state = defaultDisabledDepthStencilState();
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
        .pDepthStencilState = if (surfaceDepthFormat(surface) != 0) @as(?*const anyopaque, @ptrCast(&default_depth_stencil_state)) else null,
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

    const vulkan_pipeline = std.heap.page_allocator.create(VulkanPipeline) catch {
        c.vkDestroyPipeline(surface.device, graphics_pipeline, null);
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    };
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
        const n = @min(b.len, vk_bindings_buf.len);
        for (b[0..n], 0..) |vb, i| {
            vk_bindings_buf[i] = .{
                .binding = vb.binding,
                .stride = vb.stride,
                .inputRate = vb.input_rate,
            };
        }
        binding_count = @intCast(n);
    }
    if (attributes) |a| {
        const n = @min(a.len, vk_attrs_buf.len);
        for (a[0..n], 0..) |va, i| {
            vk_attrs_buf[i] = .{
                .location = va.location,
                .binding = va.binding,
                .format = va.format,
                .offset = va.offset,
            };
        }
        attr_count = @intCast(n);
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
    const msaa_sample_shading_enable: u32 = if (surface.sample_rate_shading_enabled and surface.msaa_samples > 1) @as(u32, 1) else 0;
    const msaa_min_sample_shading: f32 = if (msaa_sample_shading_enable != 0) 0.25 else 0;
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

    const default_depth_stencil_state = defaultDisabledDepthStencilState();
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
        .pDepthStencilState = if (surfaceDepthFormat(surface) != 0) @as(?*const anyopaque, @ptrCast(&default_depth_stencil_state)) else null,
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

    const vulkan_pipeline = std.heap.page_allocator.create(VulkanPipeline) catch {
        c.vkDestroyPipeline(surface.device, graphics_pipeline, null);
        c.vkDestroyPipelineLayout(surface.device, pipeline_layout, null);
        surface.descriptor_set_layout = null;
        c.vkDestroyDescriptorSetLayout(surface.device, descriptor_set_layout, null);
        return null;
    };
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

test "PipelineSignature equality includes color_attachment_count" {
    const base = PipelineSignature{
        .samples = 1,
        .color_format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .depth_format = c.VK_FORMAT_D32_SFLOAT,
        .color_attachment_count = 1,
    };
    const mrt4 = PipelineSignature{
        .samples = 1,
        .color_format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .depth_format = c.VK_FORMAT_D32_SFLOAT,
        .color_attachment_count = 4,
    };
    const depth_only = PipelineSignature{
        .samples = 1,
        .color_format = 0,
        .depth_format = c.VK_FORMAT_D32_SFLOAT,
        .color_attachment_count = 0,
    };

    try std.testing.expect(base.eql(base));
    try std.testing.expect(!base.eql(mrt4));
    try std.testing.expect(!base.eql(depth_only));
}

test "VulkanPipeline caches and reuses compiled variants without destroying active handles" {
    const alloc = std.testing.allocator;
    const h0: c.VkPipeline = @ptrFromInt(0x1000);
    const h1: c.VkPipeline = @ptrFromInt(0x2000);
    const h2: c.VkPipeline = @ptrFromInt(0x3000);
    const rp0: c.VkRenderPass = @ptrFromInt(0x100);
    const rp1: c.VkRenderPass = @ptrFromInt(0x200);
    const rp2: c.VkRenderPass = @ptrFromInt(0x300);

    const sig_surface = PipelineSignature{
        .samples = 4,
        .color_format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .depth_format = c.VK_FORMAT_D32_SFLOAT,
        .color_attachment_count = 1,
    };
    const sig_mrt = PipelineSignature{
        .samples = 1,
        .color_format = c.VK_FORMAT_R8G8B8A8_UNORM,
        .depth_format = c.VK_FORMAT_D32_SFLOAT,
        .color_attachment_count = 3,
    };
    const sig_depth_only = PipelineSignature{
        .samples = 1,
        .color_format = 0,
        .depth_format = c.VK_FORMAT_D32_SFLOAT,
        .color_attachment_count = 0,
    };

    var p = VulkanPipeline{
        .pipeline = h0,
        .layout = null,
        .render_pass = rp0,
        .msaa_samples = sig_surface.samples,
        .color_format = sig_surface.color_format,
        .depth_format = sig_surface.depth_format,
        .color_attachment_count = sig_surface.color_attachment_count,
    };
    defer p.variants.deinit(alloc);

    // Cache miss for MRT: install h1, retaining h0 in variants.
    try std.testing.expect(!p.activateCachedVariant(sig_mrt));
    try p.installVariant(alloc, sig_mrt, rp1, h1);
    try std.testing.expectEqual(h1, p.pipeline);
    try std.testing.expect(p.activeSignature().eql(sig_mrt));
    try std.testing.expectEqual(@as(usize, 1), p.variants.items.len);
    try std.testing.expectEqual(h0, p.variants.items[0].pipeline);

    // Cache hit back to surface: reuses h0 and stashes h1 without allocating.
    try std.testing.expect(p.activateCachedVariant(sig_surface));
    try std.testing.expectEqual(h0, p.pipeline);
    try std.testing.expectEqual(rp0, p.render_pass);
    try std.testing.expectEqual(@as(usize, 1), p.variants.items.len);
    try std.testing.expectEqual(h1, p.variants.items[0].pipeline);

    // Cache miss for depth-only: install h2, retaining both h1 and h0.
    try std.testing.expect(!p.activateCachedVariant(sig_depth_only));
    try p.installVariant(alloc, sig_depth_only, rp2, h2);
    try std.testing.expectEqual(h2, p.pipeline);
    try std.testing.expectEqual(@as(usize, 2), p.variants.items.len);
    try std.testing.expectEqual(h1, p.variants.items[0].pipeline);
    try std.testing.expectEqual(h0, p.variants.items[1].pipeline);
}

test "buildColorBlendState handles depth-only, single, MRT, and >8 clamping" {
    const p = VulkanPipeline{
        .pipeline = null,
        .layout = null,
        .blend_enable = 1,
        .src_color_blend_factor = 6,
        .dst_color_blend_factor = 7,
        .color_blend_op = 0,
        .src_alpha_blend_factor = 1,
        .dst_alpha_blend_factor = 7,
        .alpha_blend_op = 0,
    };
    var buf: [8]c.VkPipelineColorBlendAttachmentState = undefined;

    // Depth-only pass: 0 attachments, null pointer.
    const depth_only = buildColorBlendState(&p, 0, &buf);
    try std.testing.expectEqual(@as(u32, 0), depth_only.attachmentCount);
    try std.testing.expect(depth_only.pAttachments == null);

    // MRT pass with 4 color attachments.
    const mrt4 = buildColorBlendState(&p, 4, &buf);
    try std.testing.expectEqual(@as(u32, 4), mrt4.attachmentCount);
    try std.testing.expect(mrt4.pAttachments != null);
    for (0..4) |i| {
        try std.testing.expectEqual(@as(u32, 0xF), mrt4.pAttachments.?[i].colorWriteMask);
        try std.testing.expectEqual(@as(u32, 1), mrt4.pAttachments.?[i].blendEnable);
        try std.testing.expectEqual(@as(u32, 6), mrt4.pAttachments.?[i].srcColorBlendFactor);
        try std.testing.expectEqual(@as(u32, 7), mrt4.pAttachments.?[i].dstColorBlendFactor);
    }

    // Requests above 8 are clamped to the 8-attachment buffer cap.
    const clamped = buildColorBlendState(&p, 12, &buf);
    try std.testing.expectEqual(@as(u32, 8), clamped.attachmentCount);
    try std.testing.expect(clamped.pAttachments != null);
}

test "selectDepthStencilState supplies disabled state on depth-bearing passes" {
    const stencil_state = c.VkPipelineDepthStencilStateCreateInfo{
        .sType = c.VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
        .depthTestEnable = 0,
        .depthWriteEnable = 0,
        .depthCompareOp = c.VK_COMPARE_OP_ALWAYS,
        .depthBoundsTestEnable = 0,
        .stencilTestEnable = 1,
        .front = .{ .failOp = 0, .passOp = 0, .depthFailOp = 0, .compareOp = 0, .compareMask = 0xFF, .writeMask = 0xFF, .reference = 1 },
        .back = .{ .failOp = 0, .passOp = 0, .depthFailOp = 0, .compareOp = 0, .compareMask = 0xFF, .writeMask = 0xFF, .reference = 1 },
        .minDepthBounds = 0,
        .maxDepthBounds = 1,
    };
    const disabled_state = defaultDisabledDepthStencilState();

    // Verify disabled state defaults.
    try std.testing.expectEqual(@as(u32, 0), disabled_state.depthTestEnable);
    try std.testing.expectEqual(@as(u32, 0), disabled_state.depthWriteEnable);
    try std.testing.expectEqual(@as(u32, 0), disabled_state.stencilTestEnable);

    // Color-only non-stencil pass -> null.
    try std.testing.expect(selectDepthStencilState(false, 0, &stencil_state, &disabled_state) == null);

    // Depth-bearing non-stencil pass -> default disabled state (non-null).
    const depth_ptr = selectDepthStencilState(false, c.VK_FORMAT_D32_SFLOAT, &stencil_state, &disabled_state);
    try std.testing.expectEqual(@as(?*const anyopaque, @ptrCast(&disabled_state)), depth_ptr);

    // Stencil pipeline -> stencil state.
    const stencil_ptr = selectDepthStencilState(true, c.VK_FORMAT_D32_SFLOAT_S8_UINT, &stencil_state, &disabled_state);
    try std.testing.expectEqual(@as(?*const anyopaque, @ptrCast(&stencil_state)), stencil_ptr);
}
