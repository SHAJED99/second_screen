// The reachability watcher's changes, for native consumers.
//
// Internal: the connection manager (INT-01) turns these into connection
// events. There is one watcher and one snapshot, so a caller of this and a
// caller of tabbridge_reachability_poll share it — the app uses one or the
// other, never both.

#ifndef TABBRIDGE_REACHABILITY_INTERNAL_H_
#define TABBRIDGE_REACHABILITY_INTERNAL_H_

#include <string>
#include <utility>
#include <vector>

namespace tabbridge {

// (serial, Dart `Reachability` name), one per device that moved.
using ReachabilityChanges = std::vector<std::pair<std::string, std::string>>;

using DeviceStates = std::vector<std::pair<std::string, std::string>>;

// Return the adb states behind this poll so the manager settles each link
// from the same snapshot as its presence. A failed poll leaves history intact.
bool PollReachabilityChanges(ReachabilityChanges* changes, DeviceStates* states);

}  // namespace tabbridge

#endif  // TABBRIDGE_REACHABILITY_INTERNAL_H_
