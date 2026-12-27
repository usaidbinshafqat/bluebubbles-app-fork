import 'dart:async';
import 'dart:math' as math;

import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/attachment_actions.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/attachment_photo_tile.dart';
import 'package:bluebubbles/app/layouts/conversation_view/widgets/media_picker/text_field_attachment_picker.dart';
import 'package:bluebubbles/database/global/platform_file.dart';
import 'package:bluebubbles/helpers/helpers.dart';
import 'package:bluebubbles/services/services.dart';
import 'package:bluebubbles/utils/logger/logger.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

/// The mobile attachment picker, in the keyboard's place: on the iOS skin the photos are an [AttachmentPhotoCard],
/// everything else is an [AttachmentPicker].
class AttachmentPanel extends StatelessWidget {
  const AttachmentPanel({super.key, required this.controller, required this.onClose});

  final ConversationViewController controller;
  final VoidCallback onClose;

  /// Whether it shows the card, which has the chat around it. Reads observables.
  static bool isCard(ConversationViewController controller) =>
      CurrentSkin.iOS && !controller.showGenmojiLibrary.value && !controller.showStickerLibrary.value;

  @override
  Widget build(BuildContext context) => Obx(() => isCard(controller)
      ? AttachmentPhotoCard(controller: controller, onClose: onClose)
      : AttachmentPicker(controller: controller));
}

/// The phone's photos and videos as in Messages: a rounded card with a grid that scrolls up and down, newest first.
/// Its handle drags it taller, or down to close it.
class AttachmentPhotoCard extends StatefulWidget {
  const AttachmentPhotoCard({super.key, required this.controller, required this.onClose});

  final ConversationViewController controller;

  /// The handle was dragged all the way down.
  final VoidCallback onClose;

  @override
  State<AttachmentPhotoCard> createState() => _AttachmentPhotoCardState();
}

class _AttachmentPhotoCardState extends State<AttachmentPhotoCard> with SingleTickerProviderStateMixin {
  static const int _pageSize = 60;
  static const double _restingHeight = 326;
  static const double _handleHeight = 28;

  final List<AssetEntity> _images = [];
  AssetPathEntity? _album;

  /// How many photos there are, of which [_images] is the start
  int _imageCount = 0;
  bool _isLoadingImages = false;
  bool _isLoadingPage = false;
  bool _permissionDenied = false;

  late final AnimationController _height = AnimationController.unbounded(vsync: this, value: _restingHeight);
  late final AppLifecycleListener _lifecycle;
  late final Worker _pickedWorker;

