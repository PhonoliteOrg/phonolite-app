import 'package:flutter/material.dart';

import 'package:phonolite_app/application/app/app_controller.dart';
import 'package:phonolite_app/ui/features/playback/widgets/components/desktop_playback_layout.dart';
import 'package:phonolite_app/ui/features/playback/widgets/now_playing_bar.dart';
import 'package:phonolite_app/ui/shared/design_system/layout/obsidian_scale.dart';
import 'package:phonolite_app/ui/shared/design_system/layout/responsive_breakpoints.dart';
import 'package:phonolite_app/ui/shell/navigation/app_bottom_navigation.dart';
import 'package:phonolite_app/ui/shell/navigation/app_side_navigation.dart';
import 'package:phonolite_app/ui/shell/playback_content_inset.dart';

class AdaptiveScaffold extends StatelessWidget {
  static const double _nowPlayingPadding = 22;
  static const _playbackChromeDuration = Duration(milliseconds: 140);

  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget page;
  final PlaybackState playbackState;
  final VoidCallback onOpenAlbum;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final VoidCallback onStop;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration> onSeekPreview;
  final ShuffleModeChanged onShuffleChanged;
  final VoidCallback onToggleRepeat;
  final ValueChanged<StreamMode> onStreamModeChanged;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleLike;
  final bool hidePlaybackChrome;
  final VoidCallback? onPlaybackChromeHidden;

  const AdaptiveScaffold({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.page,
    required this.playbackState,
    required this.onOpenAlbum,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrev,
    required this.onStop,
    required this.onSeek,
    required this.onSeekPreview,
    required this.onShuffleChanged,
    required this.onToggleRepeat,
    required this.onStreamModeChanged,
    required this.onVolumeChanged,
    required this.onToggleMute,
    required this.onToggleLike,
    this.hidePlaybackChrome = false,
    this.onPlaybackChromeHidden,
  });

  @override
  Widget build(BuildContext context) {
    final scale = ObsidianScale.of(context);

    double s(double value) => value * scale;

    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final screenWidth = size.width;
    final layoutMode = obsidianLayoutModeOf(context);
    final isWide = layoutMode != ObsidianLayoutMode.compact;
    final compactPlayer = layoutMode == ObsidianLayoutMode.narrow;

    final platform = Theme.of(context).platform;
    final touchPlayer = switch (platform) {
      TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => true,
      _ => false,
    };
    final edgeToEdge = platform == TargetPlatform.iOS;
    final topEdgeToEdge = edgeToEdge || platform == TargetPlatform.android;

    final playerWidth = screenWidth - (isWide ? AppSideNavigation.widthFor(context) : 0);
    final desktopLayout = DesktopPlaybackLayout.supports(platform)
        ? DesktopPlaybackLayout.resolve(availableSize: Size(playerWidth, size.height - padding.vertical))
        : null;
    final nowPlayingHeight = NowPlayingBar.heightForWidth(
      playerWidth,
      compact: compactPlayer,
      touchTargets: touchPlayer,
    );
    final playbackInset = isWide
        ? desktopLayout?.height ?? nowPlayingHeight + s(_nowPlayingPadding)
        : NowPlayingMiniBar.heightOf(context) + s(12);
    final navPad = AppBottomNavigation.height + padding.bottom;
    final navigationInset = edgeToEdge ? (isWide ? padding.bottom : navPad) : 0.0;

    final player = isWide
        ? NowPlayingBar(
            state: playbackState,
            onOpenAlbum: onOpenAlbum,
            onPlayPause: onPlayPause,
            onNext: onNext,
            onPrev: onPrev,
            onStop: onStop,
            onSeek: onSeek,
            onSeekPreview: onSeekPreview,
            onShuffleChanged: onShuffleChanged,
            onToggleRepeat: onToggleRepeat,
            onStreamModeChanged: onStreamModeChanged,
            onVolumeChanged: onVolumeChanged,
            onToggleMute: onToggleMute,
            onToggleLike: onToggleLike,
            compact: compactPlayer,
            touchTargets: touchPlayer,
            desktopLayout: desktopLayout,
          )
        : NowPlayingMiniBar(
            state: playbackState,
            onOpenAlbum: onOpenAlbum,
            onPlayPause: onPlayPause,
            onNext: onNext,
            onExpand: () => showNowPlayingExpandedSheet(context, onOpenAlbum: onOpenAlbum),
          );

    return TweenAnimationBuilder<double>(
      tween: Tween(end: hidePlaybackChrome ? 0 : 1),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : _playbackChromeDuration,
      curve: Curves.easeInOutCubic,
      child: player,
      builder: (context, visibility, child) {
        final onHidden = onPlaybackChromeHidden;
        if (visibility == 0 && hidePlaybackChrome && onHidden != null) {
          // The caller can navigate once the frame with the fully hidden player has painted.
          WidgetsBinding.instance.addPostFrameCallback((_) => onHidden());
        }

        // Mobile content can scroll behind system UI. Update the playback clearance with the bar.
        final pageContent = MediaQuery.removePadding(
          context: context,
          removeTop: topEdgeToEdge,
          removeBottom: true,
          child: SafeArea(
            bottom: false,
            child: PlaybackContentInset(
              top: topEdgeToEdge ? padding.top : 0,
              bottom: navigationInset + playbackInset * visibility,
              child: page,
            ),
          ),
        );

        final content = Stack(
          children: [
            Positioned.fill(bottom: isWide || edgeToEdge ? 0 : navPad, child: pageContent),
            if (visibility > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: isWide ? navigationInset : navPad,
                child: IgnorePointer(
                  ignoring: hidePlaybackChrome,
                  child: ExcludeFocus(
                    excluding: hidePlaybackChrome,
                    child: ExcludeSemantics(
                      excluding: hidePlaybackChrome,
                      child: Opacity(
                        opacity: visibility,
                        child: Transform.translate(offset: Offset(0, s(12) * (1 - visibility)), child: child),
                      ),
                    ),
                  ),
                ),
              ),
            if (!isWide)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AppBottomNavigation(
                  destinations: destinations,
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onDestinationSelected,
                ),
              ),
          ],
        );

        return Scaffold(
          body: isWide
              ? Row(
                  children: [
                    AppSideNavigation(
                      destinations: destinations,
                      selectedIndex: selectedIndex,
                      onDestinationSelected: onDestinationSelected,
                    ),
                    Expanded(child: content),
                  ],
                )
              : content,
        );
      },
    );
  }
}
