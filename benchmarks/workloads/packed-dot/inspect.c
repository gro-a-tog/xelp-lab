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

static void *allocate(size_t count, size_t size)
{
	void *data = calloc(count, size);
	if (!data || !count) {
		fprintf(stderr, "Allocation or enumeration returned no data\n");
		exit(EXIT_FAILURE);
	}
	return data;
}

static uint32_t *read_shader(const char *path, size_t *size)
{
	FILE *file = fopen(path, "rb");
	if (!file || fseek(file, 0, SEEK_END)) {
		perror(path);
		exit(EXIT_FAILURE);
	}
	long bytes = ftell(file);
	if (bytes < 20 || bytes % 4 || fseek(file, 0, SEEK_SET)) {
		fprintf(stderr, "Invalid SPIR-V file size for %s\n", path);
		exit(EXIT_FAILURE);
	}
	*size = (size_t)bytes;
	uint32_t *code = allocate(*size, 1);
	if (fread(code, 1, *size, file) != *size || fclose(file)) {
		fprintf(stderr, "Cannot read %s\n", path);
		exit(EXIT_FAILURE);
	}
	return code;
}

static void dump_pipeline(VkDevice device, VkPipeline pipeline)
{
	PFN_vkGetPipelineExecutableInternalRepresentationsKHR get_ir =
		(PFN_vkGetPipelineExecutableInternalRepresentationsKHR)
		vkGetDeviceProcAddr(device, "vkGetPipelineExecutableInternalRepresentationsKHR");
	PFN_vkGetPipelineExecutablePropertiesKHR get_executables =
		(PFN_vkGetPipelineExecutablePropertiesKHR)
		vkGetDeviceProcAddr(device, "vkGetPipelineExecutablePropertiesKHR");
	if (!get_ir || !get_executables) {
		fprintf(stderr, "Pipeline executable commands unavailable\n");
		exit(EXIT_FAILURE);
	}
	VkPipelineInfoKHR info = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_INFO_KHR,
		.pipeline = pipeline,
	};
	uint32_t count = 0;
	CHECK(get_executables(device, &info, &count, NULL));
	for (uint32_t index = 0; index < count; index++) {
		VkPipelineExecutableInfoKHR executable = {
			.sType = VK_STRUCTURE_TYPE_PIPELINE_EXECUTABLE_INFO_KHR,
			.pipeline = pipeline,
			.executableIndex = index,
		};
		uint32_t ir_count = 0;
		CHECK(get_ir(device, &executable, &ir_count, NULL));
		if (!ir_count)
			continue;
		VkPipelineExecutableInternalRepresentationKHR *reps =
			allocate(ir_count, sizeof(*reps));
		for (uint32_t i = 0; i < ir_count; i++)
			reps[i].sType = VK_STRUCTURE_TYPE_PIPELINE_EXECUTABLE_INTERNAL_REPRESENTATION_KHR;
		CHECK(get_ir(device, &executable, &ir_count, reps));
		for (uint32_t i = 0; i < ir_count; i++)
			reps[i].pData = allocate(reps[i].dataSize + 1, 1);
		CHECK(get_ir(device, &executable, &ir_count, reps));
		for (uint32_t i = 0; i < ir_count; i++) {
			printf("\n=== Executable %u: %s ===\n", index, reps[i].name);
			if (reps[i].isText)
				fputs(reps[i].pData, stdout);
			free(reps[i].pData);
		}
		free(reps);
	}
}

