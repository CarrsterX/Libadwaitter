import 'package:adwaitter_icons/adwaitter_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:libadwaitter/libadwaitter.dart';

import '../../l10n/generated/app_localizations.dart';

const List<AdwMediaTrack> _demoTracks = [
  AdwMediaTrack(
    id: '/org/libadwaitter/track/0',
    title: 'Aurora Borealis',
    artist: 'GNOME Soundscape',
    album: 'Adwaita Sessions',
    duration: Duration(minutes: 3, seconds: 42),
  ),
  AdwMediaTrack(
    id: '/org/libadwaitter/track/1',
    title: 'Wayland Drift',
    artist: 'Libadwaitter Ensemble',
    album: 'Adwaita Sessions',
    duration: Duration(minutes: 4, seconds: 15),
  ),
  AdwMediaTrack(
    id: '/org/libadwaitter/track/2',
    title: 'Symbolic Echoes',
    artist: 'Desktop Collective',
    album: 'Open Standards',
    duration: Duration(minutes: 2, seconds: 58),
  ),
];

const AdwMediaPlayerConfig _demoMediaConfig = AdwMediaPlayerConfig(
  icons: AdwMediaPlayerIcons(
    playIcon: AdwIcon(AdwIcons.media_playback_start_symbolic, size: 18),
    pauseIcon: AdwIcon(AdwIcons.media_playback_pause_symbolic, size: 18),
    stopIcon: AdwIcon(AdwIcons.media_playback_stop_symbolic, size: 16),
    nextIcon: AdwIcon(AdwIcons.media_skip_forward_symbolic, size: 16),
    previousIcon: AdwIcon(AdwIcons.media_skip_backward_symbolic, size: 16),
    shuffleIcon: AdwIcon(AdwIcons.media_playlist_shuffle_symbolic, size: 16),
    repeatNoneIcon: AdwIcon(AdwIcons.media_playlist_repeat_symbolic, size: 16),
    repeatPlaylistIcon:
        AdwIcon(AdwIcons.media_playlist_repeat_symbolic, size: 16),
    repeatTrackIcon:
        AdwIcon(AdwIcons.media_playlist_repeat_song_symbolic, size: 16),
    volumeHighIcon: AdwIcon(AdwIcons.audio_volume_high_symbolic, size: 16),
    volumeMutedIcon: AdwIcon(AdwIcons.audio_volume_muted_symbolic, size: 16),
    queueIcon: AdwIcon(AdwIcons.view_list_symbolic, size: 16),
    backIcon: AdwIcon(AdwIcons.go_previous_symbolic, size: 16),
    closeIcon: AdwIcon(AdwIcons.window_close_symbolic, size: 16),
    menuIcon: AdwIcon(AdwIcons.open_menu_symbolic, size: 16),
    artworkPlaceholderIcon: AdwIcon(AdwIcons.audio_x_generic_symbolic),
  ),
);

class MediaPlayerPage extends StatefulWidget {
  const MediaPlayerPage({super.key});

  @override
  State<MediaPlayerPage> createState() => _MediaPlayerPageState();
}

