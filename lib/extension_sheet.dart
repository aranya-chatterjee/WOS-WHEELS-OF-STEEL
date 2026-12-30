import 'package:material_ui/material_ui.dart';

import 'desktop_none.dart' if (dart.library.io) 'desktop.dart';
import 'music/player.dart';

/// Walks the user through adding the browser extension.
Future<void> showExtensionSheet(BuildContext context, Player player) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => _ExtensionSheet(player: player),
);

class _ExtensionSheet extends StatefulWidget {
  const _ExtensionSheet({required this.player});
  final Player player;

  @override
  State<_ExtensionSheet> createState() => _ExtensionSheetState();
}

class _ExtensionSheetState extends State<_ExtensionSheet> {
  String? _folder, _problem;

  Future<void> _unpack() async {
    try {
      final folder = await unpackExtension();
      if (mounted) setState(() => _folder = folder);
    } catch (_) {
      if (mounted) setState(() => _problem = "Couldn't save the extension on this computer.");
    }
  }

  static const _text = TextStyle(fontSize: 16, height: 1.45);

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: ListenableBuilder(
        listenable: widget.player,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.player.offerExtension ? 'See what plays next' : "You're connected",
              style: const TextStyle(fontFamily: 'BagelFatOne', fontSize: 24),
            ),
            const SizedBox(height: 8),
            if (widget.player.offerExtension) ...[
              const Text(
                'A small extension for Chrome, Edge or Brave shows your YouTube Music queue on '
                'the deck. It only talks to this app, on this computer.',
                style: _text,
              ),
              const SizedBox(height: 14),
              FilledButton(onPressed: _unpack, child: const Text('Save the extension')),
              if (_problem != null) Text(_problem!, style: _text),
              const SizedBox(height: 14),
              const Text('1. In your browser, go to chrome://extensions', style: _text),
              const Text('2. Turn on Developer mode', style: _text),
              Text(
                '3. Choose Load unpacked and pick '
                '${_folder ?? 'the "Wheels of Steel extension" folder'}',
                style: _text,
              ),
              const Text('4. Reload YouTube Music and play a song', style: _text),
            ] else
              const Text('Your YouTube Music queue is on the deck.', style: _text),
          ],
        ),
      ),
    ),
  );
}
