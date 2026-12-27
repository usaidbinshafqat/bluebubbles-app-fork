import 'dart:async';

import 'package:bluebubbles/services/services.dart';
import 'package:bluebubbles/utils/logger/logger.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:photo_manager/photo_manager.dart';

/// One photo or video of the photo card's grid, square and edge to edge. Shows the thumbnail the phone already
/// has, so a grid of large photos and videos opens and scrolls without reading any of them.
class AttachmentPhotoTile extends StatefulWidget {
  const AttachmentPhotoTile({
    super.key,
    required this.onTap,
    required this.data,
    required this.controller,
  });

  final AssetEntity data;
  final VoidCallback onTap;
  final ConversationViewController controller;

  @override
  State<AttachmentPhotoTile> createState() => _AttachmentPhotoTileState();
}

class _AttachmentPhotoTileState extends State<AttachmentPhotoTile> {
  static const int _thumbnailPixels = 360;

  Uint8List? _thumbnail;

  /// The file a tap adds to the draft, to tell whether it's in there
  String? _path;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final (thumbnail, file) = await (
        widget.data.thumbnailDataWithSize(const ThumbnailSize.square(_thumbnailPixels)),
        widget.data.file,
      ).wait;
      if (!mounted) return;
      setState(() {
        _thumbnail = thumbnail;
        _path = file?.path;
        _failed = thumbnail == null;
      });
    } catch (e, s) {
      Logger.warn("Couldn't load a photo for the picker", error: e, trace: s, tag: 'AttachmentPicker');
      if (mounted) setState(() => _failed = true);
    }
  }

  static String _length(int seconds) {
    String two(int n) => n.toString().padLeft(2, '0');
    final (h, m, s) = (seconds ~/ 3600, seconds ~/ 60 % 60, seconds % 60);
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.theme.colorScheme;
    final video = widget.data.type == AssetType.video;
    return Obx(() {
      final hidden = SettingsSvc.settings.redactedMode.value && SettingsSvc.settings.hideAttachments.value;
      final picked = widget.controller.pickedAttachments.any((e) => e.path != null && e.path == _path);
      return Semantics(
        button: true,
        selected: picked,
        label: video ? "Video" : "Photo",
        child: GestureDetector(
          onTap: widget.onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: scheme.surfaceContainerHighest),
              if (_thumbnail != null && !hidden)
                Image.memory(_thumbnail!, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium)
              else if (_failed || hidden)
                Icon(video ? CupertinoIcons.videocam_fill : CupertinoIcons.photo, color: scheme.outline),
              AnimatedOpacity(
                opacity: picked ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: ColoredBox(
                  color: Colors.white.withValues(alpha: 0.28),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primary,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: const Icon(CupertinoIcons.checkmark_alt, color: Colors.white, size: 16),
                    ),
                  ),
                ),
              ),
              if (video)
                Positioned(
                  // Beside the checkmark once it's picked
                  right: picked ? 36 : 8,
                  bottom: picked ? 9 : 6,
                  child: Text(
                    _length(widget.data.duration),
                    style: context.theme.textTheme.bodyMedium!.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}
