#include <inttypes.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <vulkan/vulkan.h>

static void check(VkResult result, const char *call)
{
	if (result != VK_SUCCESS) {
		fprintf(stderr, "%s failed (%d)\n", call, result);
		exit(EXIT_FAILURE);
	}
}

#define CHECK(call) check((call), #call)

static void fail(const char *message)
{
	fprintf(stderr, "%s\n", message);
	exit(EXIT_FAILURE);
}

static uint32_t number(const char *text, uint32_t max)
{
	char *end;
	unsigned long value = strtoul(text, &end, 10);
	if (end == text || *end || value > max)
		fail("Invalid bounded scene argument");
	return (uint32_t)value;
}

static VkShaderModule shader_module(VkDevice device, const char *path)
{
	FILE *file = fopen(path, "rb");
	if (!file || fseek(file, 0, SEEK_END))
		fail("Cannot open shader module");
	long size = ftell(file);
	if (size < 20 || size % 4 || fseek(file, 0, SEEK_SET))
		fail("Invalid SPIR-V size");
	uint32_t *code = malloc((size_t)size);
	if (!code || fread(code, 1, (size_t)size, file) != (size_t)size || fclose(file))
		fail("Cannot read shader module");
	VkShaderModuleCreateInfo info = {
		.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
		.codeSize = (size_t)size, .pCode = code,
	};
	VkShaderModule shader;
	CHECK(vkCreateShaderModule(device, &info, NULL, &shader));
	free(code);
	return shader;
}

static VkDeviceMemory allocate_memory(VkPhysicalDevice physical, VkDevice device,
				      VkMemoryRequirements req, VkMemoryPropertyFlags flags)
{
	VkPhysicalDeviceMemoryProperties props;
	vkGetPhysicalDeviceMemoryProperties(physical, &props);
	for (uint32_t index = 0; index < props.memoryTypeCount; index++) {
		if (!(req.memoryTypeBits & (1u << index)) ||
		    (props.memoryTypes[index].propertyFlags & flags) != flags)
			continue;
		VkMemoryAllocateInfo info = {
			.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
			.allocationSize = req.size, .memoryTypeIndex = index,
		};
		VkDeviceMemory memory;
		CHECK(vkAllocateMemory(device, &info, NULL, &memory));
		return memory;
	}
	fail("Compatible memory type unavailable");
	return VK_NULL_HANDLE;
}

static void image_barrier(VkCommandBuffer command, VkImage image,
			  VkImageLayout old_layout, VkImageLayout new_layout,
			  VkPipelineStageFlags2 src_stage, VkAccessFlags2 src_access,
			  VkPipelineStageFlags2 dst_stage, VkAccessFlags2 dst_access)
{
	VkImageMemoryBarrier2 barrier = {
		.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
		.srcStageMask = src_stage, .srcAccessMask = src_access,
		.dstStageMask = dst_stage, .dstAccessMask = dst_access,
		.oldLayout = old_layout, .newLayout = new_layout,
		.srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
		.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
		.image = image,
		.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1},
	};
	VkDependencyInfo dep = {
		.sType = VK_STRUCTURE_TYPE_DEPENDENCY_INFO,
		.imageMemoryBarrierCount = 1, .pImageMemoryBarriers = &barrier,
	};
	vkCmdPipelineBarrier2(command, &dep);
}

static void verify_pixels(const uint32_t *pixels, uint32_t width, uint32_t height,
			  uint32_t iterations)
{
	for (uint32_t y = 0; y < height; y++) {
		for (uint32_t x = 0; x < width; x++) {
			uint32_t expected = x * UINT32_C(747796405) + y * UINT32_C(2891336453) + 1;
			for (uint32_t i = 0; i < iterations; i++) {
				expected ^= expected << 13;
				expected ^= expected >> 17;
				expected ^= expected << 5;
			}
			uint32_t actual = pixels[(size_t)y * width + x];
			if (actual != expected) {
				fprintf(stderr, "Pixel %u,%u is %08" PRIx32 ", expected %08" PRIx32 "\n",
					x, y, actual, expected);
				exit(EXIT_FAILURE);
			}
		}
	}
}

