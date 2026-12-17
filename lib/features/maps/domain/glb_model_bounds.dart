import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

/// Computes normalized Mapbox `ModelLayer` viewport scales directly from any
/// glTF 2.0 `.glb` binary asset's embedded mesh bounds and node hierarchy.
///
/// Without normalization, 3D vehicle models authored at different real-world
/// sizes (e.g. a 4 m coupe vs. a 10 m truck, or unscaled cm vs. m exports)
/// appear dramatically oversized or mismatched on the navigation map.
abstract final class GlbModelBounds {
  /// Reference vehicle length (meters) that maps to [baseViewportScale].
  static const double referenceLengthMeters = 4.5;

  /// Target Mapbox `ModelScaleMode.VIEWPORT` scale for a [referenceLengthMeters]
  /// vehicle so it fits comfortably within road lanes.
  static const double baseViewportScale = 4.2;

  static const double minScale = 1.2;
  static const double maxScale = 10.0;

  static final Map<String, double> _scaleCache = {};
  static final Map<String, double> _groundOffsetCache = {};

  /// Loads [assetPath] from Flutter's asset bundle and returns the normalized
  /// uniform viewport scale factor. Cached per [assetPath].
  static Future<double> viewportScaleForAsset(String assetPath) async {
    final normalizedPath = assetPath.startsWith('asset://')
        ? assetPath.substring('asset://'.length)
        : assetPath;
    final cached = _scaleCache[normalizedPath];
    if (cached != null) return cached;

    try {
      final data = await rootBundle.load(normalizedPath);
      final scale = viewportScaleFromBytes(data.buffer.asUint8List());
      _scaleCache[normalizedPath] = scale;
      return scale;
    } catch (_) {
      return baseViewportScale;
    }
  }

  /// How far (in the model's own declared units, pre-[viewportScaleForAsset])
  /// the mesh's lowest point sits below/above the glTF origin.
  ///
  /// `model-elevation-reference: ground` anchors a model's *origin*, not its
  /// lowest vertex, to the ground. If the asset wasn't authored with the
  /// origin exactly at the wheels (common when a pack's models are centered
  /// for a product-shot turntable instead), the car renders hovering above
  /// (or sunk into) the road by that difference. Multiply the result by the
  /// layer's applied `modelScale` and feed it into `modelTranslation`'s
  /// altitude component (negated) to cancel it out.
  static Future<double> groundOffsetForAsset(String assetPath) async {
    final normalizedPath = assetPath.startsWith('asset://')
        ? assetPath.substring('asset://'.length)
        : assetPath;
    final cached = _groundOffsetCache[normalizedPath];
    if (cached != null) return cached;

    try {
      final data = await rootBundle.load(normalizedPath);
      final offset = minVerticalOffsetMeters(data.buffer.asUint8List()) ?? 0.0;
      _groundOffsetCache[normalizedPath] = offset;
      return offset;
    } catch (_) {
      return 0.0;
    }
  }

  /// Parses the glTF 2.0 JSON chunk from [glbBytes] and computes a normalized
  /// uniform viewport scale from the scene's horizontal bounding box.
  static double viewportScaleFromBytes(Uint8List glbBytes) {
    final spanMeters = maxHorizontalSpanMeters(glbBytes);
    if (spanMeters == null || !spanMeters.isFinite || spanMeters <= 0.01) {
      return baseViewportScale;
    }
    final rawScale = baseViewportScale * (referenceLengthMeters / spanMeters);
    return rawScale.clamp(minScale, maxScale);
  }

  /// Returns the longest horizontal (X or Z in glTF Y-up space) dimension in
  /// meters across all meshes in the default scene, or `null` if [glbBytes] is
  /// not a valid glTF 2.0 binary with accessor bounds.
  static double? maxHorizontalSpanMeters(Uint8List glbBytes) {
    final result = _worldBox(glbBytes);
    if (result == null) return null;
    final spanX = (result.maxX - result.minX).abs();
    final spanZ = (result.maxZ - result.minZ).abs();
    return math.max(spanX, spanZ);
  }

  /// Returns how far below (negative) or above (positive) the glTF origin
  /// the mesh's lowest point (min Y, Y-up) sits, or `null` if [glbBytes] is
  /// not a valid glTF 2.0 binary with accessor bounds.
  static double? minVerticalOffsetMeters(Uint8List glbBytes) {
    final result = _worldBox(glbBytes);
    if (result == null) return null;
    return result.minY;
  }

