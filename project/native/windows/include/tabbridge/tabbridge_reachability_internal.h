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

// Every change since the previous poll. False only when adb could not be
// run; the snapshot is then left untouched.
bool PollReachabilityChanges(ReachabilityChanges* changes);

}  // namespace tabbridge

#endif  // TABBRIDGE_REACHABILITY_INTERNAL_H_
