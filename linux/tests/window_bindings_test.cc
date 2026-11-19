#include "runner/bootstrap/window_bindings.h"

#include <string>
#include <vector>

namespace {
using Calls = std::vector<std::string>;

struct Channel {
  Calls& calls;
  const char* name;
  void detach() {
    calls.emplace_back(name);
  }
};

Calls release(phonolite::WindowBindings bindings) {
  Calls calls;
  Channel constraints{calls, "constraints"};
  Channel directories{calls, "directories"};
  bindings.release(
      constraints, directories, [&](unsigned long id) { calls.push_back("view:" + std::to_string(id)); },
      [&](unsigned long id) { calls.push_back("window:" + std::to_string(id)); },
      [&] { calls.emplace_back("engine"); });
  return calls;
}
} // namespace

int main() {
  const Calls full{"constraints", "directories", "view:1", "view:2", "window:3", "engine"};
  const Calls partial{"constraints", "directories", "window:3", "engine"};
  return release({1, 2, 3}) == full && release({0, 0, 3}) == partial ? 0 : 1;
}
