import 'package:material_ui/material_ui.dart';

import 'widget_pin_helper.dart';
import 'widget_sync_service.dart';

/// Dismissible in-app card inviting users to pin the Eleven11 Progress widget
/// to their Android home screen. Automatically hides if already pinned or
/// previously dismissed, and shows manual instructions on unsupported launchers.
class AddWidgetPromptCard extends StatefulWidget {
  const AddWidgetPromptCard({super.key});

  @override
  State<AddWidgetPromptCard> createState() => _AddWidgetPromptCardState();
}

class _AddWidgetPromptCardState extends State<AddWidgetPromptCard> {
  bool _visible = false;
  bool _pinSupported = false;
  bool _busy = false;
  bool _showManualInstructions = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final state = await HomeWidgetPinHelper.checkPromptState();
    if (!mounted) return;
    setState(() {
      _visible = state.shouldShow;
      _pinSupported = state.pinSupported;
    });
  }

  Future<void> _dismiss() async {
    await HomeWidgetPinHelper.markDismissed();
    if (!mounted) return;
    setState(() => _visible = false);
  }

  Future<void> _onAddPressed() async {
    if (_busy) return;
    setState(() => _busy = true);

    // Ensure fresh data is written before pinning.
    await WidgetSyncService.instance.syncNow();
    final result = await HomeWidgetPinHelper.requestPin();

    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case WidgetPinStatus.requested:
        await HomeWidgetPinHelper.markDismissed();
        if (!mounted) return;
        setState(() => _visible = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Confirm on your home screen to add the widget.'),
            duration: Duration(seconds: 3),
          ),
        );
        break;
      case WidgetPinStatus.alreadyPinned:
        setState(() => _visible = false);
        break;
      case WidgetPinStatus.unsupportedLauncher:
        setState(() => _showManualInstructions = true);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.widgets_rounded, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Keep your streak on your home screen',
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              IconButton(
                onPressed: _dismiss,
                tooltip: 'Dismiss',
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_pinSupported && !_showManualInstructions) ...[
            Text(
              'See your daily streak, 7-day consistency, achievements, and badges at a glance.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _onAddPressed,
                  icon: const Icon(Icons.add_to_home_screen, size: 18),
                  label: Text(_busy ? 'Adding…' : 'Add widget'),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: _dismiss,
                  child: const Text('Not now'),
                ),
              ],
            ),
          ] else ...[
            Text(
              'To add the Eleven11 Progress widget: long-press your home screen → Widgets → Eleven11.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _dismiss,
                child: const Text('Got it'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