  static _Box3? _worldBox(Uint8List glbBytes) {
    if (glbBytes.lengthInBytes < 20) return null;
    final bd = ByteData.sublistView(glbBytes);
    final magic = bd.getUint32(0, Endian.little);
    if (magic != 0x46546C67) return null; // "glTF"

    final jsonLength = bd.getUint32(12, Endian.little);
    final jsonType = bd.getUint32(16, Endian.little);
    if (jsonType != 0x4E4F534A || 20 + jsonLength > glbBytes.lengthInBytes) {
      return null; // "JSON"
    }

    final jsonStr = utf8.decode(
      glbBytes.sublist(20, 20 + jsonLength),
      allowMalformed: true,
    );
    final root = jsonDecode(jsonStr);
    if (root is! Map<String, dynamic>) return null;

    final accessors = root['accessors'] as List<dynamic>?;
    final meshes = root['meshes'] as List<dynamic>?;
    final nodes = root['nodes'] as List<dynamic>?;
    if (accessors == null || meshes == null || nodes == null) return null;

    // Precompute local bounding box per mesh from POSITION accessors.
    final meshBounds = <int, _Box3>{};
    for (var mi = 0; mi < meshes.length; mi++) {
      final mesh = meshes[mi];
      if (mesh is! Map<String, dynamic>) continue;
      final primitives = mesh['primitives'] as List<dynamic>?;
      if (primitives == null) continue;
      _Box3? box;
      for (final prim in primitives) {
        if (prim is! Map<String, dynamic>) continue;
        final attrs = prim['attributes'] as Map<String, dynamic>?;
        final posIdx = attrs?['POSITION'];
        if (posIdx is! int || posIdx < 0 || posIdx >= accessors.length) {
          continue;
        }
        final acc = accessors[posIdx];
        if (acc is! Map<String, dynamic>) continue;
        final minList = acc['min'] as List<dynamic>?;
        final maxList = acc['max'] as List<dynamic>?;
        if (minList == null ||
            maxList == null ||
            minList.length < 3 ||
            maxList.length < 3) {
          continue;
        }
        final pBox = _Box3(
          minX: (minList[0] as num).toDouble(),
          minY: (minList[1] as num).toDouble(),
          minZ: (minList[2] as num).toDouble(),
          maxX: (maxList[0] as num).toDouble(),
          maxY: (maxList[1] as num).toDouble(),
          maxZ: (maxList[2] as num).toDouble(),
        );
        box = box == null ? pBox : box.union(pBox);
      }
      if (box != null) meshBounds[mi] = box;
    }
    if (meshBounds.isEmpty) return null;

    // Determine root node indices from default scene.
    final sceneIdx = (root['scene'] as int?) ?? 0;
    final scenes = root['scenes'] as List<dynamic>?;
    List<int> rootNodes = const [];
    if (scenes != null && sceneIdx >= 0 && sceneIdx < scenes.length) {
      final sceneMap = scenes[sceneIdx] as Map<String, dynamic>?;
      final list = sceneMap?['nodes'] as List<dynamic>?;
      if (list != null) {
        rootNodes = list.whereType<int>().toList();
      }
    }
    if (rootNodes.isEmpty && nodes.isNotEmpty) {
      rootNodes = [0];
    }

    _Box3? worldBox;
    void visit(int nodeIdx, _Transform parentXform) {
      if (nodeIdx < 0 || nodeIdx >= nodes.length) return;
      final node = nodes[nodeIdx];
      if (node is! Map<String, dynamic>) return;

      final local = _Transform.fromNode(node);
      final combined = parentXform.compose(local);

      final meshIdx = node['mesh'];
      if (meshIdx is int && meshBounds.containsKey(meshIdx)) {
        final transformed = combined.transformBox(meshBounds[meshIdx]!);
        worldBox = worldBox == null
            ? transformed
            : worldBox!.union(transformed);
      }

      final children = node['children'] as List<dynamic>?;
      if (children != null) {
        for (final child in children) {
          if (child is int) visit(child, combined);
        }
      }
    }

    const identity = _Transform.identity();
    for (final r in rootNodes) {
      visit(r, identity);
    }

    return worldBox;
  }
}

class _Box3 {
  final double minX, minY, minZ;
  final double maxX, maxY, maxZ;

  const _Box3({
    required this.minX,
    required this.minY,
    required this.minZ,
    required this.maxX,
    required this.maxY,
    required this.maxZ,
  });

