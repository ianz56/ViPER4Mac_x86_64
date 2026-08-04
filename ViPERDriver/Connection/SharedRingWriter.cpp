// ViPERDriver/Connection/SharedRingWriter.cpp

#include "SharedRingWriter.h"
#include "Common/DriverLogger.h"
#include "ViPERSharedRingAtomics.h"

#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

SharedRingWriter::SharedRingWriter() {
    LOG_INFO("SHM", "Initializing shared memory at %s", VIPER_SHM_PATH);

    bool reuseExisting = false;
    int fd = open(VIPER_SHM_PATH, O_RDWR);
    if (fd >= 0) {
        struct stat st;
        if (fstat(fd, &st) == 0 && static_cast<size_t>(st.st_size) >= VIPER_SHM_SIZE) {
            void *probe = mmap(nullptr, VIPER_SHM_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
            if (probe != MAP_FAILED) {
                auto *existing = static_cast<ViPERSharedRing *>(probe);
                if (viper_shm_header_valid(existing)) {
                    reuseExisting = true;
                    ring_ = existing;
                    fchmod(fd, 0666);
                    viper_shm_store_write_pos(ring_, 0);
                    viper_shm_store_read_pos(ring_, 0);
                    memset(ring_->samples, 0, sizeof(ring_->samples));
                    LOG_INFO("SHM", "Reusing existing mapped ring (positions reset)");
                } else {
                    munmap(probe, VIPER_SHM_SIZE);
                }
            }
        }
        if (!reuseExisting) {
            close(fd);
            fd = -1;
        }
    }

    if (!reuseExisting) {
        fd = open(VIPER_SHM_PATH, O_CREAT | O_RDWR | O_TRUNC, 0666);
        if (fd < 0) {
            LOG_ERROR(
                "SHM", "open(%s) failed errno=%d (%s)", VIPER_SHM_PATH, errno, strerror(errno)
            );
            return;
        }

        // Root-owned HAL plugin + user-space app must both read/write this file.
        fchmod(fd, 0666);

        size_t shmSize = VIPER_SHM_SIZE;
        if (ftruncate(fd, shmSize) != 0) {
            LOG_ERROR(
                "SHM",
                "ftruncate failed errno=%d (%s) size=%zu",
                errno,
                strerror(errno),
                shmSize
            );
            close(fd);
            return;
        }

        void *ptr = mmap(nullptr, shmSize, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
        close(fd);

        if (ptr == MAP_FAILED) {
            LOG_ERROR(
                "SHM", "mmap failed errno=%d (%s) size=%zu", errno, strerror(errno), shmSize
            );
            return;
        }

        ring_ = static_cast<ViPERSharedRing *>(ptr);
        viper_shm_init_header(ring_);
        memset(ring_->samples, 0, sizeof(ring_->samples));
    } else {
        close(fd);
    }

    LOG_INFO(
        "SHM",
        "OK ptr=%p ringFrames=%u channels=%u ringSamples=%u",
        ring_,
        VIPER_SHM_RING_FRAMES,
        VIPER_SHM_CHANNELS,
        VIPER_SHM_RING_SAMPLES
    );
}

SharedRingWriter::~SharedRingWriter() {
    if (ring_) {
        munmap(ring_, VIPER_SHM_SIZE);
        ring_ = nullptr;
    }
}

void SharedRingWriter::write(const void *bytes, uint32_t bytesCount) {
    if (!ring_) return;

    const float *src = static_cast<const float *>(bytes);
    uint32_t sampleCount = bytesCount / sizeof(float);
    if (sampleCount == 0) return;

    uint64_t wp = viper_shm_load_write_pos(ring_);
    uint64_t rp = viper_shm_load_read_pos(ring_);
    uint64_t used = (wp >= rp) ? (wp - rp) : (VIPER_SHM_RING_SAMPLES - rp + wp);
    uint64_t available = VIPER_SHM_RING_SAMPLES - used - 1;

    if (sampleCount > available) {
        uint64_t count = ++overflowCount_;
        if (count <= 3 || count % 1000 == 0) {
            LOG_WARN(
                "SHM",
                "Ring overflow #%llu: need=%u avail=%llu used=%llu wp=%llu rp=%llu",
                count,
                sampleCount,
                available,
                used,
                wp,
                rp
            );
        }
        return;
    }

    // Re-check readPos before committing — reader may have advanced since snapshot
    rp = viper_shm_load_read_pos(ring_);
    used = (wp >= rp) ? (wp - rp) : (VIPER_SHM_RING_SAMPLES - rp + wp);
    available = VIPER_SHM_RING_SAMPLES - used - 1;
    if (sampleCount > available) {
        return;
    }

    for (uint32_t i = 0; i < sampleCount; i++) {
        ring_->samples[(wp + i) % VIPER_SHM_RING_SAMPLES] = src[i];
    }
    viper_shm_store_write_pos(ring_, (wp + sampleCount) % VIPER_SHM_RING_SAMPLES);
}

void SharedRingWriter::drain() {
    if (!ring_) return;

    uint64_t wp = viper_shm_load_write_pos(ring_);
    viper_shm_store_read_pos(ring_, wp);
    LOG_INFO("SHM", "Drained ring (readPos=writePos=%llu)", wp);
}
