const std = @import("std");

pub const c = struct {
    pub const VkInstance = ?*anyopaque;
    pub const VkPhysicalDevice = ?*anyopaque;
    pub const VkDevice = ?*anyopaque;
    pub const VkQueue = ?*anyopaque;
    pub const VkSurfaceKHR = ?*anyopaque;
    pub const VkImage = ?*anyopaque;
    pub const VkDeviceMemory = ?*anyopaque;
    pub const VkImageView = ?*anyopaque;
    pub const VkRenderPass = ?*anyopaque;
    pub const VkFence = ?*anyopaque;
    pub const VkSwapchainKHR = ?*anyopaque;
    pub const VkPipeline = ?*anyopaque;
    pub const VkPipelineLayout = ?*anyopaque;
    pub const VkCommandBuffer = ?*anyopaque;
    pub const VkBuffer = ?*anyopaque;
    pub const VkCommandPool = ?*anyopaque;
    pub const VkShaderModule = ?*anyopaque;
    pub const VkDescriptorSetLayout = ?*anyopaque;
    pub const VkDescriptorPool = ?*anyopaque;
    pub const VkDescriptorSet = ?*anyopaque;
    pub const VkSampler = ?*anyopaque;
    pub const VkFormat = u32;
    pub const VkResult = i32;
    pub const VkStructureType = u32;
    pub const VkBufferUsageFlags = u32;

    pub const VkSemaphore = ?*anyopaque;
    pub const VkSemaphoreCreateInfo = extern struct {
        sType: VkStructureType = 9, // VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
    };
    pub extern "vulkan" fn vkCreateSemaphore(device: VkDevice, pCreateInfo: *const VkSemaphoreCreateInfo, pAllocator: ?*const anyopaque, pSemaphore: *VkSemaphore) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroySemaphore(device: VkDevice, semaphore: VkSemaphore, pAllocator: ?*const anyopaque) callconv(.c) void;

    pub const VK_SUCCESS = 0;
    pub const VK_TIMEOUT: i32 = 2;
    pub const VK_TRUE = 1;
    pub const VK_STRUCTURE_TYPE_APPLICATION_INFO = 0;
    pub const VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO = 1;
    pub const VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO = 2;
    pub const VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO = 3;
    pub const VK_STRUCTURE_TYPE_SUBMIT_INFO = 4;
    pub const VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO = 5;
    pub const VK_STRUCTURE_TYPE_FENCE_CREATE_INFO = 8;
    pub const VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO = 14;
    pub const VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO = 15;
    pub const VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR = 1000008000;
    pub const VK_STRUCTURE_TYPE_PRESENT_INFO_KHR = 1000001001;
    pub const VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO = 1000072001;
    pub const VK_STRUCTURE_TYPE_EXPORT_MEMORY_ALLOCATE_INFO = 1000072002;
    pub const VK_STRUCTURE_TYPE_IMPORT_MEMORY_FD_INFO_KHR = 1000074000;
    pub const VK_STRUCTURE_TYPE_MEMORY_FD_PROPERTIES_KHR = 1000074001;
    pub const VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_LIST_CREATE_INFO_EXT: u32 = 1000158003;
    pub const VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_PROPERTIES_EXT: u32 = 1000158005;
    pub const VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_EXPLICIT_CREATE_INFO_EXT: u32 = 1000158004;
    pub const VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_IMAGE_DRM_FORMAT_MODIFIER_INFO_EXT: u32 = 1000158002;
pub const VK_STRUCTURE_TYPE_FORMAT_PROPERTIES_2: u32 = 1000059002;
pub const VK_STRUCTURE_TYPE_DRM_FORMAT_MODIFIER_PROPERTIES_LIST_EXT: u32 = 1000158000;
pub const VK_FORMAT_FEATURE_SAMPLED_IMAGE_BIT: u32 = 0x00000001;
pub const VK_FORMAT_FEATURE_MIDPOINT_CHROMA_SAMPLES_BIT: u32 = 0x00020000;
pub const VK_FORMAT_FEATURE_COSITED_CHROMA_SAMPLES_BIT: u32 = 0x00800000;
    pub const VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO: u32 = 1000127001;
    pub const VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_IMAGE_FORMAT_INFO_2: u32 = 1000059004;
    pub const VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_EXTERNAL_IMAGE_FORMAT_INFO: u32 = 1000071008;
    pub const VK_STRUCTURE_TYPE_EXTERNAL_IMAGE_FORMAT_PROPERTIES: u32 = 1000071009;
    pub const VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT: u32 = 512;
    pub const VK_IMAGE_TILING_DRM_FORMAT_MODIFIER_EXT: u32 = 1000158000;
    pub const VK_IMAGE_TILING_LINEAR: u32 = 1;

    pub const DRM_FORMAT_MOD_LINEAR: u64 = 0;
    pub const DRM_FORMAT_MOD_INVALID: u64 = 0x00ffffffffffffff;
    pub const DRM_FORMAT_ABGR8888: u32 = 0x34324241;
    pub const DRM_FORMAT_ARGB8888: u32 = 0x34325241;
    pub const DRM_FORMAT_NV12: u32 = 0x3231564E;
    pub const DRM_FORMAT_P010: u32 = 0x30313050;
    pub const VK_FENCE_CREATE_SIGNALED_BIT: u32 = 1;
    pub const VK_NOT_READY: i32 = 1;

    pub const VK_API_VERSION_1_0 = (1 << 22) | (0 << 12) | 0;
    pub fn VK_MAKE_VERSION(major: u32, minor: u32, patch: u32) u32 {
        return (major << 22) | (minor << 12) | patch;
    }

    pub const VkViewport = extern struct { x: f32, y: f32, width: f32, height: f32, minDepth: f32, maxDepth: f32 };
    pub const VkRect2D = extern struct { offset: extern struct { x: i32, y: i32 }, extent: extern struct { width: u32, height: u32 } };

    pub const VkPipelineColorBlendAttachmentState = extern struct {
        blendEnable: u32,
        srcColorBlendFactor: u32,
        dstColorBlendFactor: u32,
        colorBlendOp: u32,
        srcAlphaBlendFactor: u32,
        dstAlphaBlendFactor: u32,
        alphaBlendOp: u32,
        colorWriteMask: u32,
    };

    pub const VkApplicationInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_APPLICATION_INFO,
        pNext: ?*const anyopaque = null,
        pApplicationName: ?[*:0]const u8,
        applicationVersion: u32,
        pEngineName: ?[*:0]const u8,
        engineVersion: u32,
        apiVersion: u32,
    };

    pub const VkInstanceCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        pApplicationInfo: ?*const VkApplicationInfo,
        enabledLayerCount: u32 = 0,
        ppEnabledLayerNames: ?[*]const [*:0]const u8 = null,
        enabledExtensionCount: u32 = 0,
        ppEnabledExtensionNames: ?[*]const [*:0]const u8 = null,
    };

    pub const VkDeviceQueueCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        queueFamilyIndex: u32,
        queueCount: u32,
        pQueuePriorities: *const f32,
    };

    pub const VkPhysicalDeviceFeatures = extern struct {
        robustBufferAccess: u32 = 0,
        fullDrawIndexUint32: u32 = 0,
        imageCubeArray: u32 = 0,
        independentBlend: u32 = 0,
        geometryShader: u32 = 0,
        tessellationShader: u32 = 0,
        sampleRateShading: u32 = 0,
        dualSrcBlend: u32 = 0,
        logicOp: u32 = 0,
        multiDrawIndirect: u32 = 0,
        drawIndirectFirstInstance: u32 = 0,
        depthClamp: u32 = 0,
        depthBiasClamp: u32 = 0,
        fillModeNonSolid: u32 = 0,
        depthBounds: u32 = 0,
        wideLines: u32 = 0,
        largePoints: u32 = 0,
        alphaToOne: u32 = 0,
        multiViewport: u32 = 0,
        samplerAnisotropy: u32 = 0,
        textureCompressionETC2: u32 = 0,
        textureCompressionASTC_LDR: u32 = 0,
        textureCompressionBC: u32 = 0,
        occlusionQueryPrecise: u32 = 0,
        pipelineStatisticsQuery: u32 = 0,
        vertexPipelineStoresAndAtomics: u32 = 0,
        fragmentStoresAndAtomics: u32 = 0,
        shaderTessellationAndGeometryPointSize: u32 = 0,
        shaderImageGatherExtended: u32 = 0,
        shaderStorageImageExtendedFormats: u32 = 0,
        shaderStorageImageMultisample: u32 = 0,
        shaderStorageImageReadWithoutFormat: u32 = 0,
        shaderStorageImageWriteWithoutFormat: u32 = 0,
        shaderUniformBufferArrayDynamicIndexing: u32 = 0,
        shaderSampledImageArrayDynamicIndexing: u32 = 0,
        shaderStorageBufferArrayDynamicIndexing: u32 = 0,
        shaderStorageImageArrayDynamicIndexing: u32 = 0,
        shaderClipDistance: u32 = 0,
        shaderCullDistance: u32 = 0,
        shaderFloat64: u32 = 0,
        shaderInt64: u32 = 0,
        shaderInt16: u32 = 0,
        shaderResourceResidency: u32 = 0,
        shaderResourceMinLod: u32 = 0,
        sparseBinding: u32 = 0,
        sparseResidencyBuffer: u32 = 0,
        sparseResidencyImage2D: u32 = 0,
        sparseResidencyImage3D: u32 = 0,
        sparseResidency2Samples: u32 = 0,
        sparseResidency4Samples: u32 = 0,
        sparseResidency8Samples: u32 = 0,
        sparseResidency16Samples: u32 = 0,
        sparseResidencyAliased: u32 = 0,
        variableMultisampleRate: u32 = 0,
        inheritedQueries: u32 = 0,
    };

    pub const VkDeviceCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        queueCreateInfoCount: u32,
        pQueueCreateInfos: [*]const VkDeviceQueueCreateInfo,
        enabledLayerCount: u32 = 0,
        ppEnabledLayerNames: ?[*]const [*:0]const u8 = null,
        enabledExtensionCount: u32 = 0,
        ppEnabledExtensionNames: ?[*]const [*:0]const u8 = null,
        pEnabledFeatures: ?*const VkPhysicalDeviceFeatures = null,
    };

    pub const VkAndroidSurfaceCreateInfoKHR = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        window: ?*anyopaque,
    };

    pub const VkPresentInfoKHR = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,
        pNext: ?*const anyopaque = null,
        waitSemaphoreCount: u32 = 0,
        pWaitSemaphores: ?*const anyopaque = null,
        swapchainCount: u32,
        pSwapchains: [*]const VkSwapchainKHR,
        pImageIndices: [*]const u32,
        pResults: ?*VkResult = null,
    };

    pub const VkQueueFamilyProperties = extern struct {
        queueFlags: u32,
        queueCount: u32,
        timestampValidBits: u32,
        minImageTransferGranularity: extern struct { width: u32, height: u32, depth: u32 },
    };

    pub const VkPhysicalDeviceMemoryProperties = extern struct {
        memoryTypeCount: u32,
        memoryTypes: [32]extern struct { propertyFlags: u32, heapIndex: u32 },
        memoryHeapCount: u32,
        memoryHeaps: [16]extern struct { size: u64, flags: u32 },
    };

    pub const VkPhysicalDeviceLimits = extern struct {
        maxImageDimension1D: u32,
        maxImageDimension2D: u32,
        maxImageDimension3D: u32,
        maxImageArrayLayers: u32,
        maxTexelBufferElements: u32,
        maxUniformBufferRange: u32,
        maxStorageBufferRange: u32,
        maxPushConstantsSize: u32,
        maxMemoryAllocationCount: u32,
        maxSamplerAllocationCount: u32,
        bufferImageGranularity: u64,
        sparseAddressSpaceSize: u64,
        maxBoundDescriptorSets: u32,
        maxPerStageDescriptorSamplers: u32,
        maxPerStageDescriptorUniformBuffers: u32,
        maxPerStageDescriptorStorageBuffers: u32,
        maxPerStageDescriptorSampledImages: u32,
        maxPerStageDescriptorStorageImages: u32,
        maxPerStageDescriptorInputAttachments: u32,
        maxPerStageResources: u32,
        maxDescriptorSetSamplers: u32,
        maxDescriptorSetUniformBuffers: u32,
        maxDescriptorSetUniformBuffersDynamic: u32,
        maxDescriptorSetStorageBuffers: u32,
        maxDescriptorSetStorageBuffersDynamic: u32,
        maxDescriptorSetSampledImages: u32,
        maxDescriptorSetStorageImages: u32,
        maxDescriptorSetInputAttachments: u32,
        maxVertexInputAttributes: u32,
        maxVertexInputBindings: u32,
        maxVertexInputAttributeOffset: u32,
        maxVertexInputBindingStride: u32,
        maxVertexOutputComponents: u32,
        maxTessellationGenerationLevel: u32,
        maxTessellationPatchSize: u32,
        maxTessellationControlPerVertexInputComponents: u32,
        maxTessellationControlPerVertexOutputComponents: u32,
        maxTessellationControlPerPatchOutputComponents: u32,
        maxTessellationControlTotalOutputComponents: u32,
        maxTessellationEvaluationInputComponents: u32,
        maxTessellationEvaluationOutputComponents: u32,
        maxGeometryShaderInvocations: u32,
        maxGeometryInputComponents: u32,
        maxGeometryOutputComponents: u32,
        maxGeometryOutputVertices: u32,
        maxGeometryTotalOutputComponents: u32,
        maxFragmentInputComponents: u32,
        maxFragmentOutputAttachments: u32,
        maxFragmentDataSrcBlendAttachments: u32,
        maxFragmentDataDstBlendAttachments: u32,
        maxFragmentDualSrcAttachments: u32,
        maxFragmentCombinedInputOutputComponents: u32,
        maxComputeWorkGroupCount: [3]u32,
        maxComputeWorkGroupSize: [3]u32,
        maxComputeWorkGroupInvocations: u32,
        maxComputeFixedWorkGroupSize: [3]u32,
        subPixelPrecisionBits: u32,
        subTexelPrecisionBits: u32,
        mipmapPrecisionBits: u32,
        maxDrawIndexedIndexValue: u32,
        maxDrawIndirectCount: u32,
        maxSamplerLodBias: f32,
        maxSamplerAnisotropy: f32,
        maxViewports: u32,
        maxViewportDimensions: [2]u32,
        viewportBoundsRange: [2]f32,
        viewportSubPixelBits: u32,
        minMemoryMapAlignment: u64,
        minTexelBufferOffsetAlignment: u64,
        minUniformBufferOffsetAlignment: u64,
        minStorageBufferOffsetAlignment: u64,
        minTexelOffset: i32,
        maxTexelOffset: u32,
        minTexelGatherOffset: i32,
        maxTexelGatherOffset: u32,
        minInterpolationOffset: f32,
        maxInterpolationOffset: f32,
        subPixelOffsetFractionalBits: u32,
        maxFramebufferWidth: u32,
        maxFramebufferHeight: u32,
        maxFramebufferLayers: u32,
        framebufferColorSampleCounts: u32,
        framebufferDepthSampleCounts: u32,
        framebufferStencilSampleCounts: u32,
        framebufferNoAttachmentsSampleCounts: u32,
        maxColorAttachments: u32,
        sampledImageColorSampleCounts: u32,
        sampledImageIntegerSampleCounts: u32,
        sampledImageDepthSampleCounts: u32,
        sampledImageStencilSampleCounts: u32,
        storageImageSampleCounts: u32,
        maxSampleMaskWords: u32,
        timestampComputeAndGraphics: u32,
        timestampPeriod: f32,
        maxClipDistances: u32,
        maxCullDistances: u32,
        maxCombinedClipAndCullDistances: u32,
        discreteQueuePriorities: u32,
        pointSizeRange: [2]f32,
        lineWidthRange: [2]f32,
        pointSizeGranularity: f32,
        lineWidthGranularity: f32,
        strictLines: u32,
        standardSampleLocations: u32,
        optimalBufferCopyOffsetAlignment: u64,
        optimalBufferCopyRowPitchAlignment: u64,
        nonCoherentAtomSize: u64,
    };

    pub const VkPhysicalDeviceProperties = extern struct {
        apiVersion: u32,
        driverVersion: u32,
        vendorID: u32,
        deviceID: u32,
        deviceType: u32,
        deviceName: [256]u8,
        pipelineCacheUUID: [16]u8,
        limits: VkPhysicalDeviceLimits,
        sparseProperties: extern struct {
            residencyAlignedMipSize: u32,
            residencyNonResidentStrict: u32,
            residencyStandard2DBlockShape: u32,
            residencyStandard2DMultisampleBlockShape: u32,
            residencyStandard3DBlockShape: u32,
            residencyStandard3DMultisampleBlockShape: u32,
            residencyUnsupported64bitAtomics: u32,
            residencyUnsampledResidencyNonResidentStrict: u32,
        },
    };

    pub extern "vulkan" fn vkGetPhysicalDeviceProperties(physicalDevice: VkPhysicalDevice, pProperties: *VkPhysicalDeviceProperties) callconv(.c) void;
    pub extern "vulkan" fn vkGetPhysicalDeviceFeatures(physicalDevice: VkPhysicalDevice, pFeatures: *VkPhysicalDeviceFeatures) callconv(.c) void;

    pub const VkMemoryRequirements = extern struct {
        size: u64,
        alignment: u64,
        memoryTypeBits: u32,
    };

    pub const VkMemoryAllocateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
        pNext: ?*const anyopaque = null,
        allocationSize: u64,
        memoryTypeIndex: u32,
    };

    pub const VkImageCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        imageType: u32,
        format: VkFormat,
        extent: extern struct { width: u32, height: u32, depth: u32 },
        mipLevels: u32,
        arrayLayers: u32,
        samples: u32,
        tiling: u32,
        usage: u32,
        sharingMode: u32,
        queueFamilyIndexCount: u32 = 0,
        pQueueFamilyIndices: ?*const u32 = null,
        initialLayout: u32,
    };

    pub const VkExternalMemoryImageCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        handleTypes: u32,
    };

    pub const VkExportMemoryAllocateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_EXPORT_MEMORY_ALLOCATE_INFO,
        pNext: ?*const anyopaque = null,
        handleTypes: u32,
    };

    pub const VkMemoryGetFdInfoKHR = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_MEMORY_GET_FD_INFO_KHR,
        pNext: ?*const anyopaque = null,
        memory: VkDeviceMemory,
        handleType: u32,
    };

    pub const VkImageViewCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        image: VkImage,
        viewType: u32,
        format: VkFormat,
        components: extern struct { r: u32, g: u32, b: u32, a: u32 },
        subresourceRange: extern struct { aspectMask: u32, baseMipLevel: u32, levelCount: u32, baseArrayLayer: u32, layerCount: u32 },
    };

    pub const VkImageDrmFormatModifierListCreateInfoEXT = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_LIST_CREATE_INFO_EXT,
        pNext: ?*const anyopaque = null,
        drmFormatModifierCount: u32,
        pDrmFormatModifiers: [*]const u64,
    };

    pub const VkImageDrmFormatModifierPropertiesEXT = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_PROPERTIES_EXT,
        pNext: ?*anyopaque = null,
        drmFormatModifier: u64 = 0,
    };

    pub const VkImageDrmFormatModifierExplicitCreateInfoEXT = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMAGE_DRM_FORMAT_MODIFIER_EXPLICIT_CREATE_INFO_EXT,
        pNext: ?*const anyopaque = null,
        drmFormatModifier: u64,
        drmFormatModifierPlaneCount: u32,
        pPlaneLayouts: [*]const VkSubresourceLayout,
    };

    pub const VkMemoryDedicatedAllocateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO,
        pNext: ?*const anyopaque = null,
        image: VkImage = null,
        buffer: VkBuffer = null,
    };

    pub const VkFormatProperties = extern struct {
    linearTilingFeatures: u32 = 0,
    optimalTilingFeatures: u32 = 0,
    bufferFeatures: u32 = 0,
};