  _Box3 union(_Box3 other) => _Box3(
    minX: math.min(minX, other.minX),
    minY: math.min(minY, other.minY),
    minZ: math.min(minZ, other.minZ),
    maxX: math.max(maxX, other.maxX),
    maxY: math.max(maxY, other.maxY),
    maxZ: math.max(maxZ, other.maxZ),
  );
}

class _Transform {
  final double sx, sy, sz;
  final double qx, qy, qz, qw;
  final double tx, ty, tz;

  const _Transform({
    required this.sx,
    required this.sy,
    required this.sz,
    required this.qx,
    required this.qy,
    required this.qz,
    required this.qw,
    required this.tx,
    required this.ty,
    required this.tz,
  });

  const _Transform.identity()
    : sx = 1,
      sy = 1,
      sz = 1,
      qx = 0,
      qy = 0,
      qz = 0,
      qw = 1,
      tx = 0,
      ty = 0,
      tz = 0;

  factory _Transform.fromNode(Map<String, dynamic> node) {
    final t = node['translation'] as List<dynamic>?;
    final r = node['rotation'] as List<dynamic>?;
    final s = node['scale'] as List<dynamic>?;
    return _Transform(
      tx: t != null && t.length >= 3 ? (t[0] as num).toDouble() : 0,
      ty: t != null && t.length >= 3 ? (t[1] as num).toDouble() : 0,
      tz: t != null && t.length >= 3 ? (t[2] as num).toDouble() : 0,
      qx: r != null && r.length >= 4 ? (r[0] as num).toDouble() : 0,
      qy: r != null && r.length >= 4 ? (r[1] as num).toDouble() : 0,
      qz: r != null && r.length >= 4 ? (r[2] as num).toDouble() : 0,
      qw: r != null && r.length >= 4 ? (r[3] as num).toDouble() : 1,
      sx: s != null && s.length >= 3 ? (s[0] as num).toDouble() : 1,
      sy: s != null && s.length >= 3 ? (s[1] as num).toDouble() : 1,
      sz: s != null && s.length >= 3 ? (s[2] as num).toDouble() : 1,
    );
  }

  _Transform compose(_Transform child) {
    // Rotate child translation by parent quaternion after scaling, then add parent translation.
    final stx = child.tx * sx;
    final sty = child.ty * sy;
    final stz = child.tz * sz;
    final r = _rotateVec(qx, qy, qz, qw, stx, sty, stz);
    // Hamilton product parentQ * childQ
    final nqx = qw * child.qx + qx * child.qw + qy * child.qz - qz * child.qy;
    final nqy = qw * child.qy - qx * child.qz + qy * child.qw + qz * child.qx;
    final nqz = qw * child.qz + qx * child.qy - qy * child.qx + qz * child.qw;
    final nqw = qw * child.qw - qx * child.qx - qy * child.qy - qz * child.qz;
    return _Transform(
      sx: sx * child.sx,
      sy: sy * child.sy,
      sz: sz * child.sz,
      qx: nqx,
      qy: nqy,
      qz: nqz,
      qw: nqw,
      tx: tx + r.$1,
      ty: ty + r.$2,
      tz: tz + r.$3,
    );
  }

  _Box3 transformBox(_Box3 b) {
    _Box3? out;
    for (final x in [b.minX, b.maxX]) {
      for (final y in [b.minY, b.maxY]) {
        for (final z in [b.minZ, b.maxZ]) {
          final r = _rotateVec(qx, qy, qz, qw, x * sx, y * sy, z * sz);
          final px = tx + r.$1;
          final py = ty + r.$2;
          final pz = tz + r.$3;
          final p = _Box3(
            minX: px,
            minY: py,
            minZ: pz,
            maxX: px,
            maxY: py,
            maxZ: pz,
          );
          out = out == null ? p : out.union(p);
        }
      }
    }
    return out!;
  }

  static (double, double, double) _rotateVec(
    double qx,
    double qy,
    double qz,
    double qw,
    double vx,
    double vy,
    double vz,
  ) {
    final tx = 2.0 * (qy * vz - qz * vy);
    final ty = 2.0 * (qz * vx - qx * vz);
    final tz = 2.0 * (qx * vy - qy * vx);
    return (
      vx + qw * tx + (qy * tz - qz * ty),
      vy + qw * ty + (qz * tx - qx * tz),
      vz + qw * tz + (qx * ty - qy * tx),
    );
  }
}
