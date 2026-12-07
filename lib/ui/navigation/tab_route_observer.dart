import 'package:flutter/material.dart';

import 'package:phonolite_app/ui/navigation/menu_navigation_history.dart';

class TabRouteObserver extends MenuNavigationHistory {
  final ValueChanged<String?> onRouteChanged;
  final Set<String> notifyOnEntry;
  String? currentRouteName;

  /// The navigator's top route, updated synchronously on push and pop, before the route first builds.
  Route<dynamic>? currentRoute;

  TabRouteObserver({required this.onRouteChanged, this.notifyOnEntry = const {}});

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    super.didChangeTop(topRoute, previousTopRoute);

    currentRoute = topRoute;
    currentRouteName = topRoute.settings.name;
    if (notifyOnEntry.contains(currentRouteName)) {
      _notify(currentRouteName);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);

    _notifyAfterTransition(route, route, AnimationStatus.completed);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);

    _notifyAfterTransition(route, previousRoute, AnimationStatus.dismissed);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);

    _notifyAfterTransition(newRoute, newRoute, AnimationStatus.completed);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);

    _notify(previousRoute?.settings.name);
  }

  void _notify(String? routeName) {
    onRouteChanged(routeName);
  }

  void _notifyAfterTransition(
    Route<dynamic>? transitionRoute,
    Route<dynamic>? destination,
    AnimationStatus targetStatus,
  ) {
    final routeName = destination?.settings.name;
    final animation = transitionRoute is TransitionRoute<dynamic> ? transitionRoute.animation : null;

    if (animation == null || animation.status == targetStatus) {
      _notify(routeName);

      return;
    }

    late AnimationStatusListener listener;

    listener = (status) {
      if (status != targetStatus) {
        return;
      }

      animation.removeStatusListener(listener);
      // A closing menu or page can finish after another route has opened.
      if (identical(currentRoute, destination)) {
        _notify(routeName);
      }
    };
    animation.addStatusListener(listener);
  }
}
