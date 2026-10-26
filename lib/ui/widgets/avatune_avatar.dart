import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Local avatar images
// ─────────────────────────────────────────────────────────────────────────────

const List<String> avatarIds = [
  'img1',
  'img2',
  'img3',
  'img4',
  'img5',
  'img6',
  'img7',
  'img8',
  'img9',
  'img10',
  'img11',
  'img12',
  'img13',
  'img14',
  'img15',
  'img16',
  'img17',
  'img18',
  'img19',
  'img20',
  'img21',
];

/// Get the asset path for an avatar ID.
String avatarAssetPath(String id) => 'assets/avatars/$id.jpeg';

/// Widget that renders a local avatar image.
class AvatarImage extends StatelessWidget {
  final String avatarId;
  final double size;

  const AvatarImage({super.key, required this.avatarId, this.size = 48});

  /// Create from a stored avatar ID.
  factory AvatarImage.fromId(String avatarId, {double size = 48}) {
    final id = avatarId.startsWith('https://') || avatarId.startsWith('http://')
        ? avatarId
        : (avatarIds.contains(avatarId) ? avatarId : avatarIds[0]);
    return AvatarImage(avatarId: id, size: size);
  }

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: avatarId.startsWith('https://') || avatarId.startsWith('http://')
            ? Image.network(
                avatarId,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Image.asset(
                  avatarAssetPath(avatarIds.first),
                  fit: BoxFit.cover,
                ),
              )
            : Image.asset(
                avatarAssetPath(
                  avatarIds.contains(avatarId) ? avatarId : avatarIds.first,
                ),
                width: size,
                height: size,
                fit: BoxFit.cover,
              ),
      ),
    );
  }
}
