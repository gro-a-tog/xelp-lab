/* Read the masks described by DRM_I915_QUERY_TOPOLOGY_INFO. */
#include <fcntl.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <i915_drm.h>

static bool
has_bit(const struct drm_i915_query_topology_info *topology, size_t data_size,
	size_t offset, unsigned int bit)
{
	size_t index = offset + bit / 8;

	return index < data_size && (topology->data[index] & (1u << (bit % 8)));
}

int
main(int argc, char **argv)
{
	if (argc != 2)
		return 2;

	int fd = open(argv[1], O_RDONLY | O_CLOEXEC);
	if (fd < 0) {
		perror(argv[1]);
		return 1;
	}

	struct drm_i915_query_item item = { .query_id = DRM_I915_QUERY_TOPOLOGY_INFO };
	struct drm_i915_query query = { .num_items = 1, .items_ptr = (__u64)(uintptr_t)&item };
	if (ioctl(fd, DRM_IOCTL_I915_QUERY, &query) < 0 ||
	    item.length < (int)sizeof(struct drm_i915_query_topology_info) ||
	    item.length > 65536) {
		fprintf(stderr, "i915 topology size query failed\n");
		close(fd);
		return 1;
	}

	size_t capacity = (size_t)item.length;
	struct drm_i915_query_topology_info *topology = calloc(1, capacity);
	if (!topology) {
		close(fd);
		return 1;
	}

	item.data_ptr = (__u64)(uintptr_t)topology;
	int result = ioctl(fd, DRM_IOCTL_I915_QUERY, &query);
	close(fd);
	if (result < 0 || item.length < (int)sizeof(*topology) || (size_t)item.length > capacity) {
		fprintf(stderr, "i915 topology data query failed\n");
		free(topology);
		return 1;
	}

	size_t data_size = (size_t)item.length - sizeof(*topology);
	unsigned int slices = 0, subslices = 0, eus = 0;
	for (unsigned int s = 0; s < topology->max_slices; ++s) {
		if (!has_bit(topology, data_size, 0, s))
			continue;
		++slices;
		for (unsigned int ss = 0; ss < topology->max_subslices; ++ss) {
			size_t mask = topology->subslice_offset + (size_t)s * topology->subslice_stride;
			if (!has_bit(topology, data_size, mask, ss))
				continue;
			++subslices;
			size_t eu_mask = topology->eu_offset +
				((size_t)s * topology->max_subslices + ss) * topology->eu_stride;
			for (unsigned int eu = 0; eu < topology->max_eus_per_subslice; ++eu)
				eus += has_bit(topology, data_size, eu_mask, eu);
		}
	}

	printf("i915 topology: %u slice masks, %u subslices, %u execution units\n",
	       slices, subslices, eus);
	free(topology);
	return eus ? 0 : 1;
}
