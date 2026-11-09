#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <string.h>
#include <sys/fcntl.h>

int cleanmydevice_map_file_extent(int fd, int64_t logical_offset, int64_t requested_bytes,
                                  int64_t *device_offset, int64_t *contiguous_bytes) {
#if defined(F_LOG2PHYS_EXT)
    struct log2phys mapping;
    memset(&mapping, 0, sizeof(mapping));
    mapping.l2p_contigbytes = (off_t)requested_bytes;
    mapping.l2p_devoffset = (off_t)logical_offset;
    if (fcntl(fd, F_LOG2PHYS_EXT, &mapping) < 0) {
        return errno;
    }
    *device_offset = (int64_t)mapping.l2p_devoffset;
    *contiguous_bytes = (int64_t)mapping.l2p_contigbytes;
    return 0;
#else
    (void)fd;
    (void)logical_offset;
    (void)requested_bytes;
    (void)device_offset;
    (void)contiguous_bytes;
    return ENOTSUP;
#endif
}
