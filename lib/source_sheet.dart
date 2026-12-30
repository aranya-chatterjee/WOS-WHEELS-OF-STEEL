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
                  leading: const Icon(Icons.play_circle_outline),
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
                          : '${player.chosen!.name} plays the best match',
                    ),
                    onSubmitted: (words) {
                      if (words.trim().isEmpty) return;
                      player.search(words.trim());
                      Navigator.pop(context);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  ),
);
