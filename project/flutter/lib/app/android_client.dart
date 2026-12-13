import 'package:flutter/material.dart';

import 'theme.dart';

/// The Android entry screen until the D-09 renderer can present frames.
class AndroidClient extends StatelessWidget {
  const AndroidClient({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TabBridge',
      debugShowCheckedModeBanner: false,
      theme: TabBridgeTheme.light(),
      darkTheme: TabBridgeTheme.dark(),
      home: const Scaffold(body: SafeArea(child: _ClientStatus())),
    );
  }
}

class _ClientStatus extends StatelessWidget {
  const _ClientStatus();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.devices_outlined,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text('TabBridge', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'This version can’t display your Windows desktop yet.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
