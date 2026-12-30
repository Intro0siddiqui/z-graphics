// Vulkan RHI backend — modularized barrel module.
// All public symbols are re-exported from `src/vulkan/*.zig`.

const c_abi = @import("vulkan/c_abi.zig");
const types = @import("vulkan/types.zig");
const window = @import("vulkan/window.zig");
const surface = @import("vulkan/surface.zig");
const buffer = @import("vulkan/buffer.zig");
const command = @import("vulkan/command.zig");
const pipeline = @import("vulkan/pipeline.zig");
const texture = @import("vulkan/texture.zig");
const query = @import("vulkan/query.zig");
const mrt_stencil = @import("vulkan/mrt_stencil.zig");
const framebuffer = @import("vulkan/framebuffer.zig");

// c_abi
pub const VK_STENCIL_FACE_FRONT_AND_BACK = c_abi.VK_STENCIL_FACE_FRONT_AND_BACK;
pub const VK_INDEX_TYPE_UINT16 = c_abi.VK_INDEX_TYPE_UINT16;
pub const VK_INDEX_TYPE_UINT32 = c_abi.VK_INDEX_TYPE_UINT32;
pub const VertexBinding = c_abi.VertexBinding;
pub const VertexAttribute = c_abi.VertexAttribute;

// types
pub const VulkanSurface = types.VulkanSurface;
pub const ZawraVulkanContext = types.ZawraVulkanContext;
pub const VulkanBuffer = types.VulkanBuffer;
pub const LayerState = types.LayerState;
pub const LayerPushConstants = types.LayerPushConstants;
pub const VulkanCommandBuffer = types.VulkanCommandBuffer;
pub const VulkanPipeline = types.VulkanPipeline;
pub const StorageBinding = types.StorageBinding;
pub const VulkanComputePipeline = types.VulkanComputePipeline;
pub const VulkanTexture = types.VulkanTexture;
pub const VulkanShaderModule = types.VulkanShaderModule;
pub const VulkanTimerQuery = types.VulkanTimerQuery;
pub const MRTSurface = types.MRTSurface;
pub const StencilSurface = types.StencilSurface;
pub const Renderbuffer = types.Renderbuffer;
pub const Framebuffer = types.Framebuffer;

// window
pub const createWindow = window.createWindow;
pub const flush = window.flush;
pub const pollEvents = window.pollEvents;
pub const checkWindowResize = window.checkWindowResize;
pub const shouldClose = window.shouldClose;
pub const getWindowPollFd = window.getWindowPollFd;
pub const getNextRepeatTimeoutMs = window.getNextRepeatTimeoutMs;
pub const requestFrameCallback = window.requestFrameCallback;
pub const hasFrameCallbackPending = window.hasFrameCallbackPending;
pub const consumeFrameReady = window.consumeFrameReady;
pub const isWindowSuspended = window.isWindowSuspended;
pub const setPointerCallback = window.setPointerCallback;
pub const setScrollCallback = window.setScrollCallback;
pub const setKeyboardCallback = window.setKeyboardCallback;
pub const getWaylandDisplay = window.getWaylandDisplay;
pub const getWaylandSurface = window.getWaylandSurface;
pub const getWaylandSubcompositor = window.getWaylandSubcompositor;
pub const getWaylandCompositor = window.getWaylandCompositor;
pub const setChildSurfaceDesync = window.setChildSurfaceDesync;
pub const setChildSurfacePassthroughInput = window.setChildSurfacePassthroughInput;
pub const showChildSurface = window.showChildSurface;
pub const hideChildSurface = window.hideChildSurface;
pub const detachChildSurface = window.detachChildSurface;
pub const setWindowTitle = window.setWindowTitle;
pub const getWindowScale = window.getWindowScale;
pub const setWindowScale = window.setWindowScale;
pub const setWindowUserData = window.setWindowUserData;
pub const getWindowUserData = window.getWindowUserData;
pub const setTextInputCallback = window.setTextInputCallback;
pub const setKeyExCallback = window.setKeyExCallback;
pub const setImeVisibilityCallback = window.setImeVisibilityCallback;
pub const requestImeVisibility = window.requestImeVisibility;
pub const androidWrapNativeWindow = window.androidWrapNativeWindow;
pub const androidGetNativeWindow = window.androidGetNativeWindow;
pub const androidDestroyWindow = window.androidDestroyWindow;
pub const androidDispatchTouch = window.androidDispatchTouch;
pub const androidDispatchText = window.androidDispatchText;
pub const androidDispatchKey = window.androidDispatchKey;

// surface
pub const getDeviceProperty = surface.getDeviceProperty;
pub const getVulkanContext = surface.getVulkanContext;
pub const createSurface = surface.createSurface;
pub const destroySurface = surface.destroySurface;
pub const detachNativeWindow = surface.detachNativeWindow;
pub const replaceNativeWindow = surface.replaceNativeWindow;
pub const swapBuffers = surface.swapBuffers;
pub const present = surface.present;
pub const recreateSwapchain = surface.recreateSwapchain;
pub const setMSAA = surface.setMSAA;
pub const setPresentMode = surface.setPresentMode;
pub const getSupportedPresentModes = surface.getSupportedPresentModes;
pub const exportSurfaceFD = surface.exportSurfaceFD;
pub const exportSurfaceDMABuf = surface.exportSurfaceDMABuf;
pub const querySupportedDMABufFormats = surface.querySupportedDMABufFormats;

