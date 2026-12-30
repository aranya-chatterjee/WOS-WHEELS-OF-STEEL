import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'music/player.dart';

/// Where the user picks the music app to play from.
Future<void> showSourceSheet(BuildContext context, Player player) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => ListenableBuilder(
    listenable: player,
    builder: (context, _) => SafeArea(
      child: Padding(
        // Keeps the search box above the keyboard.
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom + 12),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text('Play from', style: TextStyle(fontFamily: 'BagelFatOne', fontSize: 24)),
              ),
              for (final s in player.sources)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: Text(s.name),
                  subtitle: s.installed ? null : const Text('Not installed. Tap to get it'),
                  leading: Icon(s.installed ? Icons.play_circle_outline : Icons.download_outlined),
                  trailing: player.chosen?.id == s.id ? const Icon(Icons.check) : null,
                  onTap: () {
                    player.choose(s);
                    Navigator.pop(context);
                  },
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: const Text("Whatever's playing"),
                leading: const Icon(Icons.shuffle),
                trailing: player.chosen == null ? const Icon(Icons.check) : null,
                onTap: () {
                  player.choose(null);
                  Navigator.pop(context);
                },
              ),
              if (player.canSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                  child: TextField(
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.search),
                      labelText: 'Play a song, artist or album',
                      helperText: player.chosen == null
                          ? null
                          : 'Searches in ${player.chosen!.name}',
                    ),
                    onSubmitted: (words) {
                      if (words.trim().isEmpty) return;
                      player.search(words.trim());
                      Navigator.pop(context);
                    },
                  ),
                ),
              if (!player.isDemo) _ReportButton(player: player),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// Copies what the music apps share with us, to paste into a bug report.
class _ReportButton extends StatelessWidget {
  const _ReportButton({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: TextButton(
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context), navigator = Navigator.of(context);
        final report = await player.report();
        if (report != null) await Clipboard.setData(ClipboardData(text: report));
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              report == null
                  ? 'There are no details to copy on this device yet.'
                  : 'Copied. It lists your phone and music apps, but no songs.',
            ),
          ),
        );
      },
      child: const Text('Something not working? Copy details'),
    ),
  );
}
