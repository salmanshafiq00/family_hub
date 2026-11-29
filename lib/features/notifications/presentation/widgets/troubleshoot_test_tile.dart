import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:flutter/material.dart';

/// One row of the Troubleshoot page: a title, what it proves, and a Run
/// button (NS-05).
///
/// [onRun] returns the message to show (a snackbar), or `null` when the
/// action showed its own feedback. A thrown error becomes the localized
/// "could not run the test" text, so a failing platform call is never silent.
class TroubleshootTestTile extends StatefulWidget {
  const TroubleshootTestTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onRun,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Future<String?> Function() onRun;

  @override
  State<TroubleshootTestTile> createState() => _TroubleshootTestTileState();
}

class _TroubleshootTestTileState extends State<TroubleshootTestTile> {
  bool _running = false;

  Future<void> _run() async {
    if (_running) return;
    setState(() => _running = true);
    String? message;
    try {
      message = await widget.onRun();
    } on Object {
      if (mounted) message = context.l10n.notificationTestFailed;
    }
    if (!mounted) return;
    setState(() => _running = false);
    if (message != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 56,
    leading: Icon(widget.icon),
    title: Text(widget.title),
    subtitle: Text(widget.subtitle),
    trailing: _running
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.play_arrow_rounded),
    onTap: _running ? null : _run,
  );
}
