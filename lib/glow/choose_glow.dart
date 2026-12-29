import 'package:material_ui/material_ui.dart';

import '../deck/deck_style.dart';
import '../style_store.dart';
import 'beat_feed.dart';

/// Changes the glow, first asking to hear the music where that's needed.
Future<void> chooseGlow(
  BuildContext context,
  StyleStore store,
  SystemBeats? beats,
  GlowMode mode,
) async {
  if (mode != GlowMode.beat || beats == null || !beats.asksFirst) {
    store.choose(glow: mode);
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Glow with the beat'),
      content: const Text(
        'To find the beat, Wheels of Steel needs to hear the music your phone is playing. '
        'Android asks for this as "record audio", but the app never uses the microphone, '
        'and never records or sends any sound.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continue')),
      ],
    ),
  );
  if (go != true) return;
  var allowed = false;
  try {
    allowed = await beats.requestAccess();
  } catch (_) {
    // Treated as a no.
  }
  if (allowed) {
    store.choose(glow: GlowMode.beat);
  } else {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          "The glow can't follow the beat without that permission. "
          'You can allow it in Android Settings.',
        ),
      ),
    );
  }
}
