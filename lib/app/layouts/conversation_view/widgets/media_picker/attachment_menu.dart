import 'dart:async';
import 'dart:math';

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/attachment_actions.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/poll_creator.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/message/interactive/open_pigeon_view.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/text_field/text_field_suffix.dart';
import 'package:bluebubbles/services/services.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The iOS skin's `+` menu on mobile. Its corner goes on [context]'s bottom left.
Future<void> showAttachmentMenu(
  BuildContext context,
  ConversationViewController controller,
  VoidCallback openPicker, {
  RecorderController? recorder,
}) async {
  final server = SettingsSvc.getServerDetails();
  final isDraftEmpty = controller.textController.text.isEmpty &&
      controller.subjectTextController.text.isEmpty &&
      controller.pickedAttachments.isEmpty &&
      controller.pendingGame.value == null;
  PopupMenuItem<VoidCallback> row(String label, IconData icon, Color color, VoidCallback onTap) => PopupMenuItem(
        value: onTap,
        height: 66,
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Row(
          children: [
            CircleAvatar(radius: 18.5, backgroundColor: color, child: Icon(icon, size: 21, color: Colors.white)),
            const SizedBox(width: 26),
            Text(label, style: context.theme.textTheme.bodyLarge!.copyWith(fontSize: 22)),
          ],
        ),
      );

  final rows = [
    row("Camera", Icons.photo_camera_rounded, const Color(0xFF6E6E73), () => AttachmentActions.openCamera(controller)),
    row("Video", Icons.videocam_rounded, const Color(0xFFFF3B30),
        () => AttachmentActions.openCamera(controller, video: true)),
    row("Photos", Icons.photo_library_rounded, const Color(0xFF34AADC), openPicker),
    row("Gallery", Icons.photo_album_rounded, const Color(0xFF5856D6),
        () => AttachmentActions.pickFromGallery(controller)),
    if (server.supportsStickers)
      row("Stickers", Icons.sticky_note_2_rounded, const Color(0xFF5856D6), () {
        controller.showStickerLibrary.value = true;
        unawaited(StickerLibrarySvc.sync());
        openPicker();
      }),
    if (server.supportsGenmoji)
      row("Genmoji", Icons.add_reaction_rounded, const Color(0xFFFF2D55), () {
        controller.showGenmojiLibrary.value = true;
        unawaited(GenmojiLibrarySvc.sync());
        openPicker();
      }),
    // As for the recording button, only while there is nothing to send
    if (recorder != null && isDraftEmpty)
      row("Audio", Icons.graphic_eq_rounded, const Color(0xFFFF453A), () => startVoiceMessage(controller, recorder)),
    row("Location", Icons.near_me_rounded, const Color(0xFF30B0C7), () => AttachmentActions.shareLocation(controller)),
    row("Send Later", Icons.schedule_send_rounded, const Color(0xFF007AFF),
        () => AttachmentActions.schedule(context, controller)),
    row("Files", Icons.folder_rounded, const Color(0xFF3478F6), () => AttachmentActions.pickFiles(controller)),
    row("Handwriting", Icons.draw_rounded, const Color(0xFFAF52DE),
        () => AttachmentActions.handwritten(context, controller)),
    if (maybeFindMessagesSvc(controller.chat.guid)?.canSendPolls ?? false)
      row("Poll", Icons.poll_rounded, const Color(0xFF34C759), () => showPollCreator(context, controller)),
    if (OpenPigeon.offered && controller.chat.isIMessage)
      row("Games", Icons.sports_esports_rounded, const Color(0xFFD4A72C),
          () => showOpenPigeonPicker(context, controller)),
  ];

  final screen = Navigator.of(context).overlay!.context;
  final overlay = screen.findRenderObject()! as RenderBox;
  final button = context.findRenderObject()! as RenderBox;
  final corner = button.localToGlobal(button.size.bottomLeft(Offset.zero), ancestor: overlay);
  // Cuts a row in half when there are more. showMenu keeps 8 free at the top
  final height = min(457.0, corner.dy - MediaQuery.viewPaddingOf(screen).top - 8);
  double below(BuildContext context) =>
      max(MediaQuery.viewInsetsOf(context).bottom, MediaQuery.viewPaddingOf(context).bottom);
  final gap = overlay.size.height - corner.dy - below(screen);
  final scheme = context.theme.colorScheme;
  final action = await showMenu<VoidCallback>(
    context: context,
    // Keeps the menu on the button when the keyboard closes behind it
    positionBuilder: (context, constraints) => RelativeRect.fromLTRB(
        corner.dx + 13, constraints.maxHeight - gap - below(context) - height, constraints.maxWidth, 0),
    constraints: BoxConstraints.tightFor(width: 320, height: height),
    menuPadding: const EdgeInsets.symmetric(vertical: 21),
    requestFocus: false,
    color: ThemeSvc.inDarkMode(context) ? scheme.surfaceContainerHighest : scheme.surface,
    surfaceTintColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(40)),
    items: rows,
  );
  if (context.mounted) action?.call();
}