int main(int argc, char **argv)
{
	enum { warmup_frames = 96, sample_frames = 20 };
	if (argc != 6)
		fail("Usage: scene VERT.spv FRAG.spv WIDTH HEIGHT ITERATIONS");
	uint32_t width = number(argv[3], 1920), height = number(argv[4], 1080);
	uint32_t iterations = number(argv[5], 128);
	if (!width || !height)
		fail("Image dimensions must be positive");

	VkApplicationInfo app = {
		.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO,
		.pApplicationName = "Xe-LP offscreen scene", .apiVersion = VK_API_VERSION_1_3,
	};
	VkInstanceCreateInfo instance_info = {
		.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app,
	};
	VkInstance instance;
	CHECK(vkCreateInstance(&instance_info, NULL, &instance));
	uint32_t count = 0;
	CHECK(vkEnumeratePhysicalDevices(instance, &count, NULL));
	if (count != 1)
		fail("Select exactly one Intel Vulkan device");
	VkPhysicalDevice physical;
	CHECK(vkEnumeratePhysicalDevices(instance, &count, &physical));
	VkPhysicalDeviceDriverProperties driver = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DRIVER_PROPERTIES,
	};
	VkPhysicalDeviceProperties2 props = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES_2, .pNext = &driver,
	};
	vkGetPhysicalDeviceProperties2(physical, &props);
	if (props.properties.apiVersion < VK_API_VERSION_1_3 ||
	    props.properties.vendorID != 0x8086 || props.properties.deviceID != 0x46a6 ||
	    driver.driverID != VK_DRIVER_ID_INTEL_OPEN_SOURCE_MESA)
		fail("This workload requires Vulkan 1.3 ANV on PCI 8086:46a6");
	printf("device,8086:46a6,%s\n", driver.driverInfo);

	vkGetPhysicalDeviceQueueFamilyProperties(physical, &count, NULL);
	VkQueueFamilyProperties *families = calloc(count, sizeof(*families));
	if (!families)
		fail("Cannot allocate queue properties");
	vkGetPhysicalDeviceQueueFamilyProperties(physical, &count, families);
	uint32_t family = 0;
	while (family < count && (!(families[family].queueFlags & VK_QUEUE_GRAPHICS_BIT) ||
				  !families[family].timestampValidBits))
		family++;
	if (family == count)
		fail("No graphics queue with timestamp support");
	uint32_t bits = families[family].timestampValidBits;
	free(families);
	double period = props.properties.limits.timestampPeriod;
	printf("clock,%u,%.9g\n", bits, period);
	float priority = 1.0f;
	VkDeviceQueueCreateInfo queue_info = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
		.queueFamilyIndex = family, .queueCount = 1, .pQueuePriorities = &priority,
	};
	VkPhysicalDeviceVulkan13Features features = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES,
		.dynamicRendering = VK_TRUE, .synchronization2 = VK_TRUE,
	};
	VkDeviceCreateInfo device_info = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &features,
		.queueCreateInfoCount = 1, .pQueueCreateInfos = &queue_info,
	};
	VkDevice device;
	CHECK(vkCreateDevice(physical, &device_info, NULL, &device));
	VkQueue queue;
	vkGetDeviceQueue(device, family, 0, &queue);

	const VkFormat format = VK_FORMAT_R32_UINT;
	VkImageCreateInfo image_info = {
		.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, .imageType = VK_IMAGE_TYPE_2D,
		.format = format, .extent = {width, height, 1}, .mipLevels = 1, .arrayLayers = 1,
		.samples = VK_SAMPLE_COUNT_1_BIT, .tiling = VK_IMAGE_TILING_OPTIMAL,
		.usage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT,
	};
	VkImage image;
	CHECK(vkCreateImage(device, &image_info, NULL, &image));
	VkMemoryRequirements req;
	vkGetImageMemoryRequirements(device, image, &req);
	VkDeviceMemory image_memory = allocate_memory(physical, device, req, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
	CHECK(vkBindImageMemory(device, image, image_memory, 0));
	VkImageViewCreateInfo view_info = {
		.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = image,
		.viewType = VK_IMAGE_VIEW_TYPE_2D, .format = format,
		.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1},
	};
	VkImageView view;
	CHECK(vkCreateImageView(device, &view_info, NULL, &view));

	VkBufferCreateInfo buffer_info = {
		.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
		.size = (VkDeviceSize)width * height * sizeof(uint32_t),
		.usage = VK_BUFFER_USAGE_TRANSFER_DST_BIT,
	};
	VkBuffer buffer;
	CHECK(vkCreateBuffer(device, &buffer_info, NULL, &buffer));
	vkGetBufferMemoryRequirements(device, buffer, &req);
	VkDeviceMemory buffer_memory = allocate_memory(physical, device, req,
		VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
	CHECK(vkBindBufferMemory(device, buffer, buffer_memory, 0));

	VkPushConstantRange push = {VK_SHADER_STAGE_FRAGMENT_BIT, 0, sizeof(iterations)};
	VkPipelineLayoutCreateInfo layout_info = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
		.pushConstantRangeCount = 1, .pPushConstantRanges = &push,
	};
	VkPipelineLayout layout;
	CHECK(vkCreatePipelineLayout(device, &layout_info, NULL, &layout));
	VkPipelineShaderStageCreateInfo stages[] = {
		{.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
		 .stage = VK_SHADER_STAGE_VERTEX_BIT, .module = shader_module(device, argv[1]), .pName = "main"},
		{.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
		 .stage = VK_SHADER_STAGE_FRAGMENT_BIT, .module = shader_module(device, argv[2]), .pName = "main"},
	};
	VkPipelineVertexInputStateCreateInfo vertex = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
	};
	VkPipelineInputAssemblyStateCreateInfo input = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
	};
	VkViewport viewport = {0, 0, (float)width, (float)height, 0, 1};
	VkRect2D rect = {{0, 0}, {width, height}};
	VkPipelineViewportStateCreateInfo viewport_state = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		.viewportCount = 1, .pViewports = &viewport, .scissorCount = 1, .pScissors = &rect,
	};
	VkPipelineRasterizationStateCreateInfo raster = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		.polygonMode = VK_POLYGON_MODE_FILL, .lineWidth = 1.0f,
	};
	VkPipelineMultisampleStateCreateInfo samples = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT,
	};
	VkPipelineColorBlendAttachmentState color = {.colorWriteMask = VK_COLOR_COMPONENT_R_BIT};
	VkPipelineColorBlendStateCreateInfo blend = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		.attachmentCount = 1, .pAttachments = &color,
	};
	VkPipelineRenderingCreateInfo rendering_formats = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
		.colorAttachmentCount = 1, .pColorAttachmentFormats = &format,
	};
	VkGraphicsPipelineCreateInfo pipeline_info = {
		.sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO, .pNext = &rendering_formats,
		.stageCount = 2, .pStages = stages, .pVertexInputState = &vertex, .pInputAssemblyState = &input,
		.pViewportState = &viewport_state, .pRasterizationState = &raster,
		.pMultisampleState = &samples, .pColorBlendState = &blend, .layout = layout,
	};
	VkPipeline pipeline;
	CHECK(vkCreateGraphicsPipelines(device, VK_NULL_HANDLE, 1, &pipeline_info, NULL, &pipeline));

	VkCommandPoolCreateInfo pool_info = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
		.queueFamilyIndex = family,
	};
	VkCommandPool pool;
	CHECK(vkCreateCommandPool(device, &pool_info, NULL, &pool));
	VkCommandBufferAllocateInfo cmd_info = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
		.commandPool = pool, .commandBufferCount = 1,
	};
	VkCommandBuffer command;
	CHECK(vkAllocateCommandBuffers(device, &cmd_info, &command));
	VkQueryPoolCreateInfo query_info = {
		.sType = VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO,
		.queryType = VK_QUERY_TYPE_TIMESTAMP, .queryCount = 2 * sample_frames,
	};
	VkQueryPool query;
	CHECK(vkCreateQueryPool(device, &query_info, NULL, &query));
	VkFenceCreateInfo fence_info = {.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
	VkFence fence;
	CHECK(vkCreateFence(device, &fence_info, NULL, &fence));

	VkCommandBufferBeginInfo begin = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
		.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT,
	};
	CHECK(vkBeginCommandBuffer(command, &begin));
	vkCmdResetQueryPool(command, query, 0, 2 * sample_frames);
	for (uint32_t frame = 0; frame < warmup_frames + sample_frames; frame++) {
		const bool timed = frame >= warmup_frames;
		const uint32_t first_query = timed ? 2 * (frame - warmup_frames) : 0;
		if (timed)
			vkCmdWriteTimestamp2(command, VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT, query, first_query);
		image_barrier(command, image,
			      frame ? VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL : VK_IMAGE_LAYOUT_UNDEFINED,
			      VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
			      frame ? VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT : VK_PIPELINE_STAGE_2_NONE,
			      frame ? VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT : VK_ACCESS_2_NONE,
			      VK_PIPELINE_STAGE_2_ALL_GRAPHICS_BIT,
			      VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT);
		VkRenderingAttachmentInfo attachment = {
			.sType = VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
			.imageView = view, .imageLayout = VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
			.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = VK_ATTACHMENT_STORE_OP_STORE,
			.clearValue.color.uint32 = {UINT32_MAX, 0, 0, 0},
		};
		VkRenderingInfo rendering = {
			.sType = VK_STRUCTURE_TYPE_RENDERING_INFO,
			.renderArea = rect, .layerCount = 1,
			.colorAttachmentCount = 1, .pColorAttachments = &attachment,
		};
		vkCmdBeginRendering(command, &rendering);
		vkCmdBindPipeline(command, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
		vkCmdPushConstants(command, layout, VK_SHADER_STAGE_FRAGMENT_BIT, 0,
				   sizeof(iterations), &iterations);
		vkCmdDraw(command, 3, 1, 0, 0);
		vkCmdEndRendering(command);
		if (timed)
			vkCmdWriteTimestamp2(command, VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT, query, first_query + 1);
	}

	/* Read back the last frame after the timed render interval. */
	image_barrier(command, image, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
		      VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
		      VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT, VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT,
		      VK_PIPELINE_STAGE_2_COPY_BIT, VK_ACCESS_2_TRANSFER_READ_BIT);
	VkBufferImageCopy copy = {
		.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1},
		.imageExtent = {width, height, 1},
	};
	vkCmdCopyImageToBuffer(command, image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, buffer, 1, &copy);
	VkMemoryBarrier2 host_barrier = {
		.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER_2,
		.srcStageMask = VK_PIPELINE_STAGE_2_COPY_BIT, .srcAccessMask = VK_ACCESS_2_TRANSFER_WRITE_BIT,
		.dstStageMask = VK_PIPELINE_STAGE_2_HOST_BIT, .dstAccessMask = VK_ACCESS_2_HOST_READ_BIT,
	};
	VkDependencyInfo host_dep = {
		.sType = VK_STRUCTURE_TYPE_DEPENDENCY_INFO, .memoryBarrierCount = 1, .pMemoryBarriers = &host_barrier,
	};
	vkCmdPipelineBarrier2(command, &host_dep);
	CHECK(vkEndCommandBuffer(command));

	VkSubmitInfo submit = {
		.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &command,
	};
	CHECK(vkQueueSubmit(queue, 1, &submit, fence));
	CHECK(vkWaitForFences(device, 1, &fence, VK_TRUE, UINT64_C(2000000000)));
	uint64_t timestamps[2 * sample_frames];
	CHECK(vkGetQueryPoolResults(device, query, 0, 2 * sample_frames, sizeof(timestamps), timestamps,
				    sizeof(timestamps[0]), VK_QUERY_RESULT_64_BIT));
	uint64_t mask = UINT64_MAX >> (64 - bits);
	void *mapped;
	CHECK(vkMapMemory(device, buffer_memory, 0, buffer_info.size, 0, &mapped));
	verify_pixels(mapped, width, height, iterations);
	vkUnmapMemory(device, buffer_memory);
	for (uint32_t index = 0; index < sample_frames; index++) {
		uint64_t ticks = (timestamps[2 * index + 1] - timestamps[2 * index]) & mask;
		if (!ticks)
			fail("GPU timestamps did not advance");
		printf("sample,%u,%u,%u,%u,%.3f\n", width, height, iterations, index + 1, ticks * period);
	}
	printf("PASS: %" PRIu64 " pixels match the CPU reference\n", (uint64_t)width * height);

	vkDestroyFence(device, fence, NULL);
	vkDestroyQueryPool(device, query, NULL);
	vkDestroyCommandPool(device, pool, NULL);
	vkDestroyPipeline(device, pipeline, NULL);
	for (size_t i = 0; i < sizeof(stages) / sizeof(stages[0]); i++)
		vkDestroyShaderModule(device, stages[i].module, NULL);
	vkDestroyPipelineLayout(device, layout, NULL);
	vkDestroyBuffer(device, buffer, NULL);
	vkFreeMemory(device, buffer_memory, NULL);
	vkDestroyImageView(device, view, NULL);
	vkDestroyImage(device, image, NULL);
	vkFreeMemory(device, image_memory, NULL);
	vkDestroyDevice(device, NULL);
	vkDestroyInstance(instance, NULL);
	return EXIT_SUCCESS;
}
