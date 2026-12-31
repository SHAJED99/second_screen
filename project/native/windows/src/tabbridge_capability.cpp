#include "tabbridge/tabbridge_capability.h"

namespace {

// ADR §5: UHID works on any live transport; AOA is USB-only.
bool CarriesAnyTransport(int32_t transport) {
  return transport == TABBRIDGE_TRANSPORT_USB ||
         transport == TABBRIDGE_TRANSPORT_WIFI ||
         transport == TABBRIDGE_TRANSPORT_BOTH;
}

bool CarriesUsb(int32_t transport) {
  return transport == TABBRIDGE_TRANSPORT_USB ||
         transport == TABBRIDGE_TRANSPORT_BOTH;
}

int32_t Pack(int32_t path, int32_t reason) {
  return (reason << 8) | path;
}

// Why Mode 2 is unavailable, once both paths have been ruled out.
//
// One value has to be chosen, so the order is by what the user can act on:
// connect first, then wait for the probe, then plug in, then fix the host,
// and only then the dead end. BE-08 reports the full set; this is the single
// most useful thing to say.
int32_t ReasonNoPath(int32_t uhid, int32_t aoa, int32_t transport) {
  if (!CarriesAnyTransport(transport)) {
    return TABBRIDGE_REASON_NOT_CONNECTED;
  }
  if (uhid == TABBRIDGE_UHID_UNKNOWN || aoa == TABBRIDGE_AOA_UNKNOWN) {
    return TABBRIDGE_REASON_CAPABILITIES_UNKNOWN;
  }
  if (aoa == TABBRIDGE_AOA_AVAILABLE) {
    // Available but unreachable: AOA needs USB and this is Wi-Fi. D-04 accepts
    // a wireless-incapable Mode 2; the user is told plugging in would work.
    return TABBRIDGE_REASON_USB_REQUIRED;
  }
  if (aoa == TABBRIDGE_AOA_NO_HOST_DRIVER) {
    return TABBRIDGE_REASON_NO_HOST_USB_DRIVER;
  }
  return TABBRIDGE_REASON_AOA_UNSUPPORTED;
}

bool ValidUhid(int32_t v) {
  return v >= TABBRIDGE_UHID_UNKNOWN && v <= TABBRIDGE_UHID_DENIED_POLICY;
}

bool ValidAoa(int32_t v) {
  return v >= TABBRIDGE_AOA_UNKNOWN && v <= TABBRIDGE_AOA_UNSUPPORTED;
}

bool ValidTransport(int32_t v) {
  return v >= TABBRIDGE_TRANSPORT_NONE && v <= TABBRIDGE_TRANSPORT_FAILED;
}

}  // namespace

extern "C" int32_t tabbridge_select_mode2_path(int32_t uhid, int32_t aoa,
                                               int32_t transport) {
  if (!ValidUhid(uhid) || !ValidAoa(aoa) || !ValidTransport(transport)) {
    return TABBRIDGE_CAPABILITY_INVALID_INPUT;
  }

  if (uhid == TABBRIDGE_UHID_AVAILABLE && CarriesAnyTransport(transport)) {
    return Pack(TABBRIDGE_MODE2_PATH_UHID, TABBRIDGE_REASON_NONE);
  }
  if (aoa == TABBRIDGE_AOA_AVAILABLE && CarriesUsb(transport)) {
    return Pack(TABBRIDGE_MODE2_PATH_AOA, TABBRIDGE_REASON_NONE);
  }
  return Pack(TABBRIDGE_MODE2_PATH_NONE, ReasonNoPath(uhid, aoa, transport));
}

namespace {

int64_t ReasonBit(int32_t reason) { return int64_t{1} << (reason + 8); }

bool ValidRenderer(int32_t v) {
  return v == TABBRIDGE_RENDERER_NONE || v == TABBRIDGE_RENDERER_APK;
}

bool ValidDisplayDriver(int32_t v) {
  return v == TABBRIDGE_DISPLAY_DRIVER_ABSENT ||
         v == TABBRIDGE_DISPLAY_DRIVER_INSTALLED;
}

}  // namespace

extern "C" int64_t tabbridge_derive_availability(int32_t uhid, int32_t aoa,
                                                 int32_t renderer,
                                                 int32_t display_driver,
                                                 int32_t transport) {
  if (!ValidUhid(uhid) || !ValidAoa(aoa) || !ValidRenderer(renderer) ||
      !ValidDisplayDriver(display_driver) || !ValidTransport(transport)) {
    return TABBRIDGE_CAPABILITY_INVALID_INPUT;
  }

  const bool live = CarriesAnyTransport(transport);

  // ADR §5, verbatim. No caching: N3 derives this every time.
  const bool mode2 = (uhid == TABBRIDGE_UHID_AVAILABLE && live) ||
                     (aoa == TABBRIDGE_AOA_AVAILABLE && CarriesUsb(transport));
  const bool mode1 = display_driver == TABBRIDGE_DISPLAY_DRIVER_INSTALLED &&
                     renderer == TABBRIDGE_RENDERER_APK && live;

  int64_t result = 0;
  if (mode1) result |= 1;
  if (mode2) result |= 2;

  // Every reason that actually holds, so the UI can explain both modes at
  // once rather than re-deriving per mode.
  if (!live) {
    result |= ReasonBit(TABBRIDGE_REASON_NOT_CONNECTED);
  }
  if (!mode1) {
    if (display_driver != TABBRIDGE_DISPLAY_DRIVER_INSTALLED) {
      result |= ReasonBit(TABBRIDGE_REASON_NO_DISPLAY_DRIVER);
    }
    if (renderer != TABBRIDGE_RENDERER_APK) {
      result |= ReasonBit(TABBRIDGE_REASON_NO_RENDERER);
    }
  }
  if (!mode2) {
    if (uhid == TABBRIDGE_UHID_UNKNOWN || aoa == TABBRIDGE_AOA_UNKNOWN) {
      result |= ReasonBit(TABBRIDGE_REASON_CAPABILITIES_UNKNOWN);
    }
    if (uhid == TABBRIDGE_UHID_DENIED_POLICY) {
      // Stated even when AOA also fails: R-06 requires OEM-denied UHID to be
      // distinguishable, and it is the reason the AOA path is being consulted.
      result |= ReasonBit(TABBRIDGE_REASON_UHID_DENIED_BY_POLICY);
    }
    if (aoa == TABBRIDGE_AOA_AVAILABLE && live && !CarriesUsb(transport)) {
      result |= ReasonBit(TABBRIDGE_REASON_USB_REQUIRED);
    }
    if (aoa == TABBRIDGE_AOA_NO_HOST_DRIVER) {
      result |= ReasonBit(TABBRIDGE_REASON_NO_HOST_USB_DRIVER);
    }
    if (aoa == TABBRIDGE_AOA_UNSUPPORTED &&
        uhid != TABBRIDGE_UHID_AVAILABLE) {
      result |= ReasonBit(TABBRIDGE_REASON_AOA_UNSUPPORTED);
    }
  }

  return result;
}
