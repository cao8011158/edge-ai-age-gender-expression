#include "napi/native_api.h"
#include <cstdio>

static napi_value Add(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = { nullptr, nullptr };
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    double value0 = 0.0;
    double value1 = 0.0;

    if (argc > 0) {
        napi_get_value_double(env, args[0], &value0);
    }
    if (argc > 1) {
        napi_get_value_double(env, args[1], &value1);
    }

    napi_value sum = nullptr;
    napi_create_double(env, value0 + value1, &sum);
    return sum;
}

static napi_value RunBenchmark(napi_env env, napi_callback_info info)
{
    const char* msg = "Native bridge OK, no MindSpore call yet";

    napi_value result = nullptr;
    napi_create_string_utf8(env, msg, NAPI_AUTO_LENGTH, &result);
    return result;
}

static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        { "add", nullptr, Add, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "runBenchmark", nullptr, RunBenchmark, nullptr, nullptr, nullptr, napi_default, nullptr }
    };

    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

EXTERN_C_START
static napi_module entryModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "entry",
    .nm_priv = nullptr,
    .reserved = { 0 },
};
EXTERN_C_END

extern "C" __attribute__((constructor)) void RegisterEntryModule(void)
{
    napi_module_register(&entryModule);
}