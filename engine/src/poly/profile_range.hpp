#pragma once

// Opt-in build annotation, independent of cache layout or sampler.
#ifdef STRATA_POLY_NVTX
#include <nvtx3/nvToolsExt.h>
#endif

namespace strata::poly {

class ProfileRange {
public:
#ifdef STRATA_POLY_NVTX
    explicit ProfileRange(const char* name) : id_(nvtxRangeStartA(name)) {}
    ~ProfileRange() { finish(); }

    void finish() noexcept {
        if (active_) {
            nvtxRangeEnd(id_);
            active_ = false;
        }
    }
#else
    explicit ProfileRange(const char*) noexcept {}
    void finish() const noexcept {}
#endif
    ProfileRange(const ProfileRange&) = delete;
    ProfileRange& operator=(const ProfileRange&) = delete;
private:
#ifdef STRATA_POLY_NVTX
    nvtxRangeId_t id_;
    bool active_ = true;
#endif
};

} // namespace strata::poly
