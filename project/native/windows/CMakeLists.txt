# TabBridge native boundary — Windows.
# OPS-03: built as a shared library so Dart FFI can load it.
# BE-12 added the aspect-locked resolution generator.

cmake_minimum_required(VERSION 3.14)

set(TABBRIDGE_NATIVE_TARGET "tabbridge_native")

add_library(${TABBRIDGE_NATIVE_TARGET} SHARED
  "src/tabbridge_native.cpp"
  "src/tabbridge_display.cpp"
  "src/tabbridge_capability.cpp"
  "src/tabbridge_connection.cpp"
  "src/tabbridge_json.cpp"
  "src/tabbridge_device.cpp"
  "src/tabbridge_probe.cpp"
  "src/tabbridge_aoa_host.cpp"
  "src/tabbridge_capability_cache.cpp"
  "src/tabbridge_reachability.cpp"
  "src/tabbridge_apk.cpp"
  "src/tabbridge_connection_manager.cpp"
  "include/tabbridge/tabbridge_native.h"
  "include/tabbridge/tabbridge_display.h"
  "include/tabbridge/tabbridge_capability.h"
  "include/tabbridge/tabbridge_json.h"
  "include/tabbridge/tabbridge_device.h"
  "include/tabbridge/tabbridge_json_internal.h"
  "include/tabbridge/tabbridge_adb_internal.h"
  "include/tabbridge/tabbridge_probe.h"
  "include/tabbridge/tabbridge_aoa_host.h"
  "include/tabbridge/tabbridge_capability_cache.h"
  "include/tabbridge/tabbridge_reachability.h"
  "include/tabbridge/tabbridge_apk.h"
  "include/tabbridge/tabbridge_connection_manager.h"
  "include/tabbridge/tabbridge_reachability_internal.h"
)

target_include_directories(${TABBRIDGE_NATIVE_TARGET}
  PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")

# Exports the symbol when building this library; importers see dllimport.
target_compile_definitions(${TABBRIDGE_NATIVE_TARGET}
  PRIVATE TABBRIDGE_NATIVE_BUILDING)

# BE-05: the host-driver scan reads device nodes through SetupAPI.
target_link_libraries(${TABBRIDGE_NATIVE_TARGET} PRIVATE setupapi)

target_compile_features(${TABBRIDGE_NATIVE_TARGET} PUBLIC cxx_std_17)

if(MSVC)
  # Matches the runner's settings: warnings are errors.
  target_compile_options(${TABBRIDGE_NATIVE_TARGET} PRIVATE /W4 /WX /EHsc)
  target_compile_definitions(${TABBRIDGE_NATIVE_TARGET} PRIVATE "_HAS_EXCEPTIONS=0")
  target_compile_definitions(${TABBRIDGE_NATIVE_TARGET} PRIVATE "$<$<CONFIG:Debug>:_DEBUG>")
endif()

# Emit the DLL beside the runner executable so the app resolves it at runtime
# and the Dart test can find it at a predictable path.
set_target_properties(${TABBRIDGE_NATIVE_TARGET} PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/runner/$<CONFIG>")
