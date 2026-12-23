import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../api/http_client.dart';
import '../api/models.dart';
import '../store/conversation_images.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'common.dart';
import 'network_image.dart';

/// The message and conversation an image is shown in, so the viewer can go
/// through the conversation's other pictures.  Set around each message's
/// content in a chat.
class ImageGalleryScope extends InheritedWidget {
  const ImageGalleryScope({super.key, required this.messageId, required this.narrow, required super.child});

  final int messageId;
  final Narrow narrow;

  static ImageGalleryScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ImageGalleryScope>();

  @override
  bool updateShouldNotify(ImageGalleryScope oldWidget) =>
      oldWidget.messageId != messageId || oldWidget.narrow != narrow;
}

/// Images full screen, to pinch and pan.  Opened from a message, it goes
/// on to the conversation's other pictures, by swiping or the arrows,
/// fetching them a page at a time; … lists them all.
/// The messages a chat has loaded, for the image viewer to page through
/// their pictures too (see [ConversationImages]).  Read when a picture is
/// tapped, so nothing depends on it.
class LoadedMessagesScope extends InheritedWidget {
  const LoadedMessagesScope({super.key, required this.messages, required super.child});

  final List<Message> messages;

  static List<Message>? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LoadedMessagesScope>()?.messages;

  @override
  bool updateShouldNotify(LoadedMessagesScope oldWidget) => false;
}

class ImageViewerPage extends StatefulWidget {
  const ImageViewerPage({super.key, required this.url, this.preview, this.messageId, this.narrow, this.loaded = const []});

  final Uri url;

  /// A smaller copy, likely cached already, to show while [url] loads.
  final Uri? preview;

  /// The message the image is in and its conversation, to page through.
  final int? messageId;
  final Narrow? narrow;

  /// The messages the chat had loaded when the picture was tapped.
  final List<Message> loaded;

