import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app/theme.dart';
import 'platform/updates.dart';

/// Share the project link and the newest installer.
void showShare(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const ShareDialog());

class ShareDialog extends StatefulWidget {
  const ShareDialog({super.key});
  @override
  State<ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<ShareDialog> {
  String status = 'The link always downloads the latest version.';

  Future<void> copy(String text, String done) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      done = 'Windows is using the clipboard. Try again.';
    }
    if (mounted) setState(() => status = done);
  }

  Future<void> open(String url) async {
    final opened = await openLink(url);
    if (mounted && !opened) {
      setState(() => status = 'Could not open it. Copy the message instead.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Uri.encodeComponent(shareMessage);
    return AlertDialog(
      scrollable: true,
      title: const Text('Share TabBridge'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: const AspectRatio(
                aspectRatio: 2,
                child: Image(
                  image: AssetImage('assets/thumbnail.png'),
                  semanticLabel: 'TabBridge on a monitor and a phone',
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => copy(shareMessage, 'Message copied.'),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copy message'),
                ),
                TextButton.icon(
                  onPressed: () => copy(downloadUrl, 'Download link copied.'),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Copy download link'),
                ),
                TextButton(
                  onPressed: () => open('https://wa.me/?text=$text'),
                  child: const Text('WhatsApp'),
                ),
                TextButton(
                  onPressed: () => open(
                    'https://t.me/share/url?url=${Uri.encodeComponent(projectUrl)}'
                    '&text=${Uri.encodeComponent('Download for Windows: $downloadUrl')}',
                  ),
                  child: const Text('Telegram'),
                ),
                TextButton(
                  onPressed: () => open('mailto:?subject=TabBridge&body=$text'),
                  child: const Text('Email'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(status),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Check for a new version, then download and install it.
void showUpdate(BuildContext context, Updates u) {
  // Keep the reason of a failed update visible.
  if (!u.available || u.error.isEmpty) u.check();
  showDialog<void>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: u,
      builder: (_, _) => AlertDialog(
        title: Text(
          u.available ? 'Update to v${u.latest}' : 'TabBridge v$appVersion',
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(switch (u.phase) {
                UpdatePhase.checking => 'Checking for updates…',
                UpdatePhase.current => 'You have the latest version.',
                UpdatePhase.available =>
                  'You have v$appVersion. TabBridge ends any phone session, '
                      'closes, and opens the installer.',
                UpdatePhase.downloading =>
                  'Downloading… ${(u.progress * 100).round()}%',
                UpdatePhase.installing => 'Opening the installer…',
                UpdatePhase.idle => 'No update information yet.',
              }),
              if (u.working) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: u.phase == UpdatePhase.downloading && u.progress > 0
                      ? u.progress
                      : null,
                ),
              ],
              if (u.error.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  u.error,
                  style: UsbTheme.text.copyWith(color: UsbTheme.warning),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => openLink('$projectUrl/releases/latest'),
            child: const Text("What's new"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(u.phase == UpdatePhase.downloading ? 'Hide' : 'Close'),
          ),
          if (u.available && u.error.isNotEmpty)
            TextButton(onPressed: u.check, child: const Text('Check again')),
          if (u.available)
            FilledButton(
              onPressed: u.working ? null : u.install,
              child: const Text('Update now'),
            )
          else if (!u.working)
            FilledButton(onPressed: u.check, child: const Text('Check again')),
        ],
      ),
    ),
  );
}
