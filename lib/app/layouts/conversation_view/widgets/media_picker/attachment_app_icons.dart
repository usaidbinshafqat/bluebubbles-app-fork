import 'package:flutter/material.dart';

/// What a row of the attachment menu is for.
enum AttachmentApp {
  camera(Icons.photo_camera_rounded, Color(0xFF6E6E73)),
  video(Icons.videocam_rounded, Color(0xFFFF453A)),
  photos(Icons.photo_library_rounded, Color(0xFF34AADC)),
  gallery(Icons.photo_album_rounded, Color(0xFF5856D6)),
  stickers(Icons.sticky_note_2_rounded, Color(0xFF7D7AFF)),
  genmoji(Icons.add_reaction_rounded, Color(0xFFFF2D55)),
  location(Icons.near_me_rounded, Color(0xFF30B0C7)),
  schedule(Icons.schedule_send_rounded, Color(0xFF0A84FF)),
  files(Icons.folder_rounded, Color(0xFF3478F6)),
  handwriting(Icons.draw_rounded, Color(0xFFAF52DE)),
  poll(Icons.poll_rounded, Color(0xFF34C759)),
  games(Icons.sports_esports_rounded, Color(0xFFD4A72C));

  const AttachmentApp(this.icon, this.color);

  final IconData icon;
  final Color color;
}

/// [app]'s icon as a disc that fills its box.
class AttachmentAppIcon extends StatelessWidget {
  const AttachmentAppIcon(this.app, {super.key});

  final AttachmentApp app;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(app.color, Colors.white, 0.18)!, app.color],
          ),
        ),
        child: LayoutBuilder(
          builder: (_, box) => Icon(app.icon, color: Colors.white, size: box.maxWidth * 0.56),
        ),
      );
}
