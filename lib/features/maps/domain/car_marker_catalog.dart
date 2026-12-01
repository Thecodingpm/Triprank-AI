import 'dart:convert';

import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A selectable vehicle marker. [assetPath] is null for the built-in
/// dot-and-cone pointer; otherwise it points at a preview PNG under
/// [CarMarkerCatalog.assetFolder]. When a matching 3D `.glb` model exists under
/// [CarMarkerCatalog.modelAssetFolder], [modelAssetPath] is populated so Mapbox
/// renders the full 3D car model on live-drive and replay maps.
class CarMarkerOption {
  final String id;
  final String? assetPath;
  final String? modelAssetPath;
  final String displayName;

  const CarMarkerOption({
    required this.id,
    this.assetPath,
    this.modelAssetPath,
    required this.displayName,
  });

  bool get isDefault => assetPath == null && modelAssetPath == null;
  bool get has3dModel => modelAssetPath != null;

  static const defaultOption = CarMarkerOption(
    id: 'default',
    displayName: 'Classic pointer',
  );
}

/// Discovers car marker images dropped into [assetFolder] (and optional 3D
/// `.glb` meshes in [modelAssetFolder]) and persists the user's chosen marker.
abstract final class CarMarkerCatalog {
  static const assetFolder = 'assets/images/car_markers/';
  static const modelAssetFolder = 'assets/images/car_markers/models/';
  static const _prefKeySelected = 'selected_car_marker_id';

  static Future<List<String>> _listBundleAssets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest.listAssets();
    } catch (_) {
      final manifestJson = await rootBundle.loadString('AssetManifest.json');
      final manifest = jsonDecode(manifestJson) as Map<String, dynamic>;
      return manifest.keys.toList();
    }
  }

  static Future<List<CarMarkerOption>> loadAvailable() async {
    try {
      final allAssets = await _listBundleAssets();

      // Index 3D .glb models by lowercase base filename (without extension).
      final glbByBaseName = <String, String>{};
      for (final key in allAssets) {
        if (key.startsWith(modelAssetFolder) &&
            key.toLowerCase().endsWith('.glb')) {
          glbByBaseName[_baseName(key).toLowerCase()] = key;
        }
      }

      final paths =
          allAssets
              .where(
                (key) =>
                    key.startsWith(assetFolder) &&
                    !key.startsWith(modelAssetFolder),
              )
              .where((key) {
                final lower = key.toLowerCase();
                return lower.endsWith('.png') ||
                    lower.endsWith('.jpg') ||
                    lower.endsWith('.jpeg') ||
                    lower.endsWith('.webp');
              })
              .toList()
            ..sort();
      return [
        CarMarkerOption.defaultOption,
        for (final path in paths)
          CarMarkerOption(
            id: path,
            assetPath: path,
            modelAssetPath: glbByBaseName[_baseName(path).toLowerCase()],
            displayName: _displayNameFor(path),
          ),
      ];
    } catch (_) {
      return const [CarMarkerOption.defaultOption];
    }
  }

  static String _baseName(String assetPath) =>
      assetPath.split('/').last.split('.').first;

  static String _displayNameFor(String assetPath) {
    final fileName = _baseName(assetPath);
    final spaced = fileName.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    if (spaced.isEmpty) return 'Car';
    return spaced
        .split(' ')
        .map((word) => word.isEmpty ? word : word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }

  static Future<CarMarkerOption> getSelected() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_prefKeySelected);
    if (id == null) return CarMarkerOption.defaultOption;
    final options = await loadAvailable();
    return options.firstWhere(
      (option) => option.id == id,
      orElse: () => CarMarkerOption.defaultOption,
    );
  }

  static Future<void> setSelected(CarMarkerOption option) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeySelected, option.id);
  }
}

final carMarkerOptionsProvider = FutureProvider<List<CarMarkerOption>>((ref) {
  return CarMarkerCatalog.loadAvailable();
});

final selectedCarMarkerProvider = FutureProvider<CarMarkerOption>((ref) {
  return CarMarkerCatalog.getSelected();
});