int main(int argc, char **argv)
{
	if (argc != 2) {
		fprintf(stderr, "Usage: %s shader.spv\n", argv[0]);
		return EXIT_FAILURE;
	}
	VkApplicationInfo app = {
		.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO,
		.pApplicationName = "Xe-LP packed dot inspection",
		.apiVersion = VK_API_VERSION_1_3,
	};
	VkInstanceCreateInfo instance_info = {
		.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
		.pApplicationInfo = &app,
	};
	VkInstance instance;
	CHECK(vkCreateInstance(&instance_info, NULL, &instance));
	uint32_t device_count = 0;
	CHECK(vkEnumeratePhysicalDevices(instance, &device_count, NULL));
	if (device_count != 1) {
		fprintf(stderr, "Select one Intel ICD with VK_DRIVER_FILES\n");
		return EXIT_FAILURE;
	}
	VkPhysicalDevice physical_device;
	CHECK(vkEnumeratePhysicalDevices(instance, &device_count, &physical_device));
	VkPhysicalDeviceDriverProperties driver = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DRIVER_PROPERTIES,
	};
	VkPhysicalDeviceProperties2 properties = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES_2,
		.pNext = &driver,
	};
	vkGetPhysicalDeviceProperties2(physical_device, &properties);
	if (driver.driverID != VK_DRIVER_ID_INTEL_OPEN_SOURCE_MESA ||
	    properties.properties.apiVersion < VK_API_VERSION_1_3) {
		fprintf(stderr, "Intel ANV with Vulkan 1.3 is required\n");
		return EXIT_FAILURE;
	}
	printf("%s, PCI %04x:%04x, %s\n", properties.properties.deviceName,
	       properties.properties.vendorID, properties.properties.deviceID, driver.driverInfo);
	uint32_t family_count = 0;
	vkGetPhysicalDeviceQueueFamilyProperties(physical_device, &family_count, NULL);
	VkQueueFamilyProperties *families = allocate(family_count, sizeof(*families));
	vkGetPhysicalDeviceQueueFamilyProperties(physical_device, &family_count, families);
	uint32_t family = 0;
	while (family < family_count && !(families[family].queueFlags & VK_QUEUE_COMPUTE_BIT))
		family++;
	free(families);
	if (family == family_count) {
		fprintf(stderr, "No compute queue family\n");
		return EXIT_FAILURE;
	}
	float priority = 1.0f;
	VkDeviceQueueCreateInfo queue = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
		.queueFamilyIndex = family,
		.queueCount = 1,
		.pQueuePriorities = &priority,
	};
	VkPhysicalDeviceShaderIntegerDotProductFeatures dot = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_SHADER_INTEGER_DOT_PRODUCT_FEATURES,
		.shaderIntegerDotProduct = VK_TRUE,
	};
	VkPhysicalDevicePipelineExecutablePropertiesFeaturesKHR executable = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PIPELINE_EXECUTABLE_PROPERTIES_FEATURES_KHR,
		.pNext = &dot,
		.pipelineExecutableInfo = VK_TRUE,
	};
	const char *extension = VK_KHR_PIPELINE_EXECUTABLE_PROPERTIES_EXTENSION_NAME;
	VkDeviceCreateInfo device_info = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
		.pNext = &executable,
		.queueCreateInfoCount = 1,
		.pQueueCreateInfos = &queue,
		.enabledExtensionCount = 1,
		.ppEnabledExtensionNames = &extension,
	};
	VkDevice device;
	CHECK(vkCreateDevice(physical_device, &device_info, NULL, &device));
	VkDescriptorSetLayoutBinding binding = {
		.binding = 0,
		.descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
		.descriptorCount = 1,
		.stageFlags = VK_SHADER_STAGE_COMPUTE_BIT,
	};
	VkDescriptorSetLayoutCreateInfo set_info = {
		.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		.bindingCount = 1,
		.pBindings = &binding,
	};
	VkDescriptorSetLayout set;
	CHECK(vkCreateDescriptorSetLayout(device, &set_info, NULL, &set));
	VkPipelineLayoutCreateInfo layout_info = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
		.setLayoutCount = 1,
		.pSetLayouts = &set,
	};
	VkPipelineLayout layout;
	CHECK(vkCreatePipelineLayout(device, &layout_info, NULL, &layout));
	VkShaderModuleCreateInfo shader_info = {
		.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
	};
	uint32_t *code = read_shader(argv[1], &shader_info.codeSize);
	shader_info.pCode = code;
	VkShaderModule shader;
	CHECK(vkCreateShaderModule(device, &shader_info, NULL, &shader));
	free(code);
	VkComputePipelineCreateInfo pipeline_info = {
		.sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO,
		.flags = VK_PIPELINE_CREATE_CAPTURE_INTERNAL_REPRESENTATIONS_BIT_KHR,
		.stage = {
			.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
			.stage = VK_SHADER_STAGE_COMPUTE_BIT,
			.module = shader,
			.pName = "main",
		},
		.layout = layout,
	};
	VkPipeline pipeline;
	CHECK(vkCreateComputePipelines(device, VK_NULL_HANDLE, 1, &pipeline_info, NULL, &pipeline));
	dump_pipeline(device, pipeline);
	vkDestroyPipeline(device, pipeline, NULL);
	vkDestroyShaderModule(device, shader, NULL);
	vkDestroyPipelineLayout(device, layout, NULL);
	vkDestroyDescriptorSetLayout(device, set, NULL);
	vkDestroyDevice(device, NULL);
	vkDestroyInstance(instance, NULL);
	return EXIT_SUCCESS;
}
