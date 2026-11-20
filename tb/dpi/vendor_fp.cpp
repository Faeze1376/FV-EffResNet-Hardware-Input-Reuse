// Simulation-only adapter to the locally installed AMD bit-accurate C model.
// This file is neither synthesizable RTL nor a deployable compute core.
#include <windows.h>
#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <cstdio>

extern "C" __declspec(dllexport) unsigned int manual_vendor_fp(
    unsigned int operation, unsigned int a_bits, unsigned int b_bits) {
    typedef int (*binary_t)(float *, float, float);
    typedef int (*unary_t)(float *, float);
    static HMODULE library = nullptr;
    static binary_t binary[3];
    static unary_t exponential;
    if (!library) {
        const char *folder = std::getenv("FV_FP_CMODEL_ROOT");
        if (!folder) { std::fprintf(stderr, "FV_FP_CMODEL_ROOT is missing\n"); std::abort(); }
        char path[4096];
        std::snprintf(path, sizeof(path), "%s/mpir.dll", folder); LoadLibraryA(path);
        std::snprintf(path, sizeof(path), "%s/libmpfr.dll", folder); LoadLibraryA(path);
        std::snprintf(path, sizeof(path), "%s/libIp_floating_point_v7_1_bitacc_cmodel.dll", folder);
        library = LoadLibraryA(path);
        if (!library) { std::fprintf(stderr, "Vendor model load failed: %lu\n", GetLastError()); std::abort(); }
        const char *names[] = {"xip_fpo_add_flt", "xip_fpo_mul_flt", "xip_fpo_div_flt"};
        for (int i=0;i<3;++i) binary[i] = (binary_t)GetProcAddress(library, names[i]);
        exponential = (unary_t)GetProcAddress(library, "xip_fpo_exp_flt");
        if (!binary[0] || !binary[1] || !binary[2] || !exponential) std::abort();
    }
    float a, b, result;
    std::memcpy(&a, &a_bits, 4); std::memcpy(&b, &b_bits, 4);
    if (operation<3) binary[operation](&result,a,b);
    else exponential(&result,a);
    unsigned int bits; std::memcpy(&bits,&result,4); return bits;
}
