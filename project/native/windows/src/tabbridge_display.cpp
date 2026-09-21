#include "tabbridge/tabbridge_display.h"

namespace {

// Descending scales of the native resolution. Scaling the real geometry is
// what locks the ratio (R-15): every option is the device's own shape, so no
// list of "standard" resolutions can drift away from it.
constexpr int32_t kScalePercents[] = {100, 90, 80, 75, 67, 50};

static_assert(sizeof(kScalePercents) / sizeof(kScalePercents[0]) ==
                  TABBRIDGE_RESOLUTION_MAX_OPTIONS,
              "the option cap must match the number of scales");

// Below this a second screen stops being useful; smaller scales are dropped
// rather than offered. The native resolution is always kept regardless.
constexpr int32_t kMinShortEdge = 360;

// Encoders want even dimensions, and rounding both edges the same way keeps
// the ratio error far below the tolerance R-15 needs.
int32_t ScaleToEven(int32_t value, int32_t percent) {
  const int64_t scaled = (static_cast<int64_t>(value) * percent + 50) / 100;
  return static_cast<int32_t>(scaled - (scaled % 2));
}

// Fills out_pairs with consecutive (width, height) values, largest first.
// Returns the number of pairs, never more than the option cap.
int32_t Generate(int32_t native_width, int32_t native_height,
                 int32_t* out_pairs) {
  int32_t count = 0;
  for (const int32_t percent : kScalePercents) {
    const bool is_native = percent == 100;
    // The device's own geometry is passed through verbatim. Rounding it to an
    // even number would mean never offering the display its real resolution,
    // which R-15 requires: a 1179-wide panel must be offered 1179, not 1178.
    const int32_t width =
        is_native ? native_width : ScaleToEven(native_width, percent);
    const int32_t height =
        is_native ? native_height : ScaleToEven(native_height, percent);
    if (width <= 0 || height <= 0) {
      continue;
    }

    const int32_t short_edge = width < height ? width : height;
    if (!is_native && short_edge < kMinShortEdge) {
      continue;
    }

    bool duplicate = false;
    for (int32_t i = 0; i < count; ++i) {
      if (out_pairs[i * 2] == width && out_pairs[i * 2 + 1] == height) {
        duplicate = true;
        break;
      }
    }
    if (duplicate) {
      continue;
    }

    out_pairs[count * 2] = width;
    out_pairs[count * 2 + 1] = height;
    ++count;
  }
  return count;
}

}  // namespace

extern "C" int32_t tabbridge_resolution_option_count(int32_t native_width,
                                                     int32_t native_height) {
  if (native_width <= 0 || native_height <= 0) {
    return TABBRIDGE_RESOLUTION_INVALID_METRICS;
  }
  int32_t pairs[TABBRIDGE_RESOLUTION_MAX_OPTIONS * 2] = {0};
  return Generate(native_width, native_height, pairs);
}

extern "C" int64_t tabbridge_resolution_option(int32_t native_width,
                                               int32_t native_height,
                                               int32_t index) {
  if (native_width <= 0 || native_height <= 0 || index < 0) {
    return TABBRIDGE_RESOLUTION_INVALID_METRICS;
  }
  int32_t pairs[TABBRIDGE_RESOLUTION_MAX_OPTIONS * 2] = {0};
  const int32_t count = Generate(native_width, native_height, pairs);
  if (index >= count) {
    return TABBRIDGE_RESOLUTION_INVALID_METRICS;
  }
  return (static_cast<int64_t>(pairs[index * 2]) << 32) |
         static_cast<int64_t>(pairs[index * 2 + 1]);
}
