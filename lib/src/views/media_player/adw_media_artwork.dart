import 'package:adwaitter/adwaitter.dart';
import 'package:flutter/widgets.dart';

import 'adw_media_player_config.dart';
import 'adw_media_track.dart';

/// Atomic album/track artwork widget with rounded corners and fallback icon.
///
/// {@category Universal Views}
class AdwMediaArtwork extends StatelessWidget {
  final AdwMediaTrack? track;
  final double size;
  final double borderRadius;
  final AdwMediaPlayerIcons icons;

  const AdwMediaArtwork({
    super.key,
    this.track,
    this.size = 48.0,
    this.borderRadius = 10.0,
    this.icons = const AdwMediaPlayerIcons(),
  });

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);
    final artwork = track?.artwork;

    final fallbackIcon = IconTheme(
      data: IconThemeData(
        color: theme.colors.accentColor,
        size: size * 0.48,
      ),
      child: Center(
        child: icons.resolveArtworkPlaceholder(
          context,
          size: size * 0.48,
          color: theme.colors.accentColor,
        ),
      ),
    );

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colors.accentColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: artwork != null
          ? Image(
              image: artwork,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => fallbackIcon,
            )
          : fallbackIcon,
    );
  }
}
