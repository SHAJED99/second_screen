import 'dart:io' show exit;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'features/tray/tray_controller.dart';

import 'app/theme.dart';
import 'platform/updates.dart';
import 'platform/usb_session.dart';
import 'usb_share.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  await windowManager.setTitle('TabBridge USB');
  await windowManager.setMinimumSize(const Size(820, 610));
  await windowManager.setSize(const Size(990, 690));
  await windowManager.center();
  final s = Session(setup: args.contains('--setup'));
  final tray = TrayController(onExitRequested: s.stop);
  await tray.install();
  s.tray = tray;
  s.init();
  final updates = Updates()
    ..exitApp = () async {
      try {
        await tray.exit().timeout(const Duration(seconds: 15));
      } catch (_) {}
      // The installer is waiting, so never stay half closed.
      exit(0);
    };
  updates.init();
  runApp(Desktop(s, updates: updates));
}

class Desktop extends StatelessWidget {
  Desktop(this.s, {super.key, Updates? updates})
    : updates = updates ?? Updates();
  final Session s;
  final Updates updates;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: UsbTheme.dark(),
    home: ListenableBuilder(
      listenable: Listenable.merge([s, updates]),
      builder: (context, _) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 13),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.devices_rounded,
                        color: UsbTheme.mint,
                        size: 31,
                      ),
                      const SizedBox(width: 10),
                      label('TabBridge', 22, UsbTheme.white, true),
                      const SizedBox(width: 8),
                      label('v$appVersion', 12, UsbTheme.muted, false),
                      const SizedBox(width: 12),
                      if (updates.available)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                          ),
                          onPressed: () => showUpdate(context, updates),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: Text('Update to v${updates.latest}'),
                        )
                      else
                        TextButton.icon(
                          onPressed: () => showUpdate(context, updates),
                          icon: const Icon(Icons.update_rounded, size: 18),
                          label: const Text('Update'),
                        ),
                      TextButton.icon(
                        onPressed: () => showShare(context),
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Share'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Icon(
                              s.device.isEmpty
                                  ? Icons.usb_off_rounded
                                  : Icons.usb_rounded,
                              size: 19,
                              color: s.device.isEmpty
                                  ? UsbTheme.muted
                                  : UsbTheme.mint,
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                s.device.isEmpty
                                    ? 'USB disconnected'
                                    : s.device,
                                overflow: TextOverflow.ellipsis,
                                style: UsbTheme.text.copyWith(
                                  color: s.device.isEmpty
                                      ? UsbTheme.muted
                                      : UsbTheme.mint,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton(
                        tooltip: 'Settings',
                        onPressed: () => settings(context),
                        icon: const Icon(
                          Icons.settings_outlined,
                          color: UsbTheme.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (s.setup) setupPanel() else dashboard(),
                  if (s.error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: SelectableText(
                        s.error,
                        style: UsbTheme.text.copyWith(color: UsbTheme.warning),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        size: 16,
                        color: UsbTheme.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: label(
                          s.setup && !s.busy && s.error.isEmpty
                              ? 'Windows setup is complete. You can finish phone setup later.'
                              : s.busy && s.input
                              ? 'Press Ctrl + Alt + Space to return to Windows at any time.'
                              : s.busy
                              ? 'Closing this window keeps TabBridge in the system tray.'
                              : s.device.isEmpty
                              ? s.hint
                              : s.occupied && !s.busy
                              ? 'Another USB session is active. Close the phone viewer to switch.'
                              : s.input
                              ? 'Your phone keeps its own screen. Nothing is shared.'
                              : 'Close the phone viewer to end the session.',
                          13,
                          UsbTheme.muted,
                        ),
                      ),
                      if (!s.busy)
                        TextButton.icon(
                          onPressed: s.probe,
                          icon: const Icon(Icons.refresh, size: 17),
                          label: const Text('Refresh'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Widget label(
    String text,
    double size, [
    Color color = UsbTheme.white,
    bool strong = false,
  ]) => Text(
    text,
    style: UsbTheme.text.copyWith(
      fontSize: size,
      color: color,
      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
    ),
  );
  Widget card(Widget child) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: UsbTheme.panel,
      border: Border.all(color: UsbTheme.border),
      borderRadius: BorderRadius.circular(20),
    ),
    child: child,
  );
  void settings(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (_, _) => AlertDialog(
          scrollable: true,
          title: const Text('Settings'),
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Safe area'),
                  subtitle: Text(
                    s.safeArea
                        ? 'Fit the desktop around the camera cutout.'
                        : 'Full screen, including the camera area.',
                  ),
                  value: s.safeArea,
                  onChanged: s.setSafeArea,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Share copied text'),
                  subtitle: const Text(
                    'Copy on one device and paste on the other while connected.',
                  ),
                  value: s.clipboard,
                  onChanged: s.setClipboard,
                ),
                const Divider(),
                DropdownButtonFormField<String>(
                  key: ValueKey(s.scale),
                  initialValue: s.scale,
                  decoration: const InputDecoration(
                    labelText: 'Extend display scaling (DPI)',
                    helperText: 'Applies on connection, within Windows limits.',
                  ),
                  items: [
                    for (final option in Session.scales.entries)
                      DropdownMenuItem(
                        value: option.key,
                        child: Text(option.value),
                      ),
                  ],
                  onChanged: s.busy
                      ? null
                      : (v) {
                          if (v != null) s.change(() => s.scale = v);
                        },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('More split-screen ratios (beta)'),
                  subtitle: const Text(
                    'Uses an existing TabBridge MttVDD display if available. Otherwise uses Amyuni. Resets on exit.',
                  ),
                  value: s.useMtt,
                  onChanged: s.busy || s.setup || s.fitting
                      ? null
                      : (v) => s.change(() => s.useMtt = v),
                ),
                if (!s.setup && !s.useMtt) ...[
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fit split screen'),
                    subtitle: Text(
                      'Replaces the Amyuni modes 1360 x 768 and 1600 x 900 with '
                      '${s.paneWidths.join(" x 720 and ")} x 720. '
                      'Uses recent pane sizes or presets. Disconnect first. '
                      'Windows approval reloads the virtual display.',
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      FilledButton(
                        onPressed: s.busy || s.occupied || s.fitting
                            ? null
                            : () => s.fitPane(restore: false),
                        child: const Text('Apply modes'),
                      ),
                      TextButton(
                        onPressed: s.busy || s.occupied || s.fitting
                            ? null
                            : () => s.fitPane(restore: true),
                        child: const Text('Restore defaults'),
                      ),
                    ],
                  ),
                  if (s.fitStatus.isNotEmpty) Text(s.fitStatus),
                ],
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Start with Windows'),
                  subtitle: const Text('Open the dashboard at sign-in.'),
                  value: s.login,
                  onChanged: s.setLogin,
                ),
                const Divider(),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Automatic orientation'),
                  subtitle: Text(
                    'Extend follows your phone when it rotates. Mirror uses landscape.',
                  ),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('System tray'),
                  subtitle: Text(
                    'Close to hide. Right-click the tray icon to exit.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  Widget art() => SizedBox(
    height: 206,
    width: double.infinity,
    child: CustomPaint(painter: Devices(s.extend)),
  );
  Widget setupPanel() {
    final steps = [
      'Windows app installed',
      'USB phone authorized',
      'Android viewer installed',
      'Display driver ready',
    ];
    return card(
      Row(
        children: [
          Expanded(
            child: Column(
              children: [
                art(),
                label('One desktop, two screens', 20, UsbTheme.white, true),
                const SizedBox(height: 10),
                label('USB  /  Windows + Android', 14, UsbTheme.muted),
              ],
            ),
          ),
          const SizedBox(width: 32),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label(
                  s.done
                      ? s.occupied
                            ? 'Already streaming'
                            : 'Ready to connect'
                      : 'Set up TabBridge',
                  25,
                  UsbTheme.white,
                  true,
                ),
                const SizedBox(height: 12),
                label(
                  s.done
                      ? 'Choose your display mode to get started.'
                      : s.busy
                      ? s.state
                      : s.error.isNotEmpty
                      ? 'Resolve the issue below and try again.'
                      : s.hint,
                  14,
                  UsbTheme.muted,
                ),
                const SizedBox(height: 20),
                LinearProgressIndicator(
                  value: s.stage / 4,
                  color: UsbTheme.mint,
                  backgroundColor: UsbTheme.border,
                  borderRadius: BorderRadius.circular(5),
                ),
                for (int i = 0; i < 4; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Row(
                      children: [
                        Icon(
                          i < s.stage
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 20,
                          color: i <= s.stage ? UsbTheme.mint : UsbTheme.muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: label(
                            steps[i],
                            15,
                            i <= s.stage ? UsbTheme.white : UsbTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 22),
                label(
                  'The free Amyuni driver may show ads. Approve any prompts on your PC and phone.',
                  12,
                  UsbTheme.muted,
                ),
                const SizedBox(height: 14),
                if (s.done)
                  FilledButton(
                    onPressed: s.dashboard,
                    child: const Text('Open dashboard'),
                  )
                else if (!s.busy)
                  Wrap(
                    children: [
                      if (s.error.isNotEmpty)
                        FilledButton(
                          onPressed:
                              s.device.isEmpty || (s.occupied && !s.setup)
                              ? null
                              : s.start,
                          child: const Text('Retry'),
                        ),
                      TextButton(
                        onPressed: s.dashboard,
                        child: const Text('Connect later'),
                      ),
                    ],
                  )
                else
                  const LinearProgressIndicator(color: UsbTheme.mint),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget metric(String name, String value) => Expanded(
    child: Column(
      children: [
        label(value, 21, UsbTheme.white, true),
        const SizedBox(height: 4),
        Tooltip(
          message: switch (name) {
            'ACK · ms' =>
              'Median time from sending a frame to decoder acknowledgement',
            'Decoded FPS' =>
              'Frames decoded per second, before display refresh',
            _ => 'Video data transferred per second',
          },
          child: label(name, 12, UsbTheme.muted),
        ),
      ],
    ),
  );
  Widget choice(
    String title,
    List<String> items,
    int selected,
    void Function(int) pick,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      label(title, 13, UsbTheme.muted, true),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(
          color: UsbTheme.ink,
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (int i = 0; i < items.length; i++)
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: i == selected
                        ? UsbTheme.mint
                        : UsbTheme.muted,
                    disabledForegroundColor: i == selected
                        ? UsbTheme.mint
                        : UsbTheme.muted,
                    backgroundColor: i == selected
                        ? UsbTheme.selected
                        : UsbTheme.clear,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: s.busy ? null : () => s.change(() => pick(i)),
                  child: Text(items[i]),
                ),
              ),
          ],
        ),
      ),
    ],
  );
  Widget inputHelp() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (icon, text) in [
        (
          Icons.mouse_outlined,
          'Push the pointer past the ${s.side} edge of your desktop to use the phone.',
        ),
        (Icons.keyboard_return, 'Move back across the same edge to return.'),
        (Icons.keyboard_outlined, 'Ctrl + Alt + Space always returns.'),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Icon(icon, color: UsbTheme.mint, size: 20),
              const SizedBox(width: 10),
              Expanded(child: label(text, 13, UsbTheme.muted)),
            ],
          ),
        ),
    ],
  );
  Widget dashboard() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 11,
        child: Column(
          children: [
            card(
              Column(
                children: [
                  art(),
                  const SizedBox(height: 12),
                  label(
                    s.stopping
                        ? 'Disconnecting…'
                        : s.busy
                        ? s.state
                        : s.device.isEmpty
                        ? 'Waiting for a phone'
                        : s.occupied
                        ? 'Already streaming'
                        : 'Ready to connect',
                    21,
                    UsbTheme.white,
                    true,
                  ),
                  const SizedBox(height: 8),
                  label(
                    s.input
                        ? 'Input only  ·  Phone on the ${s.side}'
                        : s.resolution.isNotEmpty
                        ? s.resolution
                        : s.extend
                        ? 'Extended desktop  ·  ${s.requestMtt ? 'MttVDD' : 'Amyuni'}'
                        : 'Mirror  ·  Primary display',
                    14,
                    UsbTheme.muted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (s.input)
              card(inputHelp())
            else
              card(
                Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.monitor_heart_outlined,
                          color: UsbTheme.mint,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        label('Live performance', 15, UsbTheme.white, true),
                      ],
                    ),
                    const SizedBox(height: 17),
                    Row(
                      children: [
                        metric('Decoded FPS', s.rate),
                        metric('Mbps', s.speed),
                        metric('ACK · ms', s.latency),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(width: 20),
      Expanded(
        flex: 10,
        child: card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              label(
                s.input ? 'Input settings' : 'Display settings',
                20,
                UsbTheme.white,
                true,
              ),
              const SizedBox(height: 18),
              choice(
                'Mode',
                ['Extend', 'Mirror', 'Input only'],
                s.input
                    ? 2
                    : s.extend
                    ? 0
                    : 1,
                (i) {
                  s.extend = i == 0;
                  s.input = i == 2;
                },
              ),
              if (s.input) ...[
                const SizedBox(height: 14),
                choice(
                  'Phone position',
                  ['Left of PC', 'Right of PC'],
                  s.side == 'left' ? 0 : 1,
                  (i) => s.side = i == 0 ? 'left' : 'right',
                ),
                const SizedBox(height: 14),
                label(
                  'Uses Android\'s own pointer. The phone\'s on-screen keyboard may stay hidden while connected.',
                  12,
                  UsbTheme.muted,
                ),
              ] else ...[
                const SizedBox(height: 14),
                choice(
                  'Resolution',
                  ['720p', '1080p'],
                  s.height == 720 ? 0 : 1,
                  (i) => s.height = i == 0 ? 720 : 1080,
                ),
                const SizedBox(height: 14),
                choice(
                  'Frame rate',
                  ['30 FPS', '60 FPS'],
                  s.fps == 30 ? 0 : 1,
                  (i) => s.fps = i == 0 ? 30 : 60,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: label('Allow phone touch', 15)),
                    Switch(
                      value: s.extend && s.touch,
                      onChanged: s.busy || !s.extend
                          ? null
                          : (v) => s.change(() => s.touch = v),
                    ),
                  ],
                ),
                label(
                  !s.extend
                      ? 'Mirror shares your primary screen, including notifications.'
                      : s.touch
                      ? 'Tap Enable touch on your phone to use gestures.'
                      : 'Phone input is blocked on this PC.',
                  12,
                  UsbTheme.muted,
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: s.busy
                    ? (s.stopping ? null : s.stop)
                    : (s.device.isEmpty || (s.occupied && !s.setup)
                          ? null
                          : s.start),
                icon: Icon(
                  s.busy ? Icons.stop_circle_outlined : Icons.usb_rounded,
                ),
                label: Text(s.busy ? 'Disconnect' : 'Connect'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class Devices extends CustomPainter {
  Devices(this.extend);
  final bool extend;
  @override
  bool shouldRepaint(Devices old) => extend != old.extend;
  @override
  void paint(Canvas c, Size size) {
    final k = math.min(size.width / 400, size.height / 190);
    c.translate((size.width - 400 * k) / 2, (size.height - 190 * k) / 2);
    c.scale(k);
    final p = Paint();
    void box(Rect r, double radius, Color col) => c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(radius)),
      p..color = col,
    );
    c.drawCircle(
      const Offset(192, 96),
      178,
      Paint()
        ..shader = const RadialGradient(
          colors: [UsbTheme.halo, UsbTheme.fade],
        ).createShader(const Rect.fromLTWH(14, -82, 356, 356)),
    );
    box(const Rect.fromLTWH(136, 132, 29, 34), 3, UsbTheme.stand);
    box(const Rect.fromLTWH(101, 161, 99, 6), 3, UsbTheme.base);
    void screen(Rect r, bool phone) {
      final alt = extend && phone;
      box(r.inflate(7), phone ? 14 : 10, UsbTheme.bezel);
      box(r.inflate(5.5), phone ? 13 : 9, UsbTheme.ink);
      c.save();
      c.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)));
      c.translate(r.left, r.top);
      c.scale(r.width / 250, r.height / 125);
      const frame = Rect.fromLTWH(0, 0, 250, 125);
      c.drawRect(
        frame,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: alt
                ? const [UsbTheme.plum, UsbTheme.pink]
                : const [UsbTheme.blue, UsbTheme.green],
          ).createShader(frame),
      );
      c.drawCircle(Offset(alt ? 68 : 175, 49), 22, p..color = UsbTheme.sun);
      for (int layer = 0; layer < 3; layer++) {
        final path = Path()..moveTo(0, 125);
        for (int i = 0; i <= 250; i += 2) {
          final x = i + (alt ? 96 : 0);
          path.lineTo(
            i.toDouble(),
            76 +
                layer * 16 +
                math.sin(x * .033 + layer * 2) * 13 +
                math.sin(x * .081 + layer) * 3,
          );
        }
        path.lineTo(250, 125);
        c.drawPath(
          path,
          p
            ..color = [
              alt ? UsbTheme.purpleHill : UsbTheme.tealHill,
              UsbTheme.middleHill,
              UsbTheme.nearHill,
            ][layer],
        );
      }
      c.restore();
    }

    screen(const Rect.fromLTWH(26, 20, 248, 120), false);
    screen(const Rect.fromLTWH(229, 88, 147, 68), true);
    c.drawCircle(const Offset(235, 122), 2, p..color = UsbTheme.ink);
  }
}