pub const VkFormatProperties2 = extern struct {
    sType: u32 = VK_STRUCTURE_TYPE_FORMAT_PROPERTIES_2,
    pNext: ?*anyopaque = null,
    formatProperties: VkFormatProperties = .{},
};

pub const VkDrmFormatModifierPropertiesEXT = extern struct {
    drmFormatModifier: u64 = 0,
    drmFormatModifierPlaneCount: u32 = 0,
    drmFormatModifierTilingFeatures: u32 = 0,
};

pub const VkDrmFormatModifierPropertiesListEXT = extern struct {
    sType: u32 = VK_STRUCTURE_TYPE_DRM_FORMAT_MODIFIER_PROPERTIES_LIST_EXT,
    pNext: ?*anyopaque = null,
    drmFormatModifierCount: u32 = 0,
    pDrmFormatModifierProperties: ?[*]VkDrmFormatModifierPropertiesEXT = null,
};

pub const PFN_vkGetPhysicalDeviceFormatProperties2 = *const fn (
    physicalDevice: VkPhysicalDevice,
    format: VkFormat,
    pFormatProperties: *VkFormatProperties2,
) callconv(.c) void;

pub const VkPhysicalDeviceImageDrmFormatModifierInfoEXT = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_IMAGE_DRM_FORMAT_MODIFIER_INFO_EXT,
        pNext: ?*const anyopaque = null,
        drmFormatModifier: u64,
        sharingMode: u32,
        queueFamilyIndexCount: u32 = 0,
        pQueueFamilyIndices: ?*const u32 = null,
    };

    pub const VkPhysicalDeviceImageFormatInfo2 = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_IMAGE_FORMAT_INFO_2,
        pNext: ?*const anyopaque = null,
        format: VkFormat,
        imageType: u32,
        tiling: u32,
        usage: u32,
        flags: u32 = 0,
    };

    pub const VkExternalMemoryProperties = extern struct {
        externalMemoryFeatures: u32 = 0,
        exportFromImportedHandleTypes: u32 = 0,
        compatibleHandleTypes: u32 = 0,
    };

    pub const VkPhysicalDeviceExternalImageFormatInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_EXTERNAL_IMAGE_FORMAT_INFO,
        pNext: ?*const anyopaque = null,
        handleType: u32,
    };

    pub const VkExternalImageFormatProperties = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_EXTERNAL_IMAGE_FORMAT_PROPERTIES,
        pNext: ?*anyopaque = null,
        externalMemoryProperties: VkExternalMemoryProperties = .{},
    };

    pub const VkImageSubresource = extern struct {
        aspectMask: u32,
        mipLevel: u32 = 0,
        arrayLayer: u32 = 0,
    };

    pub const VkSubresourceLayout = extern struct {
        offset: u64 = 0,
        size: u64 = 0,
        rowPitch: u64 = 0,
        arrayPitch: u64 = 0,
        depthPitch: u64 = 0,
    };

    pub const VkAttachmentDescription = extern struct {
        flags: u32 = 0,
        format: VkFormat,
        samples: u32,
        loadOp: u32,
        storeOp: u32,
        stencilLoadOp: u32,
        stencilStoreOp: u32,
        initialLayout: u32,
        finalLayout: u32,
    };

    pub const VkAttachmentReference = extern struct {
        attachment: u32,
        layout: u32,
    };

    pub const VkSubpassDescription = extern struct {
        flags: u32 = 0,
        pipelineBindPoint: u32,
        inputAttachmentCount: u32 = 0,
        pInputAttachments: ?*const VkAttachmentReference = null,
        colorAttachmentCount: u32,
        pColorAttachments: [*]const VkAttachmentReference,
        pResolveAttachments: ?*const VkAttachmentReference = null,
        pDepthStencilAttachment: ?*const VkAttachmentReference = null,
        preserveAttachmentCount: u32 = 0,
        pPreserveAttachments: ?*const u32 = null,
    };

    pub const VkRenderPassCreateInfo = extern struct {
        sType: VkStructureType = 38, // VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        attachmentCount: u32,
        pAttachments: [*]const VkAttachmentDescription,
        subpassCount: u32,
        pSubpasses: [*]const VkSubpassDescription,
        dependencyCount: u32 = 0,
        pDependencies: ?*const anyopaque = null,
    };

    pub const VkFenceCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32,
    };

    pub const VkVertexInputBindingDescription = extern struct {
        binding: u32,
        stride: u32,
        inputRate: u32,
    };

    pub const VkVertexInputAttributeDescription = extern struct {
        location: u32,
        binding: u32,
        format: u32,
        offset: u32,
    };

    pub const VkPipelineLayoutCreateInfo = extern struct {
        sType: VkStructureType = 30, // VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        setLayoutCount: u32 = 0,
        pSetLayouts: ?*const anyopaque = null,
        pushConstantRangeCount: u32 = 0,
        pPushConstantRanges: ?*const anyopaque = null,
    };

    pub const VkPushConstantRange = extern struct {
        stageFlags: u32,
        offset: u32,
        size: u32,
    };

    pub const VkPipelineShaderStageCreateInfo = extern struct {
        sType: u32 = 18, // VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        stage: u32,
        module: VkShaderModule,
        pName: [*:0]const u8,
        pSpecializationInfo: ?*const anyopaque = null,
    };

    pub const VkPipelineVertexInputStateCreateInfo = extern struct {
        sType: u32 = 19, // VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        vertexBindingDescriptionCount: u32 = 0,
        pVertexBindingDescriptions: ?*const anyopaque = null,
        vertexAttributeDescriptionCount: u32 = 0,
        pVertexAttributeDescriptions: ?*const anyopaque = null,
    };

    pub const VkPipelineInputAssemblyStateCreateInfo = extern struct {
        sType: u32 = 20, // VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        topology: u32,
        primitiveRestartEnable: u32,
    };

    pub const VkPipelineViewportStateCreateInfo = extern struct {
        sType: u32 = 22, // VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        viewportCount: u32,
        pViewports: ?[*]const VkViewport,
        scissorCount: u32,
        pScissors: ?[*]const VkRect2D,
    };

    pub const VkPipelineRasterizationStateCreateInfo = extern struct {
        sType: u32 = 23, // VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        depthClampEnable: u32,
        rasterizerDiscardEnable: u32,
        polygonMode: u32,
        cullMode: u32,
        frontFace: u32,
        depthBiasEnable: u32,
        depthBiasConstantFactor: f32,
        depthBiasClamp: f32,
        depthBiasSlopeFactor: f32,
        lineWidth: f32,
    };

    pub const VkPipelineMultisampleStateCreateInfo = extern struct {
        sType: u32 = 24, // VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        rasterizationSamples: u32,
        sampleShadingEnable: u32,
        minSampleShading: f32,
        pSampleMask: ?*const u32 = null,
        alphaToCoverageEnable: u32,
        alphaToOneEnable: u32,
    };

    pub const VkPipelineColorBlendStateCreateInfo = extern struct {
        sType: u32 = 26, // VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        logicOpEnable: u32,
        logicOp: u32,
        attachmentCount: u32,
        pAttachments: ?[*]const VkPipelineColorBlendAttachmentState = null,
        blendConstants: [4]f32,
    };

    pub const VkPipelineDynamicStateCreateInfo = extern struct {
        sType: u32 = 27, // VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        dynamicStateCount: u32,
        pDynamicStates: [*]const u32,
    };

    pub const VkGraphicsPipelineCreateInfo = extern struct {
        sType: u32 = 28, // VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        stageCount: u32,
        pStages: [*]const VkPipelineShaderStageCreateInfo,
        pVertexInputState: *const VkPipelineVertexInputStateCreateInfo,
        pInputAssemblyState: *const VkPipelineInputAssemblyStateCreateInfo,
        pTessellationState: ?*const anyopaque = null,
        pViewportState: *const VkPipelineViewportStateCreateInfo,
        pRasterizationState: *const VkPipelineRasterizationStateCreateInfo,
        pMultisampleState: *const VkPipelineMultisampleStateCreateInfo,
        pDepthStencilState: ?*const anyopaque = null,
        pColorBlendState: *const VkPipelineColorBlendStateCreateInfo,
        pDynamicState: ?*const anyopaque = null,
        layout: VkPipelineLayout,
        renderPass: VkRenderPass,
        subpass: u32,
        basePipelineHandle: VkPipeline = null,
        basePipelineIndex: i32 = -1,
    };

    pub const VkCommandBufferAllocateInfo = extern struct {
        sType: VkStructureType = 40, // VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO
        pNext: ?*const anyopaque = null,
        commandPool: VkCommandPool,
        level: u32,
        commandBufferCount: u32,
    };

    pub const VkCommandBufferBeginInfo = extern struct {
        sType: VkStructureType = 42, // VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO
        pNext: ?*const anyopaque = null,
        flags: u32,
        pInheritanceInfo: ?*const anyopaque = null,
    };

    pub const VkClearColorValue = extern union { float32: [4]f32, int32: [4]i32, uint32: [4]u32 };
    pub const VkClearValue = extern union { color: VkClearColorValue, depthStencil: extern struct { depth: f32, stencil: u32 } };
    pub const VkClearAttachment = extern struct {
        aspectMask: u32,
        colorAttachment: u32,
        clearValue: VkClearValue,
    };
    pub const VkClearRect = extern struct {
        rect: VkRect2D,
        baseArrayLayer: u32,
        layerCount: u32,
    };

    pub const VkRenderPassBeginInfo = extern struct {
        sType: VkStructureType = 43, // VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO
        pNext: ?*const anyopaque = null,
        renderPass: VkRenderPass,
        framebuffer: ?*anyopaque,
        renderArea: VkRect2D,
        clearValueCount: u32,
        pClearValues: [*]const VkClearValue,
    };

    pub const VkSubmitInfo = extern struct {
        sType: VkStructureType = 4, // VK_STRUCTURE_TYPE_SUBMIT_INFO
        pNext: ?*const anyopaque = null,
        waitSemaphoreCount: u32 = 0,
        pWaitSemaphores: ?*const anyopaque = null,
        pWaitDstStageMask: ?*const u32 = null,
        commandBufferCount: u32,
        pCommandBuffers: [*]const VkCommandBuffer,
        signalSemaphoreCount: u32 = 0,
        pSignalSemaphores: ?*const anyopaque = null,
    };

    pub const VkCommandPoolCreateInfo = extern struct {
        sType: VkStructureType = 39, // VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        queueFamilyIndex: u32,
    };

    pub const VkImportMemoryFdInfoKHR = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMPORT_MEMORY_FD_INFO_KHR,
        pNext: ?*const anyopaque = null,
        handleType: u32,
        fd: i32,
    };

    pub const VkMemoryFdPropertiesKHR = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_MEMORY_FD_PROPERTIES_KHR,
        pNext: ?*const anyopaque = null,
        memoryTypeBits: u32,
    };

    pub const PFN_vkCreateAndroidSurfaceKHR = *const fn (VkInstance, *const VkAndroidSurfaceCreateInfoKHR, ?*const anyopaque, *VkSurfaceKHR) callconv(.c) VkResult;
    pub const PFN_vkGetMemoryFdKHR = *const fn (VkDevice, ?*const anyopaque, *i32) callconv(.c) VkResult;
    pub const PFN_vkImportMemoryFdKHR = *const fn (VkDevice, *const VkImportMemoryFdInfoKHR, *VkDeviceMemory) callconv(.c) VkResult;
    pub const PFN_vkGetMemoryFdPropertiesKHR = *const fn (VkDevice, u32, i32, *VkMemoryFdPropertiesKHR) callconv(.c) VkResult;

    pub extern "vulkan" fn vkCreateInstance(pCreateInfo: *const VkInstanceCreateInfo, pAllocator: ?*const anyopaque, pInstance: *VkInstance) callconv(.c) VkResult;
    pub extern "vulkan" fn vkEnumeratePhysicalDevices(instance: VkInstance, pPhysicalDeviceCount: *u32, pPhysicalDevices: ?[*]VkPhysicalDevice) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetPhysicalDeviceQueueFamilyProperties(physicalDevice: VkPhysicalDevice, pQueueFamilyPropertyCount: *u32, pQueueFamilyProperties: ?[*]VkQueueFamilyProperties) callconv(.c) void;
    pub extern "vulkan" fn vkCreateDevice(physicalDevice: VkPhysicalDevice, pCreateInfo: *const VkDeviceCreateInfo, pAllocator: ?*const anyopaque, pDevice: *VkDevice) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetDeviceQueue(device: VkDevice, queueFamilyIndex: u32, queueIndex: u32, pQueue: *VkQueue) callconv(.c) void;
    pub extern "vulkan" fn vkGetInstanceProcAddr(instance: VkInstance, pName: [*:0]const u8) callconv(.c) ?*anyopaque;
    pub extern "vulkan" fn vkGetDeviceProcAddr(device: VkDevice, pName: [*:0]const u8) callconv(.c) ?*anyopaque;
    pub extern "vulkan" fn vkCreateImage(device: VkDevice, pCreateInfo: *const VkImageCreateInfo, pAllocator: ?*const anyopaque, pImage: *VkImage) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetImageMemoryRequirements(device: VkDevice, image: VkImage, pMemoryRequirements: *VkMemoryRequirements) callconv(.c) void;
    pub extern "vulkan" fn vkGetPhysicalDeviceMemoryProperties(physicalDevice: VkPhysicalDevice, pMemoryProperties: *VkPhysicalDeviceMemoryProperties) callconv(.c) void;
    pub extern "vulkan" fn vkAllocateMemory(device: VkDevice, pAllocateInfo: *const VkMemoryAllocateInfo, pAllocator: ?*const anyopaque, pMemory: *VkDeviceMemory) callconv(.c) VkResult;
    pub extern "vulkan" fn vkBindImageMemory(device: VkDevice, image: VkImage, memory: VkDeviceMemory, memoryOffset: u64) callconv(.c) VkResult;
    pub extern "vulkan" fn vkQueuePresentKHR(queue: VkQueue, pPresentInfo: *const VkPresentInfoKHR) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyDevice(device: VkDevice, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkDestroyInstance(instance: VkInstance, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkDestroyImage(device: VkDevice, image: VkImage, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkDestroyFence(device: VkDevice, fence: VkFence, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkFreeMemory(device: VkDevice, memory: VkDeviceMemory, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkWaitForFences(device: VkDevice, fenceCount: u32, pFences: [*]const VkFence, waitAll: u32, timeout: u64) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCreateImageView(device: VkDevice, pCreateInfo: *const VkImageViewCreateInfo, pAllocator: ?*const anyopaque, pView: *VkImageView) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCreateRenderPass(device: VkDevice, pCreateInfo: *const VkRenderPassCreateInfo, pAllocator: ?*const anyopaque, pRenderPass: *VkRenderPass) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCreateFence(device: VkDevice, pCreateInfo: *const VkFenceCreateInfo, pAllocator: ?*const anyopaque, pFence: *VkFence) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCreatePipelineLayout(device: VkDevice, pCreateInfo: *const VkPipelineLayoutCreateInfo, pAllocator: ?*const anyopaque, pPipelineLayout: *VkPipelineLayout) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCreateGraphicsPipelines(device: VkDevice, pipelineCache: ?*anyopaque, createInfoCount: u32, pCreateInfos: [*]const VkGraphicsPipelineCreateInfo, pAllocator: ?*const anyopaque, pPipelines: *VkPipeline) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyPipeline(device: VkDevice, pipeline: VkPipeline, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkDestroyRenderPass(device: VkDevice, renderPass: VkRenderPass, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkDestroyImageView(device: VkDevice, imageView: VkImageView, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkDestroyPipelineLayout(device: VkDevice, pipelineLayout: VkPipelineLayout, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCmdBindPipeline(commandBuffer: VkCommandBuffer, pipelineBindPoint: u32, pipeline: VkPipeline) callconv(.c) void;
    pub extern "vulkan" fn vkAllocateCommandBuffers(device: VkDevice, pAllocateInfo: *const VkCommandBufferAllocateInfo, pCommandBuffers: *VkCommandBuffer) callconv(.c) VkResult;
    pub extern "vulkan" fn vkBeginCommandBuffer(commandBuffer: VkCommandBuffer, pBeginInfo: *const VkCommandBufferBeginInfo) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCmdBeginRenderPass(commandBuffer: VkCommandBuffer, pRenderPassBegin: *const VkRenderPassBeginInfo, contents: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdClearAttachments(commandBuffer: VkCommandBuffer, attachmentCount: u32, pAttachments: [*]const c.VkClearAttachment, rectCount: u32, pRects: [*]const c.VkClearRect) callconv(.c) void;
    pub extern "vulkan" fn vkCmdEndRenderPass(commandBuffer: VkCommandBuffer) callconv(.c) void;
    pub extern "vulkan" fn vkCmdClearColorImage(commandBuffer: VkCommandBuffer, image: VkImage, imageLayout: u32, pColor: *const VkClearColorValue, rangeCount: u32, pRanges: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkEndCommandBuffer(commandBuffer: VkCommandBuffer) callconv(.c) VkResult;
    pub extern "vulkan" fn vkQueueSubmit(queue: VkQueue, submitCount: u32, pSubmits: [*]const VkSubmitInfo, fence: VkFence) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCreateBuffer(device: VkDevice, pCreateInfo: *const VkBufferCreateInfo, pAllocator: ?*const anyopaque, pBuffer: *VkBuffer) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetBufferMemoryRequirements(device: VkDevice, buffer: VkBuffer, pMemoryRequirements: *VkMemoryRequirements) callconv(.c) void;
    pub extern "vulkan" fn vkBindBufferMemory(device: VkDevice, buffer: VkBuffer, memory: VkDeviceMemory, memoryOffset: u64) callconv(.c) VkResult;
    pub extern "vulkan" fn vkMapMemory(device: VkDevice, memory: VkDeviceMemory, offset: u64, size: u64, flags: u32, ppData: ?*?*anyopaque) callconv(.c) VkResult;
    pub extern "vulkan" fn vkUnmapMemory(device: VkDevice, memory: VkDeviceMemory) callconv(.c) void;
    pub extern "vulkan" fn vkFlushMappedMemoryRanges(device: VkDevice, memoryRangeCount: u32, pMemoryRanges: [*]const VkMappedMemoryRange) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyBuffer(device: VkDevice, buffer: VkBuffer, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCmdBindVertexBuffers(commandBuffer: VkCommandBuffer, firstBinding: u32, bindingCount: u32, pBuffers: [*]const VkBuffer, pOffsets: [*]const u64) callconv(.c) void;
    pub extern "vulkan" fn vkCmdDraw(commandBuffer: VkCommandBuffer, vertexCount: u32, instanceCount: u32, firstVertex: u32, firstInstance: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdBindIndexBuffer(commandBuffer: VkCommandBuffer, buffer: VkBuffer, offset: u64, indexType: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdDrawIndexed(commandBuffer: VkCommandBuffer, indexCount: u32, instanceCount: u32, firstIndex: u32, vertexOffset: i32, firstInstance: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdSetViewport(commandBuffer: VkCommandBuffer, firstViewport: u32, viewportCount: u32, pViewports: [*]const VkViewport) callconv(.c) void;
    pub extern "vulkan" fn vkCmdSetScissor(commandBuffer: VkCommandBuffer, firstScissor: u32, scissorCount: u32, pScissors: [*]const VkRect2D) callconv(.c) void;
    pub extern "vulkan" fn vkCmdCopyBuffer(commandBuffer: VkCommandBuffer, srcBuffer: VkBuffer, dstBuffer: VkBuffer, regionCount: u32, pRegions: [*]const VkBufferCopy) callconv(.c) void;
    pub extern "vulkan" fn vkCmdPipelineBarrier(commandBuffer: VkCommandBuffer, srcStageMask: u32, dstStageMask: u32, dependencyFlags: u32, memoryBarrierCount: u32, pMemoryBarriers: ?[*]const VkMemoryBarrier, bufferMemoryBarrierCount: u32, pBufferMemoryBarriers: ?[*]const VkBufferMemoryBarrier, imageMemoryBarrierCount: u32, pImageMemoryBarriers: ?[*]const VkImageMemoryBarrier) callconv(.c) void;

    pub const VkMemoryBarrier = extern struct {
        sType: VkStructureType = 46,
        pNext: ?*const anyopaque = null,
        srcAccessMask: u32,
        dstAccessMask: u32,
    };

    pub const VkBufferMemoryBarrier = extern struct {
        sType: VkStructureType = 44,
        pNext: ?*const anyopaque = null,
        srcAccessMask: u32,
        dstAccessMask: u32,
        srcQueueFamilyIndex: u32 = 4294967295,
        dstQueueFamilyIndex: u32 = 4294967295,
        buffer: VkBuffer,
        offset: u64 = 0,
        size: u64 = 0,
    };
    pub extern "vulkan" fn vkCmdCopyBufferToImage(commandBuffer: VkCommandBuffer, srcBuffer: VkBuffer, dstImage: VkImage, dstImageLayout: u32, regionCount: u32, pRegions: [*]const VkBufferImageCopy) callconv(.c) void;
    pub extern "vulkan" fn vkCmdCopyImageToBuffer(commandBuffer: VkCommandBuffer, srcImage: VkImage, srcImageLayout: u32, dstBuffer: VkBuffer, regionCount: u32, pRegions: [*]const VkBufferImageCopy) callconv(.c) void;
    pub extern "vulkan" fn vkCmdCopyImage(commandBuffer: VkCommandBuffer, srcImage: VkImage, srcImageLayout: u32, dstImage: VkImage, dstImageLayout: u32, regionCount: u32, pRegions: [*]const VkImageCopy) callconv(.c) void;
    pub extern "vulkan" fn vkCmdBlitImage(commandBuffer: VkCommandBuffer, srcImage: VkImage, srcImageLayout: u32, dstImage: VkImage, dstImageLayout: u32, regionCount: u32, pRegions: [*]const VkImageBlit, filter: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCreateFramebuffer(device: VkDevice, pCreateInfo: *const VkFramebufferCreateInfo, pAllocator: ?*const anyopaque, pFramebuffer: *VkFramebuffer) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyFramebuffer(device: VkDevice, framebuffer: VkFramebuffer, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkResetFences(device: VkDevice, fenceCount: u32, pFences: [*]const VkFence) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetFenceStatus(device: VkDevice, fence: VkFence) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetImageSubresourceLayout(device: VkDevice, image: VkImage, pSubresource: *const VkImageSubresource, pLayout: *VkSubresourceLayout) callconv(.c) void;
    pub const PFN_vkGetImageSubresourceLayout = *const fn (device: VkDevice, image: VkImage, pSubresource: *const VkImageSubresource, pLayout: *VkSubresourceLayout) callconv(.c) void;
    pub const PFN_vkGetImageDrmFormatModifierPropertiesEXT = *const fn (device: VkDevice, image: VkImage, pProperties: *VkImageDrmFormatModifierPropertiesEXT) callconv(.c) VkResult;
    pub const PFN_vkGetPhysicalDeviceExternalImageFormatPropertiesKHR = *const fn (physicalDevice: VkPhysicalDevice, pImageFormatInfo: *const VkPhysicalDeviceImageFormatInfo2, pExternalImageFormatInfo: *const VkPhysicalDeviceExternalImageFormatInfo, pExternalImageFormatProperties: *VkExternalImageFormatProperties) callconv(.c) VkResult;

    pub const VkShaderModuleCreateInfo = extern struct {
        sType: VkStructureType = 16, // VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        codeSize: usize,
        pCode: [*]const u32,
    };
    pub extern "vulkan" fn vkCreateShaderModule(device: VkDevice, pCreateInfo: *const VkShaderModuleCreateInfo, pAllocator: ?*const anyopaque, pShaderModule: *VkShaderModule) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyShaderModule(device: VkDevice, shaderModule: VkShaderModule, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCreateCommandPool(device: VkDevice, pCreateInfo: *const VkCommandPoolCreateInfo, pAllocator: ?*const anyopaque, pCommandPool: *VkCommandPool) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyCommandPool(device: VkDevice, commandPool: VkCommandPool, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkResetCommandPool(device: VkDevice, commandPool: VkCommandPool, flags: u32) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCreateDescriptorSetLayout(device: VkDevice, pCreateInfo: *const VkDescriptorSetLayoutCreateInfo, pAllocator: ?*const anyopaque, pSetLayout: *VkDescriptorSetLayout) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyDescriptorSetLayout(device: VkDevice, descriptorSetLayout: VkDescriptorSetLayout, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCreateDescriptorPool(device: VkDevice, pCreateInfo: *const VkDescriptorPoolCreateInfo, pAllocator: ?*const anyopaque, pDescriptorPool: *VkDescriptorPool) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyDescriptorPool(device: VkDevice, descriptorPool: VkDescriptorPool, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkAllocateDescriptorSets(device: VkDevice, pAllocateInfo: *const VkDescriptorSetAllocateInfo, pDescriptorSets: *VkDescriptorSet) callconv(.c) VkResult;
    pub extern "vulkan" fn vkFreeDescriptorSets(device: VkDevice, descriptorPool: VkDescriptorPool, descriptorSetCount: u32, pDescriptorSets: [*]const VkDescriptorSet) callconv(.c) VkResult;
    pub extern "vulkan" fn vkUpdateDescriptorSets(device: VkDevice, descriptorWriteCount: u32, pDescriptorWrites: [*]const VkWriteDescriptorSet, descriptorCopyCount: u32, pDescriptorCopies: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCmdBindDescriptorSets(commandBuffer: VkCommandBuffer, pipelineBindPoint: u32, layout: VkPipelineLayout, firstSet: u32, descriptorSetCount: u32, pDescriptorSets: [*]const VkDescriptorSet, dynamicOffsetCount: u32, pDynamicOffsets: ?[*]const u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdPushConstants(commandBuffer: VkCommandBuffer, layout: VkPipelineLayout, stageFlags: u32, offset: u32, size: u32, pValues: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCreateSampler(device: VkDevice, pCreateInfo: *const VkSamplerCreateInfo, pAllocator: ?*const anyopaque, pSampler: *VkSampler) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroySampler(device: VkDevice, sampler: VkSampler, pAllocator: ?*const anyopaque) callconv(.c) void;

    pub const VK_SHADER_STAGE_VERTEX_BIT = 1;
    pub const VK_SHADER_STAGE_FRAGMENT_BIT = 16;
    pub const VK_INDEX_TYPE_UINT16: u32 = 0;
    pub const VK_INDEX_TYPE_UINT32: u32 = 1;
    pub const VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST = 3;
    pub const VK_POLYGON_MODE_FILL = 0;
    pub const VK_CULL_MODE_NONE = 0;
    pub const VK_FRONT_FACE_CLOCKWISE = 1;
    pub const VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU = 2;
    pub const VK_QUEUE_GRAPHICS_BIT = 1;
    pub const VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT = 1;
    pub const VK_EXTERNAL_MEMORY_HANDLE_TYPE_OPAQUE_FD_BIT: u32 = 1;
    pub const VK_IMAGE_TYPE_2D = 1;
    pub const VK_IMAGE_VIEW_TYPE_2D = 1;
    pub const VK_FORMAT_R8_UNORM = 9;
    pub const VK_FORMAT_R8G8B8A8_UNORM = 37;
    pub const VK_IMAGE_TILING_OPTIMAL = 0;
    pub const VK_IMAGE_LAYOUT_UNDEFINED = 0;
    pub const VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL = 6;
    pub const VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL = 7;
    pub const VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL = 5;
    pub const VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT = 16;
    pub const VK_IMAGE_USAGE_TRANSFER_SRC_BIT = 1;
    pub const VK_IMAGE_USAGE_TRANSFER_DST_BIT = 2;
    pub const VK_IMAGE_USAGE_SAMPLED_BIT = 1 << 2;
    pub const VK_IMAGE_ASPECT_COLOR_BIT = 1;
    pub const VK_IMAGE_ASPECT_PLANE_0_BIT = 0x00000010;
    pub const VK_IMAGE_ASPECT_PLANE_1_BIT = 0x00000020;
    pub const VK_IMAGE_ASPECT_PLANE_2_BIT = 0x00000040;
    pub const VK_IMAGE_ASPECT_MEMORY_PLANE_0_BIT_EXT: u32 = 0x00000080;
    pub const VK_IMAGE_ASPECT_MEMORY_PLANE_1_BIT_EXT: u32 = 0x00000100;
    pub const VK_IMAGE_ASPECT_MEMORY_PLANE_2_BIT_EXT: u32 = 0x00000200;
    pub const VK_IMAGE_ASPECT_MEMORY_PLANE_3_BIT_EXT: u32 = 0x00000400;

    pub const VK_FORMAT_B8G8R8A8_UNORM = 44;
    pub const VK_FORMAT_UNDEFINED: u32 = 0;
    pub const VK_COLOR_SPACE_SRGB_NONLINEAR_KHR = 0;
    pub const VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR: u32 = 1;
    pub const VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR: u32 = 2;
    pub const VK_COMPOSITE_ALPHA_POST_MULTIPLIED_BIT_KHR: u32 = 4;
    pub const VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR: u32 = 8;
    pub const VK_FILTER_NEAREST: u32 = 0;
    pub const VK_EXTERNAL_MEMORY_FEATURE_EXPORTABLE_BIT: u32 = 1;
    pub const VK_EXTERNAL_MEMORY_FEATURE_IMPORTABLE_BIT: u32 = 2;
    pub const VK_EXTERNAL_MEMORY_FEATURE_DEDICATED_ONLY_BIT: u32 = 4;
    pub const DRM_FORMAT_XRGB8888: u32 = 0x34325258;
    pub const DRM_FORMAT_XBGR8888: u32 = 0x34324258;
    pub const VK_PRESENT_MODE_FIFO_KHR = 2;
    pub const VK_PRESENT_MODE_IMMEDIATE_KHR = 0;
    pub const VK_PRESENT_MODE_MAILBOX_KHR = 1;
    pub const VK_PRESENT_MODE_FIFO_RELAXED_KHR = 3;

    pub const VkExtent2D = extern struct {
        width: u32,
        height: u32,
    };

    pub const VkSurfaceCapabilitiesKHR = extern struct {
        minImageCount: u32,
        maxImageCount: u32,
        currentExtent: VkExtent2D,
        minImageExtent: VkExtent2D,
        maxImageExtent: VkExtent2D,
        maxImageArrayLayers: u32,
        supportedTransforms: u32,
        currentTransform: u32,
        supportedCompositeAlpha: u32,
        supportedUsageFlags: u32,
    };

    pub const VkSurfaceFormatKHR = extern struct {
        format: VkFormat,
        colorSpace: u32,
    };

    pub const VkSwapchainCreateInfoKHR = extern struct {
        sType: VkStructureType = 1000001000, // VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        surface: VkSurfaceKHR,
        minImageCount: u32,
        imageFormat: VkFormat,
        imageColorSpace: u32,
        imageExtent: VkExtent2D,
        imageArrayLayers: u32,
        imageUsage: u32,
        imageSharingMode: u32,
        queueFamilyIndexCount: u32 = 0,
        pQueueFamilyIndices: ?[*]const u32 = null,
        preTransform: u32,
        compositeAlpha: u32,
        presentMode: u32,
        clipped: u32 = 1, // VK_TRUE
        oldSwapchain: VkSwapchainKHR = null,
    };

    pub extern "vulkan" fn vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physicalDevice: VkPhysicalDevice, surface: VkSurfaceKHR, pSurfaceCapabilities: *VkSurfaceCapabilitiesKHR) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetPhysicalDeviceSurfaceFormatsKHR(physicalDevice: VkPhysicalDevice, surface: VkSurfaceKHR, pSurfaceFormatCount: *u32, pSurfaceFormats: ?[*]VkSurfaceFormatKHR) callconv(.c) VkResult;
    pub extern "vulkan" fn vkGetPhysicalDeviceSurfacePresentModesKHR(physicalDevice: VkPhysicalDevice, surface: VkSurfaceKHR, pPresentModeCount: *u32, pPresentModes: ?[*]u32) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroySurfaceKHR(instance: VkInstance, surface: VkSurfaceKHR, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCreateSwapchainKHR(device: VkDevice, pCreateInfo: *const VkSwapchainCreateInfoKHR, pAllocator: ?*const anyopaque, pSwapchain: *VkSwapchainKHR) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroySwapchainKHR(device: VkDevice, swapchain: VkSwapchainKHR, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkGetSwapchainImagesKHR(device: VkDevice, swapchain: VkSwapchainKHR, pSwapchainImageCount: *u32, pSwapchainImages: ?[*]VkImage) callconv(.c) VkResult;
    pub extern "vulkan" fn vkAcquireNextImageKHR(device: VkDevice, swapchain: VkSwapchainKHR, timeout: u64, semaphore: VkFence, fence: VkFence, pImageIndex: *u32) callconv(.c) VkResult;

    pub const VK_ACCESS_TRANSFER_READ_BIT = 2048; // 0x800 (8192 was VK_ACCESS_HOST_READ_BIT)
    pub const VK_ACCESS_TRANSFER_WRITE_BIT = 4096;
    pub const VK_ACCESS_SHADER_READ_BIT = 32;
    pub const VK_PIPELINE_STAGE_TRANSFER_BIT = 4096;
    pub const VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT = 128;
    pub const VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT = 1;
    pub const VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT = 0x2000;
    pub const VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT = 1024;

    pub const VkBufferImageCopy = extern struct {
        bufferOffset: u64 = 0,
        bufferRowLength: u32 = 0,
        bufferImageHeight: u32 = 0,
        imageSubresource: VkImageSubresourceLayers,
        imageOffset: extern struct { x: i32 = 0, y: i32 = 0, z: i32 = 0 } = .{ .x = 0, .y = 0, .z = 0 },
        imageExtent: extern struct { width: u32, height: u32, depth: u32 } = .{ .width = 0, .height = 0, .depth = 0 },
    };

    pub const VkImageCopy = extern struct {
        srcSubresource: VkImageSubresourceLayers,
        srcOffset: extern struct { x: i32 = 0, y: i32 = 0, z: i32 = 0 },
        dstSubresource: VkImageSubresourceLayers,
        dstOffset: extern struct { x: i32 = 0, y: i32 = 0, z: i32 = 0 },
        extent: extern struct { width: u32, height: u32, depth: u32 },
    };

    pub const VkImageSubresourceLayers = extern struct {
        aspectMask: u32,
        mipLevel: u32 = 0,
        baseArrayLayer: u32 = 0,
        layerCount: u32 = 1,
    };

    pub const VkImageBlit = extern struct {
        srcSubresource: VkImageSubresourceLayers,
        srcOffsets: [2]extern struct { x: i32 = 0, y: i32 = 0, z: i32 = 0 },
        dstSubresource: VkImageSubresourceLayers,
        dstOffsets: [2]extern struct { x: i32 = 0, y: i32 = 0, z: i32 = 0 },
    };

    pub const VkImageMemoryBarrier = extern struct {
        sType: VkStructureType = 45, // VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER
        pNext: ?*const anyopaque = null,
        srcAccessMask: u32,
        dstAccessMask: u32,
        oldLayout: u32,
        newLayout: u32,
        srcQueueFamilyIndex: u32 = 4294967295, // VK_QUEUE_FAMILY_IGNORED
        dstQueueFamilyIndex: u32 = 4294967295, // VK_QUEUE_FAMILY_IGNORED
        image: VkImage,
        subresourceRange: VkImageSubresourceRange,
    };

    pub const VkImageSubresourceRange = extern struct {
        aspectMask: u32,
        baseMipLevel: u32 = 0,
        levelCount: u32 = 1,
        baseArrayLayer: u32 = 0,
        layerCount: u32 = 1,
    };

    pub const VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER = 1;

    pub const VkDescriptorSetLayoutBinding = extern struct {
        binding: u32,
        descriptorType: u32,
        descriptorCount: u32,
        stageFlags: u32,
        pImmutableSamplers: ?[*]const VkSampler = null,
    };

    pub const VkDescriptorSetLayoutCreateInfo = extern struct {
        sType: VkStructureType = 32,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        bindingCount: u32,
        pBindings: [*]const VkDescriptorSetLayoutBinding,
    };

    pub const VkDescriptorPoolSize = extern struct {
        type: u32,
        descriptorCount: u32,
    };

    pub const VkDescriptorPoolCreateInfo = extern struct {
        sType: VkStructureType = 33,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        maxSets: u32,
        poolSizeCount: u32,
        pPoolSizes: [*]const VkDescriptorPoolSize,
    };

    pub const VkDescriptorSetAllocateInfo = extern struct {
        sType: VkStructureType = 34,
        pNext: ?*const anyopaque = null,
        descriptorPool: VkDescriptorPool,
        descriptorSetCount: u32,
        pSetLayouts: [*]const VkDescriptorSetLayout,
    };

    pub const VkDescriptorImageInfo = extern struct {
        sampler: VkSampler,
        imageView: VkImageView,
        imageLayout: u32,
    };

    pub const VkWriteDescriptorSet = extern struct {
        sType: VkStructureType = 35,
        pNext: ?*const anyopaque = null,
        dstSet: VkDescriptorSet,
        dstBinding: u32,
        dstArrayElement: u32,
        descriptorCount: u32,
        descriptorType: u32,
        pImageInfo: ?[*]const VkDescriptorImageInfo = null,
        pBufferInfo: ?*const anyopaque = null,
        pTexelBufferView: ?*const anyopaque = null,
    };

    pub const VkSamplerCreateInfo = extern struct {
        sType: VkStructureType = 31,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        magFilter: u32,
        minFilter: u32,
        mipmapMode: u32,
        addressModeU: u32,
        addressModeV: u32,
        addressModeW: u32,
        mipLodBias: f32,
        anisotropyEnable: u32,
        maxAnisotropy: f32,
        compareEnable: u32,
        compareOp: u32,
        minLod: f32,
        maxLod: f32,
        borderColor: u32,
        unnormalizedCoordinates: u32,
    };
    pub const VK_ATTACHMENT_LOAD_OP_CLEAR = 1;
    pub const VK_ATTACHMENT_STORE_OP_STORE = 0;
    pub const VK_ATTACHMENT_LOAD_OP_DONT_CARE = 2;
    pub const VK_ATTACHMENT_STORE_OP_DONT_CARE = 1;
    pub const VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL = 2;
    pub const VK_IMAGE_LAYOUT_PRESENT_SRC_KHR = 1000001002;
    pub const VK_IMAGE_LAYOUT_GENERAL = 1;
    pub const VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE = 2;
    pub const VK_DESCRIPTOR_TYPE_SAMPLER = 3;
    pub const VK_QUEUE_FAMILY_IGNORED = 4294967295;
    pub const VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO = 32;
    pub const VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO = 34;
    pub const VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET = 35;
    pub const VK_SHARING_MODE_EXCLUSIVE = 0;
    pub const VK_SAMPLE_COUNT_1_BIT = 1;
    pub const VK_SAMPLE_COUNT_2_BIT = 2;
    pub const VK_SAMPLE_COUNT_4_BIT = 4;
    pub const VK_SAMPLE_COUNT_8_BIT = 8;
    pub const VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT = 0x20;
    pub const VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT = 0x40;
    pub const VK_IMAGE_ASPECT_DEPTH_BIT = 0x2;
    pub const VK_FORMAT_D32_SFLOAT = 126;
    pub const VK_FORMAT_D24_UNORM_S8_UINT = 129;
    pub const VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT = 0x10;
    pub const VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL = 3;
    pub const VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES2 = 1000059001;
    pub const VK_PIPELINE_BIND_POINT_GRAPHICS = 0;
    pub const VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO = 12;
    pub const VK_STRUCTURE_TYPE_MAPPED_MEMORY_RANGE = 6;
    pub const VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO = 38;
    pub const VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO = 39;
    pub const VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO = 40;
    pub const VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO = 43;
    pub const VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO = 37;
    pub const VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO = 31;
    pub const VK_DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET_BIT: u32 = 0x1;
    pub const VK_FORMAT_R32G32B32A32_SFLOAT = 109;
    pub const VK_STRUCTURE_TYPE_MEMORY_GET_FD_INFO_KHR = 1000074002;
    pub const VK_COMMAND_BUFFER_LEVEL_PRIMARY = 0;
    pub const VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO = 42;
    pub const VK_BUFFER_USAGE_TRANSFER_SRC_BIT = 1 << 0;
    pub const VK_BUFFER_USAGE_TRANSFER_DST_BIT = 1 << 1;
    pub const VK_BUFFER_USAGE_VERTEX_BUFFER_BIT = 1 << 7;
    pub const VK_BUFFER_USAGE_INDEX_BUFFER_BIT = 1 << 6;
    pub const VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT = 1 << 4;
    pub const VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT = 1 << 0;
    pub const VK_MEMORY_PROPERTY_HOST_COHERENT_BIT = 1 << 1;
    pub const VK_SUBPASS_CONTENTS_INLINE = 0;
    pub const VK_BUFFER_USAGE_SHADER_DEVICE_ADDRESS_BIT = 1 << 17;
    pub const VK_FORMAT_R32G32_SFLOAT = 103;
    pub const VK_VERTEX_INPUT_RATE_VERTEX = 0;
    pub const VK_VERTEX_INPUT_RATE_INSTANCE = 1;

    pub const VkSamplerYcbcrConversion = ?*anyopaque;

    pub const VkComponentMapping = extern struct {
        r: u32,
        g: u32,
        b: u32,
        a: u32,
    };

    pub const VkSamplerYcbcrConversionCreateInfo = extern struct {
        sType: VkStructureType,
        pNext: ?*const anyopaque,
        format: VkFormat,
        ycbcrModel: u32,
        ycbcrRange: u32,
        components: VkComponentMapping,
        xChromaOffset: u32,
        yChromaOffset: u32,
        chromaFilter: u32,
        forceExplicitReconstruction: u32,
    };

    pub const VkSamplerYcbcrConversionInfo = extern struct {
        sType: VkStructureType,
        pNext: ?*const anyopaque,
        conversion: VkSamplerYcbcrConversion,
    };

    pub const PFN_vkCreateSamplerYcbcrConversion = *const fn (VkDevice, *const VkSamplerYcbcrConversionCreateInfo, ?*const anyopaque, *VkSamplerYcbcrConversion) callconv(.c) VkResult;
    pub const PFN_vkDestroySamplerYcbcrConversion = *const fn (VkDevice, VkSamplerYcbcrConversion, ?*const anyopaque) callconv(.c) void;

    pub const VK_FORMAT_G8B8_R8_3PLANE_420_UNORM = 1000156002;
    pub const VK_FORMAT_G8_B8R8_2PLANE_420_UNORM = 1000156003;
    pub const VK_FORMAT_G10X6_B10X6R10X6_2PLANE_420_UNORM_3PACK16 = 1000156013;
    pub const VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_CREATE_INFO = 1000156000;
    pub const VK_STRUCTURE_TYPE_SAMPLER_YCBCR_CONVERSION_INFO = 1000156001;
    pub const VK_STRUCTURE_TYPE_IMAGE_PLANE_MEMORY_REQUIREMENTS_INFO = 1000156003;
    pub const VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_SAMPLER_YCBCR_CONVERSION_FEATURES = 1000156004;
    pub const VK_STRUCTURE_TYPE_IMAGE_MEMORY_REQUIREMENTS_INFO_2 = 1000146001;
    pub const VK_STRUCTURE_TYPE_MEMORY_REQUIREMENTS_2 = 1000146003;
    pub const VK_STRUCTURE_TYPE_BIND_IMAGE_MEMORY_INFO = 1000157000;
    pub const VK_STRUCTURE_TYPE_BIND_IMAGE_PLANE_MEMORY_INFO = 1000157002;
    pub const VK_IMAGE_CREATE_DISJOINT_BIT: u32 = 0x00000200;
    pub const VK_SAMPLER_YCBCR_MODEL_CONVERSION_YCBCR_709 = 2;
    pub const VK_SAMPLER_YCBCR_MODEL_CONVERSION_YCBCR_601 = 3;
    pub const VK_SAMPLER_YCBCR_MODEL_CONVERSION_YCBCR_2020 = 4;
    pub const VK_SAMPLER_YCBCR_RANGE_ITU_FULL = 0;
    pub const VK_SAMPLER_YCBCR_RANGE_ITU_NARROW = 1;

    pub const VkPhysicalDeviceSamplerYcbcrConversionFeatures = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_SAMPLER_YCBCR_CONVERSION_FEATURES,
        pNext: ?*anyopaque = null,
        samplerYcbcrConversion: u32 = 0,
    };

    pub const VkImagePlaneMemoryRequirementsInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMAGE_PLANE_MEMORY_REQUIREMENTS_INFO,
        pNext: ?*const anyopaque = null,
        planeAspect: u32,
    };

    pub const VkImageMemoryRequirementsInfo2 = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_REQUIREMENTS_INFO_2,
        pNext: ?*const anyopaque = null,
        image: VkImage,
    };

    pub const VkMemoryRequirements2 = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_MEMORY_REQUIREMENTS_2,
        pNext: ?*anyopaque = null,
        memoryRequirements: VkMemoryRequirements = undefined,
    };

    pub const VkBindImagePlaneMemoryInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_BIND_IMAGE_PLANE_MEMORY_INFO,
        pNext: ?*const anyopaque = null,
        planeAspect: u32,
    };

    pub const VkBindImageMemoryInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_BIND_IMAGE_MEMORY_INFO,
        pNext: ?*const anyopaque = null,
        image: VkImage,
        memory: VkDeviceMemory,
        memoryOffset: u64 = 0,
    };

    pub const PFN_vkGetImageMemoryRequirements2 = *const fn (VkDevice, *const VkImageMemoryRequirementsInfo2, *VkMemoryRequirements2) callconv(.c) void;
    pub const PFN_vkBindImageMemory2 = *const fn (VkDevice, u32, [*]const VkBindImageMemoryInfo) callconv(.c) VkResult;
    pub const VK_COMPONENT_SWIZZLE_IDENTITY = 0;
    pub const VK_COMPONENT_SWIZZLE_ONE = 2;
    pub const VK_COMPONENT_SWIZZLE_R = 3;
    pub const VK_CHROMA_LOCATION_COSITED_EVEN = 0;

    pub const VkFramebuffer = ?*anyopaque;
    pub const VkFramebufferCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        renderPass: VkRenderPass,
        attachmentCount: u32,
        pAttachments: [*]const VkImageView,
        width: u32,
        height: u32,
        layers: u32,
    };

    pub const VkBufferCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        size: u64,
        usage: VkBufferUsageFlags,
        sharingMode: u32,
        queueFamilyIndexCount: u32 = 0,
        pQueueFamilyIndices: ?*const u32 = null,
    };

    pub const VkMappedMemoryRange = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_MAPPED_MEMORY_RANGE,
        pNext: ?*const anyopaque = null,
        memory: VkDeviceMemory,
        offset: u64,
        size: u64,
    };

    pub const VkBufferCopy = extern struct {
        srcOffset: u64,
        dstOffset: u64,
        size: u64,
    };

    pub const VK_SHADER_STAGE_COMPUTE_BIT = 0x20;
    pub const VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER = 6;
    pub const VK_DESCRIPTOR_TYPE_STORAGE_BUFFER = 7;
    pub const VK_DESCRIPTOR_TYPE_STORAGE_IMAGE = 3;
    pub const VK_BUFFER_USAGE_STORAGE_BUFFER_BIT = 1 << 5;
    pub const VK_PIPELINE_BIND_POINT_COMPUTE = 1;
    pub const VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO = 29;
    pub const VK_ACCESS_SHADER_WRITE_BIT = 0x40;
    pub const VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT = 0x800;

    pub const VkComputePipelineCreateInfo = extern struct {
        sType: VkStructureType = 29,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        stage: VkPipelineShaderStageCreateInfo,
        layout: VkPipelineLayout,
        basePipelineHandle: VkPipeline = null,
        basePipelineIndex: i32 = -1,
    };

    pub const VkDescriptorBufferInfo = extern struct {
        buffer: VkBuffer,
        offset: u64 = 0,
        range: u64,
    };

    pub extern "vulkan" fn vkCreateComputePipelines(
        device: VkDevice,
        pipelineCache: VkPipeline,
        createInfoCount: u32,
        pCreateInfos: [*]const VkComputePipelineCreateInfo,
        pAllocator: ?*const anyopaque,
        pPipelines: [*]VkPipeline,
    ) callconv(.c) VkResult;

    pub extern "vulkan" fn vkCmdDispatch(
        commandBuffer: VkCommandBuffer,
        groupCountX: u32,
        groupCountY: u32,
        groupCountZ: u32,
    ) callconv(.c) void;

    pub const VK_QUERY_TYPE_TIMESTAMP = 0;
    pub const VK_PIPELINE_STAGE_TIMESTAMP_BIT = 0x10000;
    pub const VK_QUERY_RESULT_64_BIT = 0x1;
    pub const VK_QUERY_RESULT_WAIT_BIT = 0x2;
    pub const VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO = 11;

    pub const VkQueryPool = ?*anyopaque;

    pub const VkQueryPoolCreateInfo = extern struct {
        sType: VkStructureType = VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        queryType: u32,
        queryCount: u32,
        pipelineStatistics: u32 = 0,
    };

    pub extern "vulkan" fn vkCreateQueryPool(device: VkDevice, pCreateInfo: *const VkQueryPoolCreateInfo, pAllocator: ?*const anyopaque, pQueryPool: *VkQueryPool) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDestroyQueryPool(device: VkDevice, queryPool: VkQueryPool, pAllocator: ?*const anyopaque) callconv(.c) void;
    pub extern "vulkan" fn vkCmdResetQueryPool(commandBuffer: VkCommandBuffer, queryPool: VkQueryPool, firstQuery: u32, queryCount: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdWriteTimestamp(commandBuffer: VkCommandBuffer, pipelineStage: u32, queryPool: VkQueryPool, query: u32) callconv(.c) void;
    pub extern "vulkan" fn vkGetQueryPoolResults(device: VkDevice, queryPool: VkQueryPool, firstQuery: u32, queryCount: u32, dataSize: usize, pData: ?*anyopaque, stride: u32, flags: u32) callconv(.c) VkResult;
    pub extern "vulkan" fn vkCmdCopyQueryPoolResults(commandBuffer: VkCommandBuffer, queryPool: VkQueryPool, firstQuery: u32, queryCount: u32, dstBuffer: VkBuffer, dstOffset: u64, stride: u32, flags: u32) callconv(.c) void;
    pub extern "vulkan" fn vkQueueWaitIdle(queue: VkQueue) callconv(.c) VkResult;
    pub extern "vulkan" fn vkDeviceWaitIdle(device: VkDevice) callconv(.c) VkResult;

    pub const VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT = 0x100;
    pub const VK_STENCIL_OP_KEEP = 0;
    pub const VK_STENCIL_OP_ZERO = 1;
    pub const VK_STENCIL_OP_REPLACE = 2;
    pub const VK_STENCIL_OP_INCREMENT_AND_CLAMP = 3;
    pub const VK_STENCIL_OP_DECREMENT_AND_CLAMP = 4;
    pub const VK_STENCIL_OP_INVERT = 5;
    pub const VK_STENCIL_OP_INCREMENT_AND_WRAP = 6;
    pub const VK_STENCIL_OP_DECREMENT_AND_WRAP = 7;
    pub const VK_COMPARE_OP_NEVER = 0;
    pub const VK_COMPARE_OP_LESS = 1;
    pub const VK_COMPARE_OP_EQUAL = 2;
    pub const VK_COMPARE_OP_LESS_OR_EQUAL = 3;
    pub const VK_COMPARE_OP_GREATER = 4;
    pub const VK_COMPARE_OP_NOT_EQUAL = 5;
    pub const VK_COMPARE_OP_GREATER_OR_EQUAL = 6;
    pub const VK_COMPARE_OP_ALWAYS = 7;
    pub const VK_IMAGE_ASPECT_STENCIL_BIT = 0x4;
    pub const VK_FORMAT_D32_SFLOAT_S8_UINT = 130;
    pub const VK_DYNAMIC_STATE_VIEWPORT = 0;
    pub const VK_DYNAMIC_STATE_SCISSOR = 1;
    pub const VK_DYNAMIC_STATE_STENCIL_COMPARE_MASK = 6;
    pub const VK_DYNAMIC_STATE_STENCIL_WRITE_MASK = 7;
    pub const VK_DYNAMIC_STATE_STENCIL_REFERENCE = 8;
    pub const VK_STENCIL_FACE_FRONT_AND_BACK = 0x3;
    pub const VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO = 25;

    pub const VkStencilOpState = extern struct {
        failOp: u32,
        passOp: u32,
        depthFailOp: u32,
        compareOp: u32,
        compareMask: u32,
        writeMask: u32,
        reference: u32,
    };

    pub const VkPipelineDepthStencilStateCreateInfo = extern struct {
        sType: VkStructureType = 25,
        pNext: ?*const anyopaque = null,
        flags: u32 = 0,
        depthTestEnable: u32,
        depthWriteEnable: u32,
        depthCompareOp: u32,
        depthBoundsTestEnable: u32,
        stencilTestEnable: u32,
        front: VkStencilOpState,
        back: VkStencilOpState,
        minDepthBounds: f32,
        maxDepthBounds: f32,
    };

    pub extern "vulkan" fn vkCmdSetStencilCompareMask(commandBuffer: VkCommandBuffer, faceMask: u32, compareMask: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdSetStencilWriteMask(commandBuffer: VkCommandBuffer, faceMask: u32, writeMask: u32) callconv(.c) void;
    pub extern "vulkan" fn vkCmdSetStencilReference(commandBuffer: VkCommandBuffer, faceMask: u32, reference: u32) callconv(.c) void;
};

pub const VK_STENCIL_FACE_FRONT_AND_BACK = c.VK_STENCIL_FACE_FRONT_AND_BACK;

pub const VertexBinding = extern struct {
    binding: u32,
    stride: u32,
    input_rate: u32,
};

pub const VertexAttribute = extern struct {
    location: u32,
    binding: u32,
    format: u32,
    offset: u32,
};

pub const ExternalSurfaceKind = enum(u32) {
    none = 0,
    linux_dmabuf = 1,
    macos_iosurface = 2,
    windows_handle = 3,
};

pub const ExternalSurfaceHandle = extern union {
    fd: i32,
    iosurface_id: u32,
    win32_handle: ?*anyopaque,
};

pub const ExternalSurfaceInfo = extern struct {
    kind: ExternalSurfaceKind = .none,
    width: u32 = 0,
    height: u32 = 0,
    stride: u32 = 0,
    offset: u32 = 0,
    format: u32 = 0,
    modifier: u64 = 0,
    handle: ExternalSurfaceHandle = .{ .fd = -1 },
};

pub const WindowBackendKind = enum(u32) {
    none = 0,
    wayland = 1,
    x11 = 2,
    cocoa = 3,
    win32 = 4,
    android = 5,
};

test "ExternalSurfaceKind enum values match C ABI contract" {
    try std.testing.expectEqual(@as(u32, 0), @backingInt(ExternalSurfaceKind.none));
    try std.testing.expectEqual(@as(u32, 1), @backingInt(ExternalSurfaceKind.linux_dmabuf));
    try std.testing.expectEqual(@as(u32, 2), @backingInt(ExternalSurfaceKind.macos_iosurface));
    try std.testing.expectEqual(@as(u32, 3), @backingInt(ExternalSurfaceKind.windows_handle));
    try std.testing.expectEqual(@as(usize, 4), @sizeOf(ExternalSurfaceKind));
}

test "WindowBackendKind enum values match C ABI contract" {
    try std.testing.expectEqual(@as(u32, 0), @backingInt(WindowBackendKind.none));
    try std.testing.expectEqual(@as(u32, 1), @backingInt(WindowBackendKind.wayland));
    try std.testing.expectEqual(@as(u32, 2), @backingInt(WindowBackendKind.x11));
    try std.testing.expectEqual(@as(u32, 3), @backingInt(WindowBackendKind.cocoa));
    try std.testing.expectEqual(@as(u32, 4), @backingInt(WindowBackendKind.win32));
    try std.testing.expectEqual(@as(u32, 5), @backingInt(WindowBackendKind.android));
    try std.testing.expectEqual(@as(usize, 4), @sizeOf(WindowBackendKind));
}

test "ExternalSurfaceInfo extern struct layout and defaults" {
    try std.testing.expectEqual(@as(usize, 0), @offsetOf(ExternalSurfaceInfo, "kind"));
    try std.testing.expectEqual(@as(usize, 4), @offsetOf(ExternalSurfaceInfo, "width"));
    try std.testing.expectEqual(@as(usize, 8), @offsetOf(ExternalSurfaceInfo, "height"));
    try std.testing.expectEqual(@as(usize, 12), @offsetOf(ExternalSurfaceInfo, "stride"));
    try std.testing.expectEqual(@as(usize, 16), @offsetOf(ExternalSurfaceInfo, "offset"));
    try std.testing.expectEqual(@as(usize, 20), @offsetOf(ExternalSurfaceInfo, "format"));
    try std.testing.expectEqual(@as(usize, 24), @offsetOf(ExternalSurfaceInfo, "modifier"));
    try std.testing.expectEqual(@as(usize, 32), @offsetOf(ExternalSurfaceInfo, "handle"));
    try std.testing.expectEqual(@as(usize, 8), @alignOf(ExternalSurfaceInfo));
    try std.testing.expectEqual(@as(usize, 40), @sizeOf(ExternalSurfaceInfo));

    const info = ExternalSurfaceInfo{};
    try std.testing.expectEqual(ExternalSurfaceKind.none, info.kind);
    try std.testing.expectEqual(@as(i32, -1), info.handle.fd);
    try std.testing.expectEqual(@as(u64, 0), info.modifier);
}