class _MediaPlayerPageState extends State<MediaPlayerPage> {
  late final AdwMediaPlayerController _controller;
  final List<String> _commandLog = <String>[];
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    _controller = AdwMediaPlayerController(
      config: _demoMediaConfig,
      initialTracks: _demoTracks,
      initialPosition: const Duration(seconds: 42),
    )..onSystemCommand = _logSystemCommand;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _logSystemCommand(AdwMediaCommand command) {
    if (!mounted) return;
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final label = switch (command.type) {
      AdwMediaCommandType.play => 'System → Play',
      AdwMediaCommandType.pause => 'System → Pause',
      AdwMediaCommandType.playPause => 'System → PlayPause',
      AdwMediaCommandType.stop => 'System → Stop',
      AdwMediaCommandType.next => 'System → Next',
      AdwMediaCommandType.previous => 'System → Previous',
      AdwMediaCommandType.seek =>
        'System → Seek (${(command.offset ?? Duration.zero).inSeconds}s)',
      AdwMediaCommandType.setPosition =>
        'System → SetPosition (${formatAdwDuration(command.position ?? Duration.zero)})',
      AdwMediaCommandType.setLoopMode =>
        'System → Loop (${command.loopMode?.name ?? 'none'})',
      AdwMediaCommandType.setShuffle =>
        'System → Shuffle (${(command.shuffle ?? false) ? 'On' : 'Off'})',
      AdwMediaCommandType.raise => 'System → Raise Window',
      AdwMediaCommandType.quit => 'System → Quit',
    };
    setState(() {
      _commandLog.insert(0, '[$ts] $label');
      if (_commandLog.length > 10) {
        _commandLog.removeLast();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = AdwTheme.of(context);

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final track = _controller.currentTrack;

        return AdwMediaPlayerSheet(
          controller: _controller,
          config: _demoMediaConfig.copyWith(
            labels: AdwMediaPlayerLabels(
              defaultTitle: AppLocalizations.of(context)!.pageMediaPlayer,
              noTrackPlaying: AppLocalizations.of(context)!.mpNoTrackPlaying,
              emptyTitle: AppLocalizations.of(context)!.mpEmptyTitle,
              emptyDescription:
                  AppLocalizations.of(context)!.mpEmptyDescription,
              queueTitle: AppLocalizations.of(context)!.mpQueueTitle,
              queueEmpty: AppLocalizations.of(context)!.mpQueueEmpty,
            ),
          ),
          open: _sheetOpen,
          onOpenChanged: (open) => setState(() => _sheetOpen = open),
          content: AdwPreferencesPage(
            children: [
              AdwStatusPage(
                icon:
                    const AdwIcon(AdwIcons.audio_x_generic_symbolic, size: 128),
                title: Text(AppLocalizations.of(context)!.pageMediaPlayer),
                description:
                    Text(AppLocalizations.of(context)!.mediaPlayerDesc),
                child: Center(
                  child: AdwButton.pill(
                    onPressed: () => setState(() => _sheetOpen = true),
                    child: Text(
                        AppLocalizations.of(context)!.mediaExpandNowPlaying),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AdwPreferencesGroup(
                title: Text(AppLocalizations.of(context)!.mediaSystemBridge),
                children: [
                  AdwActionRow(
                    title:
                        Text(AppLocalizations.of(context)!.mediaPlaybackStatus),
                    subtitle: Text(
                      switch (_controller.status) {
                        AdwPlaybackStatus.playing =>
                          AppLocalizations.of(context)!.mediaPlaying,
                        AdwPlaybackStatus.paused =>
                          AppLocalizations.of(context)!.mediaPaused,
                        AdwPlaybackStatus.stopped =>
                          AppLocalizations.of(context)!.mediaStopped,
                      },
                    ),
                  ),
                  AdwActionRow(
                    title: Text(AppLocalizations.of(context)!.mediaActiveTrack),
                    subtitle: Text(
                      track != null
                          ? '${track.title} — ${track.artist ?? ''}'
                          : AppLocalizations.of(context)!.mediaNone,
                    ),
                  ),
                  AdwActionRow(
                    title: Text(AppLocalizations.of(context)!.mediaLoopShuffle),
                    subtitle: Text(
                      'Loop: ${_controller.loopMode.name}  •  Shuffle: ${_controller.shuffle ? 'On' : 'Off'}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AdwPreferencesGroup(
                title:
                    Text(AppLocalizations.of(context)!.mediaReceivedCommands),
                description: Text(
                  AppLocalizations.of(context)!.mediaReceivedCommandsDesc,
                ),
                headerSuffix: _commandLog.isNotEmpty
                    ? AdwButton.flat(
                        onPressed: () => setState(_commandLog.clear),
                        child: Text(AppLocalizations.of(context)!.commonClear),
                      )
                    : null,
                children: _commandLog.isEmpty
                    ? [
                        AdwActionRow(
                          title: Text(
                            AppLocalizations.of(context)!.mediaNoCommands,
                            style: theme.typography.body.copyWith(
                              color: theme.colors.windowForeground
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ]
                    : _commandLog
                        .map((entry) => AdwActionRow(title: Text(entry)))
                        .toList(growable: false),
              ),
            ],
          ),
        );
      },
    );
  }
}
