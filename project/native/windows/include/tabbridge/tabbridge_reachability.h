// BE-10 — the reachability watcher (R-07, ADR §5 axis B).
//
// Reachability is volatile and changes without being asked, so it is watched
// rather than read. The watcher keeps the last snapshot and reports only what
// moved since, which is what SH-04's `reachability.changed` event carries.
//
// Delivered by polling, over the D-11 call-return boundary: the caller asks
// for changes, native answers. That keeps native threads from ever calling
// into Dart, which D-11 does not define.
//
// Mapping, from q14's event table:
//
//   listed by `adb devices` over USB, in any state   usbPresent    usb_attached
//   seen in `adb mdns services`, not connected       discoverable  mdns_seen
//   connected over Wi-Fi and in the "device" state   reachable
//   none of the above                                unreachable
//
// A device on USB is usbPresent whether or not it is authorised: presence and
// trust are different axes (ADR N1).

#ifndef TABBRIDGE_REACHABILITY_H_
#define TABBRIDGE_REACHABILITY_H_

#include "tabbridge/tabbridge_json.h"
#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
extern "C" {
#endif

// Every reachability change since the previous call, as a JSON array:
//
//   [{"serial":"...","reachability":"usbPresent"}]
//
// Values are the Dart `Reachability` names, per SH-04's enum rule. The first
// call reports everything present, since everything starts unreachable. A
// device that has gone is reported once as "unreachable" and then forgotten.
//
// "[]" when nothing moved. NULL only when adb could not be run; the snapshot
// is left untouched, so a failed poll never reports devices as gone.
//
// Caller frees with tabbridge_free_string.
TABBRIDGE_API char* tabbridge_reachability_poll(void);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_REACHABILITY_H_