// buffer
pub const createBuffer = buffer.createBuffer;
pub const destroyBuffer = buffer.destroyBuffer;
pub const uploadBuffer = buffer.uploadBuffer;
pub const getBufferSize = buffer.getBufferSize;
pub const createUniformBuffer = buffer.createUniformBuffer;
pub const uploadUniformBuffer = buffer.uploadUniformBuffer;
pub const cmdBindUniformBuffer = buffer.cmdBindUniformBuffer;
pub const createStorageBuffer = buffer.createStorageBuffer;
pub const bindStorageBuffer = buffer.bindStorageBuffer;

// command
pub const beginCommandBuffer = command.beginCommandBuffer;
pub const cmdClearColor = command.cmdClearColor;
pub const cmdClearAttachments = command.cmdClearAttachments;
pub const cmdSetViewport = command.cmdSetViewport;
pub const cmdSetScissor = command.cmdSetScissor;
pub const submitCommandBuffer = command.submitCommandBuffer;
pub const cmdBindTexture = command.cmdBindTexture;
pub const cmdBindVertexBuffer = command.cmdBindVertexBuffer;
pub const cmdDraw = command.cmdDraw;
pub const cmdBindVertexBuffers = command.cmdBindVertexBuffers;
pub const cmdDrawInstanced = command.cmdDrawInstanced;
pub const cmdBindIndexBuffer = command.cmdBindIndexBuffer;
pub const cmdDrawIndexed = command.cmdDrawIndexed;
pub const cmdPushConstants = command.cmdPushConstants;
pub const cmdCopyTexture = command.cmdCopyTexture;
pub const beginLayer = command.beginLayer;
pub const endLayer = command.endLayer;
pub const setLayerOrder = command.setLayerOrder;

// pipeline
pub const createPipeline = pipeline.createPipeline;
pub const destroyPipeline = pipeline.destroyPipeline;
pub const cmdBindPipeline = pipeline.cmdBindPipeline;
pub const createComputePipeline = pipeline.createComputePipeline;
pub const destroyComputePipeline = pipeline.destroyComputePipeline;
pub const cmdBindComputePipeline = pipeline.cmdBindComputePipeline;
pub const cmdDispatch = pipeline.cmdDispatch;
pub const createShaderModulePublic = pipeline.createShaderModulePublic;
pub const destroyShaderModulePublic = pipeline.destroyShaderModulePublic;
pub const createPipelineFromShadersPublic = pipeline.createPipelineFromShadersPublic;
pub const createPipelineFromShadersWithLayout = pipeline.createPipelineFromShadersWithLayout;

// texture
pub const uploadTexture = texture.uploadTexture;
pub const createTexture = texture.createTexture;
pub const importTextureFD = texture.importTextureFD;
pub const importTextureDMABuf = texture.importTextureDMABuf;
pub const importTextureDMABufMultiPlane = texture.importTextureDMABufMultiPlane;
pub const closeUniquePlaneFds = texture.closeUniquePlaneFds;
pub const destroyTexture = texture.destroyTexture;
pub const setTextureParams = texture.setTextureParams;
pub const readbackTexture = texture.readbackTexture;
pub const uploadTextureRegion = texture.uploadTextureRegion;

// query
pub const createTimerQuery = query.createTimerQuery;
pub const destroyTimerQuery = query.destroyTimerQuery;
pub const cmdResetQueryPool = query.cmdResetQueryPool;
pub const cmdWriteTimestamp = query.cmdWriteTimestamp;
pub const cmdWriteTimestampEnd = query.cmdWriteTimestampEnd;
pub const getTimerQueryResults = query.getTimerQueryResults;

// mrt_stencil
pub const createMRTSurface = mrt_stencil.createMRTSurface;
pub const destroyMRTSurface = mrt_stencil.destroyMRTSurface;
pub const beginMRTCommandBuffer = mrt_stencil.beginMRTCommandBuffer;
pub const endMRTSurface = mrt_stencil.endMRTSurface;
pub const readMRTTexture = mrt_stencil.readMRTTexture;
pub const createStencilSurface = mrt_stencil.createStencilSurface;
pub const destroyStencilSurface = mrt_stencil.destroyStencilSurface;
pub const beginStencilCommandBuffer = mrt_stencil.beginStencilCommandBuffer;
pub const endStencilSurface = mrt_stencil.endStencilSurface;
pub const cmdBindStencilPipeline = mrt_stencil.cmdBindStencilPipeline;
pub const cmdSetStencilMask = mrt_stencil.cmdSetStencilMask;
pub const readStencilColorTexture = mrt_stencil.readStencilColorTexture;
pub const createStencilPipeline = mrt_stencil.createStencilPipeline;

// framebuffer
pub const createRenderbuffer = framebuffer.createRenderbuffer;
pub const destroyRenderbuffer = framebuffer.destroyRenderbuffer;
pub const createFramebuffer = framebuffer.createFramebuffer;
pub const destroyFramebuffer = framebuffer.destroyFramebuffer;
pub const cmdBindFramebuffer = framebuffer.cmdBindFramebuffer;
pub const framebufferAttachTexture = framebuffer.framebufferAttachTexture;
pub const framebufferAttachRenderbuffer = framebuffer.framebufferAttachRenderbuffer;