  ConversationViewController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    unawaited(_loadImages());
    _pickedWorker = ever(controller.pickedAttachments, _onPicked);
    // Back from the camera, or from choosing which photos the app can see
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_loadImages(ask: false)));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _pickedWorker.dispose();
    _height.dispose();
    super.dispose();
  }

  /// [ask] for access when there is none. Not on resume: Android's prompt pauses the app, also when it answers by itself
  /// after being refused twice, so asking there would go round forever.
  Future<void> _loadImages({bool ask = true}) async {
    if (kIsDesktop || kIsWeb || _isLoadingImages) return;
    setState(() => _isLoadingImages = true);
    try {
      // Let the picker paint its first frame before the permission prompt and gallery query
      await WidgetsBinding.instance.endOfFrame;

      final PermissionState ps = ask
          ? await PhotoManager.requestPermissionExtend()
          : await PhotoManager.getPermissionState(requestOption: const PermissionRequestOption());
      if (!ps.hasAccess) {
        if (mounted) setState(() => _permissionDenied = true);
        return;
      }

      final albums = await PhotoManager.getAssetPathList(
        onlyAll: true,
        filterOption: FilterOptionGroup(
          orders: [
            const OrderOption(
              type: OrderOptionType.createDate,
              asc: false, // false = descending, newest first
            ),
          ],
        ),
      );
      final album = albums.firstOrNull;
      final count = await album?.assetCountAsync ?? 0;
      final first = await album?.getAssetListRange(start: 0, end: _pageSize) ?? const <AssetEntity>[];
      if (!mounted) return;
      setState(() {
        _permissionDenied = false;
        _album = album;
        _imageCount = count;
        _images
          ..clear()
          ..addAll(first);
      });
      await _offerRecent();
    } catch (e, s) {
      Logger.error("Failed to load attachments", error: e, trace: s);
      showSnackbar("Error", "Failed to load attachments: $e", type: SnackbarType.error);
    } finally {
      if (mounted) setState(() => _isLoadingImages = false);
    }
  }

  /// The photos after the ones that are there, once the grid gets to them.
  Future<void> _loadPage() async {
    final album = _album;
    if (album == null || _isLoadingPage) return;
    _isLoadingPage = true;
    try {
      final start = _images.length;
      final page = await album.getAssetListRange(start: start, end: start + _pageSize);
      // Loaded anew in the meantime
      if (!mounted || !identical(album, _album) || _images.length != start) return;
      setState(() {
        _images.addAll(page);
        // Fewer than counted, e.g. some were deleted
        if (page.isEmpty) _imageCount = _images.length;
      });
    } catch (e, s) {
      Logger.error("Failed to load more photos", error: e, trace: s, tag: 'AttachmentPhotoCard');
    } finally {
      _isLoadingPage = false;
    }
  }

  /// Suggests a photo that was just taken over the text box.
  Future<void> _offerRecent() async {
    final recent = _images.firstOrNull;
    if (recent == null || !DateTime.now().toLocal().isWithin(recent.modifiedDateTime, minutes: 2)) return;
    final file = await recent.file;
    if (file == null || controller.pickedAttachments.any((e) => e.path == file.path)) return;
    EventDispatcherSvc.emit(
      'offer-recent-photo',
      PlatformFile(
        path: file.path,
        name: file.path.split('/').last,
        size: await file.length(),
        bytes: null, // Don't preload bytes
      ),
    );
  }

  Future<void> _toggle(AssetEntity image) async {
    final file = await image.file;
    if (file == null) return;
    if (controller.pickedAttachments.any((e) => e.path == file.path)) {
      controller.pickedAttachments.removeWhere((e) => e.path == file.path);
    } else {
      await AttachmentActions.addPath(controller, file.path);
    }
  }

  /// Leaves the header, and a little of the chat, in view above the text box, which is taller with something attached.
  double _tallest(BuildContext context) {
    final above = controller.pickedAttachments.isEmpty ? 260 : 410;
    return math.max(
      _restingHeight,
      MediaQuery.sizeOf(context).height - MediaQuery.viewPaddingOf(context).top - above,
    );
  }

  void _animateTo(double height) => unawaited(
      _height.animateTo(height, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic));

  /// Makes room for the first attachment in the text box.
  void _onPicked(Object? _) {
    if (mounted && _height.value > _tallest(context)) _animateTo(_tallest(context));
  }

  void _onDrag(DragUpdateDetails details) =>
      _height.value = (_height.value - details.delta.dy).clamp(0.0, _tallest(context));

  void _onDragEnd(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    final tallest = _tallest(context);
    final double to;
    if (speed.abs() > 700) {
      to = speed < 0 ? tallest : (_height.value > _restingHeight ? _restingHeight : 0);
    } else if (_height.value < _restingHeight * 0.6) {
      to = 0;
    } else {
      to = _height.value > (_restingHeight + tallest) / 2 ? tallest : _restingHeight;
    }
    if (to == 0) return widget.onClose();
    _animateTo(to);
  }

  @override
  Widget build(BuildContext context) {
    // The card runs on behind the gesture bar, which the composer stays above
    final inset = MediaQuery.paddingOf(context).bottom;
    final scheme = context.theme.colorScheme;
    return AnimatedBuilder(
      animation: _height,
      builder: (context, card) => SizedBox(
        height: _height.value,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: _height.value + inset,
          maxHeight: _height.value + inset,
          child: card,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 0, 9, 4),
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(36),
          child: ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomScrollView(
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  slivers: [_buildImageGrid()],
                ),
                _albumsButton(context),
                _handle(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Over the grid, which starts at the card's top edge.
  Widget _handle(BuildContext context) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: _handleHeight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (_) => _height.stop(),
          onVerticalDragUpdate: _onDrag,
          onVerticalDragEnd: _onDragEnd,
          child: Align(
            alignment: const Alignment(0, -0.5),
            child: Container(
              width: 38,
              height: 5,
              decoration: BoxDecoration(
                // Over any photo, and over the card in either look
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: Colors.black.withValues(alpha: 0.35), width: 0.5),
              ),
            ),
          ),
        ),
      );

  /// Comes in as the card is dragged taller.
  Widget _albumsButton(BuildContext context) => Positioned(
        top: _handleHeight,
        right: 14,
        child: AnimatedBuilder(
          animation: _height,
          builder: (context, button) {
            final shown = ((_height.value - _restingHeight - 40) / 80).clamp(0.0, 1.0);
            return IgnorePointer(ignoring: shown < 1, child: Opacity(opacity: shown, child: button));
          },
          child: GestureDetector(
            onTap: () => AttachmentActions.pickFromGallery(controller),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: context.theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text("Albums", style: context.theme.textTheme.bodyLarge),
            ),
          ),
        ),
      );

  Widget _filled(Widget child) => SliverFillRemaining(hasScrollBody: false, child: Center(child: child));

  Widget _buildStatus({
    required IconData icon,
    required String message,
    required String buttonLabel,
    required VoidCallback onPressed,
  }) =>
      _filled(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 36, color: context.theme.colorScheme.outline),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: context.theme.textTheme.bodySmall!.copyWith(color: context.theme.colorScheme.outline),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  shape: const StadiumBorder(),
                  backgroundColor: context.theme.colorScheme.primary,
                  foregroundColor: context.theme.colorScheme.onPrimary,
                ),
                onPressed: onPressed,
                child: Text(buttonLabel),
              ),
            ],
          ),
        ),
      );

  Widget _buildImageGrid() {
    if (_isLoadingImages && _images.isEmpty) return _filled(const CupertinoActivityIndicator());

    if (_permissionDenied) {
      return _buildStatus(
        icon: Icons.photo_library_outlined,
        message: "Photo access is required to browse your gallery.",
        buttonLabel: "Grant Access",
        onPressed: () async {
          final ps = await PhotoManager.requestPermissionExtend();
          if (ps.hasAccess) {
            await _loadImages();
          } else {
            await openAppSettings();
          }
        },
      );
    }

    // Access to a selection that is empty, or no photos at all. Android has no working way to ask for a new selection
    // from here (PhotoManager.presentLimited does nothing), so this goes to the app's settings.
    if (_images.isEmpty) {
      return _buildStatus(
        icon: Icons.photo_library_outlined,
        message: "No photos are accessible. Tap below to open Settings and update your photo access.",
        buttonLabel: "Open Settings",
        onPressed: openAppSettings,
      );
    }

    return SliverPadding(
      // The last row scrolls clear of the navigation bar
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) => SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            // Three on a phone, as in Messages, and more on an unfolded one
            crossAxisCount: math.max(3, (constraints.crossAxisExtent / 150).round()),
            crossAxisSpacing: 2,
            mainAxisSpacing: 2,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              if (index >= _images.length) {
                unawaited(_loadPage());
                return ColoredBox(color: context.theme.colorScheme.surfaceContainerHighest);
              }
              final image = _images[index];
              return AttachmentPhotoTile(
                key: ValueKey(image.id),
                data: image,
                controller: controller,
                onTap: () => unawaited(_toggle(image)),
              );
            },
            childCount: math.max(_imageCount, _images.length),
          ),
        ),
      ),
    );
  }
}
