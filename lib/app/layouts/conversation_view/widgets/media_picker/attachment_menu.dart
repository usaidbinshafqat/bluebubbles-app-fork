import 'dart:async';
import 'dart:math';

import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/attachment_actions.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/attachment_app_icons.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/poll_creator.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/message/interactive/open_pigeon_view.dart';
import 'package:bluebubbles/services/services.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The mobile composer's `+` menu on the iOS skin, as in Messages: an icon and a label per row. It grows out of the
/// button that [context] belongs to, and the keyboard stays up behind it. [openPicker] shows the attachment picker,
/// set to photos, Genmoji or stickers beforehand.
Future<void> showAttachmentMenu(
  BuildContext context,
  ConversationViewController controller, {
  required VoidCallback openPicker,
}) async {
  final server = SettingsSvc.getServerDetails();

  void picker({bool genmoji = false, bool stickers = false}) {
    controller.showGenmojiLibrary.value = genmoji;
    controller.showStickerLibrary.value = stickers;
    if (genmoji) unawaited(GenmojiLibrarySvc.sync());
    if (stickers) unawaited(StickerLibrarySvc.sync());
    openPicker();
  }

  final rows = <(AttachmentApp, String, VoidCallback)>[
    (AttachmentApp.camera, "Camera", () => AttachmentActions.openCamera(controller)),
    (AttachmentApp.video, "Video", () => AttachmentActions.openCamera(controller, video: true)),
    (AttachmentApp.photos, "Photos", picker),
    (AttachmentApp.gallery, "Gallery", () => AttachmentActions.pickFromGallery(controller)),
    if (server.supportsStickers) (AttachmentApp.stickers, "Stickers", () => picker(stickers: true)),
    if (server.supportsGenmoji) (AttachmentApp.genmoji, "Genmoji", () => picker(genmoji: true)),
    (AttachmentApp.location, "Location", () => AttachmentActions.shareLocation(controller)),
    (AttachmentApp.schedule, "Send Later", () => AttachmentActions.schedule(context, controller)),
    (AttachmentApp.files, "Files", () => AttachmentActions.pickFiles(controller)),
    (AttachmentApp.handwriting, "Handwriting", () => AttachmentActions.handwritten(context, controller)),
    if (maybeFindMessagesSvc(controller.chat.guid)?.canSendPolls ?? false)
      (AttachmentApp.poll, "Poll", () => showPollCreator(context, controller)),
    if (OpenPigeon.offered && controller.chat.isIMessage)
      (AttachmentApp.games, "Games", () => showOpenPigeonPicker(context, controller)),
  ];

  final navigator = Navigator.of(context, rootNavigator: true);
  // The root navigator is above the app's own theme
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final scheme = context.theme.colorScheme;
  final color = ThemeSvc.inDarkMode(context) ? scheme.surfaceContainerHighest : scheme.surface;
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final button = context.findRenderObject()! as RenderBox;
  final anchor = button.localToGlobal(Offset.zero, ancestor: overlay) & button.size;
  // What the button sits on: the keyboard, or the gesture bar when that is down
  double below(BuildContext context) =>
      max(MediaQuery.viewInsetsOf(context).bottom, MediaQuery.viewPaddingOf(context).bottom);
  final gap = overlay.size.height - anchor.bottom - below(navigator.context);

  final action = await showGeneralDialog<VoidCallback>(
    context: context,
    barrierDismissible: true,
    barrierLabel: "Dismiss menu",
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 250),
    requestFocus: false,
    transitionBuilder: (_, _, _, child) => child,
    pageBuilder: (context, animation, _) => Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 8,
        left: anchor.left + 13,
        right: 16,
        bottom: gap + below(context),
      ),
      child: Align(
        alignment: Alignment.bottomLeft,
        child: ScaleTransition(
          alignment: Alignment.bottomLeft,
          // Overshoots a little and settles back, as menus on iOS do
          scale: Tween(begin: 0.2, end: 1.0).animate(CurvedAnimation(
            parent: animation,
            curve: const Cubic(0.3, 1.25, 0.6, 1),
            reverseCurve: Curves.easeInCubic,
          )),
          child: FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: const Interval(0, 0.35)),
            child: themes.wrap(_AttachmentMenu(rows: rows, color: color)),
          ),
        ),
      ),
    ),
  );
  if (context.mounted) action?.call();
}

class _AttachmentMenu extends StatelessWidget {
  const _AttachmentMenu({required this.rows, required this.color});

  final List<(AttachmentApp, String, VoidCallback)> rows;
  final Color color;

  static const double _width = 320;

  /// Just short of seven rows, so one cut in half shows there are more
  static const double _maxHeight = 457;
  static const double _rowHeight = 66;

  @override
  Widget build(BuildContext context) {
    final scheme = context.theme.colorScheme;
    final textScale = min(MediaQuery.textScalerOf(context).scale(1), 1.35);
    return Material(
      color: color,
      elevation: 12,
      shadowColor: Colors.black54,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(40),
        side: BorderSide(color: scheme.outline.withValues(alpha: 0.2), width: 0.5),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _width * textScale, maxHeight: _maxHeight * textScale),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 21),
          child: Column(children: [for (final row in rows) _row(context, row)]),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, (AttachmentApp, String, VoidCallback) row) {
    final (app, label, onTap) = row;
    return InkWell(
      customBorder: const StadiumBorder(),
      onTap: () => Navigator.of(context).pop(onTap),
      child: Container(
        constraints: const BoxConstraints(minHeight: _rowHeight),
        padding: const EdgeInsets.only(left: 24, right: 4),
        child: Row(
          children: [
            SizedBox.square(dimension: 37, child: AttachmentAppIcon(app)),
            const SizedBox(width: 26),
            Expanded(
              child: Text(
                label,
                style: context.theme.textTheme.bodyLarge!.copyWith(fontSize: 22, height: 1.2),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
