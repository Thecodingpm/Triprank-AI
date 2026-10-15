import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';

Future<void> showDeveloperLocationSheet(BuildContext context) {
  if (!developerLocationToolsAvailable()) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF111318),
    builder: (_) => const _DeveloperLocationSheet(),
  );
}

class _DeveloperLocationSheet extends ConsumerStatefulWidget {
  const _DeveloperLocationSheet();

  @override
  ConsumerState<_DeveloperLocationSheet> createState() =>
      _DeveloperLocationSheetState();
}

class _DeveloperLocationSheetState
    extends ConsumerState<_DeveloperLocationSheet> {
  late final TextEditingController _latitude;
  late final TextEditingController _longitude;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final state = ref.read(developerMockLocationProvider);
    _latitude = TextEditingController(text: state.latitude.toStringAsFixed(6));
    _longitude = TextEditingController(
      text: state.longitude.toStringAsFixed(6),
    );
  }

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.toString().replaceFirst('Invalid argument(s): ', ''),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() => _run(() async {
    final latitude = double.tryParse(_latitude.text.trim());
    final longitude = double.tryParse(_longitude.text.trim());
    if (latitude == null || longitude == null) {
      throw ArgumentError('Enter valid latitude and longitude values.');
    }
    await ref
        .read(developerMockLocationProvider.notifier)
        .apply(latitude, longitude);
  });

  Future<void> _useCurrentRealLocation() => _run(() async {
    final result = await ref.read(realLocationSourceProvider).current();
    final sample = result.sample;
    if (sample == null) {
      throw StateError(result.message ?? 'Real location is unavailable.');
    }
    _latitude.text = sample.latitude.toStringAsFixed(6);
    _longitude.text = sample.longitude.toStringAsFixed(6);
    await ref
        .read(developerMockLocationProvider.notifier)
        .apply(sample.latitude, sample.longitude);
  });

  void _setFields(double latitude, double longitude) {
    _latitude.text = latitude.toStringAsFixed(6);
    _longitude.text = longitude.toStringAsFixed(6);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(developerMockLocationProvider);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Developer Location',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              state.enabled
                  ? 'MOCK LOCATION ACTIVE — Friends and live presence only'
                  : 'Trip recording and scoring always use real GPS.',
              style: TextStyle(
                color: state.enabled ? Colors.orangeAccent : Colors.white54,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Use Mock Location',
                style: TextStyle(color: Colors.white),
              ),
              value: state.enabled,
              onChanged: _busy
                  ? null
                  : (enabled) => ref
                        .read(developerMockLocationProvider.notifier)
                        .setEnabled(enabled),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('Current Real Location'),
                  onPressed: _busy ? null : _useCurrentRealLocation,
                ),
                for (final preset in developerLocationPresets.entries)
                  ActionChip(
                    label: Text(preset.key),
                    onPressed: _busy
                        ? null
                        : () {
                            _setFields(preset.value.$1, preset.value.$2);
                            _apply();
                          },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _latitude,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Latitude'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _longitude,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Longitude'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Nudge',
              style: TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w700,
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'West',
                  onPressed: _busy
                      ? null
                      : () => ref
                            .read(developerMockLocationProvider.notifier)
                            .nudge(latitude: 0, longitude: -0.001),
                  icon: const Icon(Icons.west, color: Colors.white),
                ),
                Column(
                  children: [
                    IconButton(
                      tooltip: 'North',
                      onPressed: _busy
                          ? null
                          : () => ref
                                .read(developerMockLocationProvider.notifier)
                                .nudge(latitude: 0.001, longitude: 0),
                      icon: const Icon(Icons.north, color: Colors.white),
                    ),
                    IconButton(
                      tooltip: 'South',
                      onPressed: _busy
                          ? null
                          : () => ref
                                .read(developerMockLocationProvider.notifier)
                                .nudge(latitude: -0.001, longitude: 0),
                      icon: const Icon(Icons.south, color: Colors.white),
                    ),
                  ],
                ),
                IconButton(
                  tooltip: 'East',
                  onPressed: _busy
                      ? null
                      : () => ref
                            .read(developerMockLocationProvider.notifier)
                            .nudge(latitude: 0, longitude: 0.001),
                  icon: const Icon(Icons.east, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _busy ? null : _apply,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('APPLY LOCATION'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => ref
                        .read(developerMockLocationProvider.notifier)
                        .reset(),
              child: const Text('RESET TO REAL LOCATION'),
            ),
          ],
        ),
      ),
    );
  }
}
