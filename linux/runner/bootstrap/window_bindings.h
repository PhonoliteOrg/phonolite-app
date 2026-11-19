#ifndef PHONOLITE_RUNNER_BOOTSTRAP_WINDOW_BINDINGS_H_
#define PHONOLITE_RUNNER_BOOTSTRAP_WINDOW_BINDINGS_H_

namespace phonolite {

// GTK signal IDs belong to one window. Zero means that registration has not happened yet.
struct WindowBindings {
  unsigned long first_frame = 0;
  unsigned long view_destroy = 0;
  unsigned long window_destroy = 0;

  template <typename Constraints, typename Directories, typename DisconnectView, typename DisconnectWindow,
            typename ReleaseEngine>
  void release(Constraints& constraints, Directories& directories, DisconnectView disconnect_view,
               DisconnectWindow disconnect_window, ReleaseEngine release_engine) {
    constraints.detach();
    directories.detach();
    if (first_frame != 0)
      disconnect_view(first_frame);
    if (view_destroy != 0)
      disconnect_view(view_destroy);
    if (window_destroy != 0)
      disconnect_window(window_destroy);
    release_engine();
  }
};

} // namespace phonolite

#endif // PHONOLITE_RUNNER_BOOTSTRAP_WINDOW_BINDINGS_H_