  static Route<void> route(Uri url, {Uri? preview, int? messageId, Narrow? narrow, List<Message> loaded = const []}) =>
      PageRouteBuilder(
    opaque: false,
    pageBuilder: (_, _, _) =>
        ImageViewerPage(url: url, preview: preview, messageId: messageId, narrow: narrow, loaded: loaded),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );

  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage> {
  static const _clipboard = MethodChannel('zulip/clipboard');

  ConversationImages? _gallery;

  /// What the pages show: the one image until the conversation's are in.
  late List<({Uri full, Uri? thumb, ConversationImage? image})> _pages = [
    (full: widget.url, thumb: widget.preview, image: null),
  ];
  final _controller = PageController();
  int _index = 0;

  /// While zoomed in, a drag pans the picture instead of turning the page.
  bool _zoomed = false;

  /// The previous and next buttons show for a moment after the viewer
  /// opens, a page turn or a tap, then fade away.
  bool _arrows = true;
  Timer? _arrowsTimer;

  void _showArrows() {
    _arrowsTimer?.cancel();
    if (!_arrows) setState(() => _arrows = true);
    _arrowsTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _arrows = false);
    });
  }

  void _toggleArrows() {
    if (_arrows) {
      _arrowsTimer?.cancel();
      setState(() => _arrows = false);
    } else {
      _showArrows();
    }
  }

  /// Shows page [page] once the pages just set are laid out: before that,
  /// the old, shorter list clamps the jump to another picture.
  void _jumpAfterLayout(int page) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.hasClients && _controller.page?.round() != page) _controller.jumpToPage(page);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final narrow = widget.narrow;
    final messageId = widget.messageId;
    if (_gallery == null && narrow != null && messageId != null) {
      final store = StoreScope.of(context);
      _gallery = ConversationImages(store.api, narrow, store.resolveUrl, loaded: widget.loaded);
      _openAround(messageId, widget.url, widget.preview);
    }
  }

  /// Loads the pictures around [messageId] and shows the one at [full].
  Future<void> _openAround(int messageId, Uri full, Uri? thumb) async {
    final gallery = _gallery!;
    try {
      await gallery.around(messageId);
    } on Object {
      return; // The one image still shows.
    }
    if (!mounted) return;
    final at = gallery.images.indexWhere((i) => i.full == full || i.thumb == thumb);
    if (at < 0) return;
    setState(() {
      _pages = _fromGallery();
      _index = at;
      _zoomed = false;
    });
    _jumpAfterLayout(at);
    _showArrows();
    _maybeLoadMore();
  }

  List<({Uri full, Uri? thumb, ConversationImage? image})> _fromGallery() => [
    for (final i in _gallery!.images) (full: i.full, thumb: i.thumb, image: i),
  ];

  /// Near either end, the next page of pictures.
  Future<void> _maybeLoadMore() async {
    final gallery = _gallery;
    if (gallery == null || !gallery.loaded) return;
    if (_index < 3 && !gallery.foundOldest) {
      try {
        final added = await gallery.older();
        if (added > 0 && mounted) {
          setState(() {
            _pages = _fromGallery();
            _index += added;
          });
          _jumpAfterLayout(_index);
        }
      } on Object {
        // Try again at the next page turn.
      }
    }
    if (_index > _pages.length - 4 && !gallery.foundNewest) {
      try {
        await gallery.newer();
        if (mounted) setState(() => _pages = _fromGallery());
      } on Object {
        // Try again at the next page turn.
      }
    }
  }

  void _turn(int by) {
    final to = _index + by;
    if (to < 0 || to >= _pages.length) return;
    _showArrows();
    _controller.animateToPage(to, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  Future<void> _showAll() async {
    final narrow = widget.narrow;
    if (narrow == null) return;
    final picked = await Navigator.push<ConversationImage>(
      context,
      MaterialPageRoute(builder: (_) => ConversationImagesPage(narrow: narrow)),
    );
    if (picked == null || !mounted) return;
    final at = _pages.indexWhere((p) => p.full == picked.full);
    if (at >= 0) {
      _controller.jumpToPage(at);
    } else {
      await _openAround(picked.messageId, picked.full, picked.thumb);
    }
  }

  Uri get _current => _pages[_index].full;

  String get _name {
    final url = _current;
    final last = url.pathSegments.isEmpty ? '' : url.pathSegments.last;
    return last.contains('.') ? Uri.decodeComponent(last) : 'image.png';
  }

  /// The image itself, at full size; likely cached by the HTTP client.
  Future<Uint8List> _bytes(ZulipStore store) async {
    final url = _current;
    final response = await sharedHttpClient.get(url, headers: store.headersFor(url));
    if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
    return response.bodyBytes;
  }

  /// Puts the image, not its address, on the clipboard.
  Future<void> _copy(ZulipStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await _clipboard.invokeMethod<void>('copyImage', {'bytes': await _bytes(store), 'name': _name});
      messenger.showSnackBar(SnackBar(content: Text(l10n.imageCopied)));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    }
  }

  Future<void> _save(ZulipStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      if (!await Gal.hasPermission() && !await Gal.requestPermission()) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.imageSaveDenied)));
        return;
      }
      final name = _name;
      final dot = name.lastIndexOf('.');
      await Gal.putImageBytes(await _bytes(store), name: dot > 0 ? name.substring(0, dot) : name);
      messenger.showSnackBar(SnackBar(content: Text(l10n.imageSaved)));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    }
  }

  /// On a computer, the picture into the Downloads folder, under a name
  /// not taken there yet.
  Future<void> _download(ZulipStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      final dir = await getDownloadsDirectory();
      if (dir == null) throw Exception('no Downloads folder');
      final name = _name;
      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name;
      final ext = dot > 0 ? name.substring(dot) : '';
      var file = File('${dir.path}${Platform.pathSeparator}$name');
      for (var n = 1; await file.exists(); n++) {
        file = File('${dir.path}${Platform.pathSeparator}$stem ($n)$ext');
      }
      await file.writeAsBytes(await _bytes(store), flush: true);
      messenger.showSnackBar(SnackBar(content: Text(l10n.imageDownloaded)));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    }
  }

  @override
  void dispose() {
    _arrowsTimer?.cancel();
    _controller.dispose();
    _gallery?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l10n = context.l10n;
    final gallery = _gallery;
    final hasPrevious = _index > 0;
    final hasNext = _index < _pages.length - 1;
    final image = _pages[_index].image;
    Widget button(IconData icon, VoidCallback? onPressed, {String? tooltip, double size = 26}) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, color: onPressed == null ? Colors.white24 : Colors.white, size: size),
      style: IconButton.styleFrom(backgroundColor: Colors.black38),
    );

    // With a keyboard: Esc closes the viewer, the arrow keys turn the page.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.maybePop(context),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_index > 0) _turn(-1);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_index < _pages.length - 1) _turn(1);
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          // Expand, or the stack shrinks to the buttons and the image with it.
          body: Stack(
            fit: StackFit.expand,
            children: [
              // A tap on the picture shows or hides the previous and next buttons.
              // On a computer a right click opens the picture's menu: copy, download.
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _toggleArrows,
                onSecondaryTap: desktopRightClick(
                  () => showContextMenu(
                    context,
                    actions: [
                      SheetAction(icon: Icons.copy_rounded, label: l10n.imageCopy, onTap: () => _copy(store)),
                      SheetAction(icon: Icons.download_rounded, label: l10n.imageDownload, onTap: () => _download(store)),
                    ],
                  ),
                ),
                child: PageView.builder(
                  controller: _controller,
                  physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                  itemCount: _pages.length,
                  onPageChanged: (i) {
                    setState(() {
                      _index = i;
                      _zoomed = false;
                    });
                    _showArrows();
                    _maybeLoadMore();
                  },
                  itemBuilder: (context, i) => _ZoomableImage(
                    key: ValueKey(_pages[i].full),
                    full: _pages[i].full,
                    thumb: _pages[i].thumb,
                    onZoomed: (zoomed) {
                      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
                    },
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          button(Icons.close_rounded, () => Navigator.pop(context), size: 28),
                          const Spacer(),
                          button(Icons.copy_rounded, () => _copy(store), tooltip: l10n.imageCopy, size: 24),
                          const SizedBox(width: 8),
                          button(Icons.download_rounded, () => _save(store), tooltip: l10n.imageSave),
                          if (gallery != null) ...[
                            const SizedBox(width: 8),
                            button(Icons.more_horiz_rounded, _showAll, tooltip: l10n.imagesAll),
                          ],
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (gallery != null && !_zoomed)
                      IgnorePointer(
                        ignoring: !_arrows,
                        child: AnimatedOpacity(
                          opacity: _arrows ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              children: [
                                button(
                                  Icons.chevron_left_rounded,
                                  hasPrevious ? () => _turn(-1) : null,
                                  tooltip: l10n.imagePrevious,
                                  size: 32,
                                ),
                                const Spacer(),
                                button(
                                  Icons.chevron_right_rounded,
                                  hasNext ? () => _turn(1) : null,
                                  tooltip: l10n.imageNext,
                                  size: 32,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (image != null)
                      Container(
                        margin: const EdgeInsets.all(12),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(12)),
                        child: Text(
                          '${image.sender} · ${DateFormat.yMMMd(context.localeName).add_jm().format(image.time)}',
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One picture: the preview while the picture loads, then the picture,
/// to pinch and pan.
class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({super.key, required this.full, this.thumb, required this.onZoomed});

  final Uri full;
  final Uri? thumb;
  final ValueChanged<bool> onZoomed;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    Widget network(Uri u, {ImageFrameBuilder? frameBuilder}) => networkImage(
      u.toString(),
      headers: store.headersFor(u),
      fit: BoxFit.contain,
      frameBuilder: frameBuilder,
      errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
    );
    final thumb = widget.thumb;
    return InteractiveViewer(
      transformationController: _transform,
      maxScale: 5,
      onInteractionEnd: (_) => widget.onZoomed(_transform.value.getMaxScaleOnAxis() > 1.01),
      child: Center(
        child: network(
          widget.full,
          frameBuilder: (context, child, frame, sync) => sync || frame != null
              ? child
              : thumb != null && thumb != widget.full
              ? network(thumb)
              : const CircularProgressIndicator(color: Colors.white),
        ),
      ),
    );
  }
}

/// Every picture in a conversation, newest first, fetched a page at a time
/// as the list is scrolled.  Picking one returns it.
class ConversationImagesPage extends StatefulWidget {
  const ConversationImagesPage({super.key, required this.narrow});

  final Narrow narrow;

  @override
  State<ConversationImagesPage> createState() => _ConversationImagesPageState();
}

class _ConversationImagesPageState extends State<ConversationImagesPage> {
  ConversationImages? _images;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_images == null) {
      final store = StoreScope.of(context);
      _images = ConversationImages(store.api, widget.narrow, store.resolveUrl)..addListener(_changed);
      _images!.newest().catchError((Object e) {
        if (mounted) setState(() => _error = e);
      });
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _images?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final images = _images!;
    final shown = images.images.reversed.toList();
    final more = images.loaded && !images.foundOldest;
    Widget body;
    if (_error != null) {
      body = EmptyState(icon: Icons.error_outline_rounded, text: context.l10n.actionFailed('$_error'));
    } else if (!images.loaded) {
      body = const Center(child: Loading());
    } else if (shown.isEmpty && !more) {
      body = EmptyState(icon: Icons.image_outlined, text: context.l10n.imagesNone);
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          // Near the end: the next page, while the rest is still being read.
          if (more && n.metrics.extentAfter < 800) images.older().catchError((Object _) => 0);
          return false;
        },
        child: GridView.builder(
          padding: const EdgeInsets.all(2),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
          ),
          itemCount: shown.length + (more ? 1 : 0),
          itemBuilder: (context, i) {
            if (i >= shown.length) {
              // The end so far: ask for more even if nothing scrolled.
              images.older().catchError((Object _) => 0);
              return const Center(child: Loading());
            }
            final image = shown[i];
            return GestureDetector(
              onTap: () => Navigator.pop(context, image),
              child: networkImage(
                image.thumb.toString(),
                headers: store.headersFor(image.thumb),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Colors.black12, child: Icon(Icons.broken_image_outlined)),
              ),
            );
          },
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.imagesAll)),
      body: body,
    );
  }
}
