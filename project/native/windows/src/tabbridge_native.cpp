// TabBridge native boundary — Windows implementation.
// OPS-03: one no-op symbol. Nothing else belongs in this file.

#include "tabbridge/tabbridge_native.h"

extern "C" int32_t tabbridge_probe(void) { return TABBRIDGE_PROBE_OK; }
