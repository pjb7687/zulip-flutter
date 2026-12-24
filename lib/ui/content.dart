import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../store/conversation_images.dart' show fullImageSrc;
import '../store/store.dart';
import 'common.dart';
import 'image_viewer.dart';
import 'network_image.dart';
import 'theme.dart';
import '../api/uri_origin.dart';

/// Colors for message content on one kind of background.
class ContentColors {
  const ContentColors({
    required this.text,
    required this.secondary,
    required this.link,
    required this.underlineLinks,
    required this.codeBackground,
    required this.quoteBar,
    required this.mention,
    required this.mentionBackground,
    required this.border,
  });

  final Color text;
  final Color secondary;
  final Color link;
  final bool underlineLinks;
  final Color codeBackground;
  final Color quoteBar;
  final Color mention;
  final Color mentionBackground;
  final Color border;

  /// For a chat bubble: ours (on the brand color) or someone else's.
  factory ContentColors.bubble(BuildContext context, {required bool mine}) {
    final c = AppColors.of(context);
    if (mine) {
      final on = c.onBubbleMine;
      return ContentColors(
        text: on,
        secondary: on.withValues(alpha: 0.78),
        link: on,
        underlineLinks: true,
        codeBackground: Colors.white.withValues(alpha: 0.16),
        quoteBar: Colors.white.withValues(alpha: 0.55),
        mention: on,
        mentionBackground: Colors.white.withValues(alpha: 0.2),
        border: Colors.white.withValues(alpha: 0.28),
      );
    }
    return ContentColors(
      text: c.onBubbleOther,
      secondary: c.textSecondary,
      // A link's own blue, apart from mentions in the brand color.
      link: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF7CB8FF) : const Color(0xFF0B63CE),
      underlineLinks: true,
      codeBackground: c.codeBackground,
      quoteBar: c.textTertiary.withValues(alpha: 0.5),
      mention: c.mention,
      mentionBackground: c.mention.withValues(alpha: 0.1),
      border: c.divider,
    );
  }
}

const _monospace = 'monospace';

/// A Zulip message's HTML as Flutter widgets.
class MessageContent extends StatefulWidget {
  const MessageContent({super.key, required this.html, required this.colors});

  final String html;
  final ContentColors colors;

  @override
  State<MessageContent> createState() => _MessageContentState();
}

class _MessageContentState extends State<MessageContent> {
  final _recognizers = <GestureRecognizer>[];
  late dom.DocumentFragment _fragment;

  @override
  void initState() {
    super.initState();
    _fragment = html_parser.parseFragment(widget.html);
  }

  @override
  void didUpdateWidget(MessageContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) _fragment = html_parser.parseFragment(widget.html);
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final renderer = _Renderer(
      context: context,
      store: StoreScope.of(context),
      colors: widget.colors,
      recognizers: _recognizers,
      base: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        height: 1.45,
        letterSpacing: -0.2,
        color: widget.colors.text,
      ),
    );
    try {
      return renderer.blocks(_fragment.nodes);
    } catch (e, stack) {
      // A message we can't draw, like one with a malformed link, shows as
      // its text: it must not take the rest of the conversation with it.
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: stack, library: 'message content'));
      _disposeRecognizers();
      return Text(_fragment.text ?? '', style: renderer.base);
    }
  }
}

bool _isBlank(dom.Node node) => node is dom.Text && node.text.trim().isEmpty;

const _blockTags = {
  'p', 'div', 'blockquote', 'ul', 'ol', 'pre', 'hr', 'table', //
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
};

bool _isBlock(dom.Node node) =>
    node is dom.Element &&
    (_blockTags.contains(node.localName) ||
        (node.localName == 'span' && node.classes.contains('katex-display')));

/// The characters for an emoji from its `emoji-1f44d`-style class.
String? _emojiFromClasses(dom.Element element) {
  for (final c in element.classes) {
    if (!c.startsWith('emoji-')) continue;
    final codes = c.substring(6).split('-').map((h) => int.tryParse(h, radix: 16));
    if (codes.any((c) => c == null)) return null;
    return String.fromCharCodes(codes.cast<int>());
  }
  return null;
}

/// The TeX source of a rendered formula.
String _tex(dom.Element element) =>
    element.querySelector('annotation')?.text.trim() ?? element.text.trim();

class _Renderer {
  _Renderer({
    required this.context,
    required this.store,
    required this.colors,
    required this.recognizers,
    required this.base,
  });

  final BuildContext context;
  final ZulipStore store;
  final ContentColors colors;
  final List<GestureRecognizer> recognizers;
  final TextStyle base;

  // Blocks.

  Widget blocks(List<dom.Node> nodes) {
    final children = <Widget>[];
    final inline = <dom.Node>[];
    void flush() {
      if (inline.any((n) => !_isBlank(n))) children.add(paragraph(List.of(inline)));
      inline.clear();
    }

    for (final node in nodes) {
      if (_isBlock(node)) {
        flush();
        final widget = block(node as dom.Element);
        if (widget != null) children.add(widget);
      } else {
        inline.add(node);
      }
    }
    flush();
    if (children.isEmpty) return const SizedBox.shrink();
    if (children.length == 1) return children.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: children,
    );
  }

  Widget? block(dom.Element el) {
    final classes = el.classes;
    switch (el.localName) {
      case 'p':
        return paragraph(el.nodes);
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final level = int.parse(el.localName!.substring(1));
        final size = switch (level) { 1 => 20.0, 2 => 18.0, 3 => 17.0, _ => 16.0 };
        return paragraph(el.nodes,
            style: base.copyWith(fontSize: size, fontWeight: FontWeight.w700, height: 1.35));
      case 'blockquote':
        return Container(
          padding: const EdgeInsets.only(left: 10),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: colors.quoteBar, width: 3)),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: colors.secondary),
            child: _Renderer(
              context: context,
              store: store,
              colors: colors,
              recognizers: recognizers,
              base: base.copyWith(color: colors.secondary),
            ).blocks(el.nodes),
          ),
        );
      case 'ul' || 'ol':
        return list(el, ordered: el.localName == 'ol');
      case 'pre':
        return codeBlock(el.text);
      case 'hr':
        return Container(height: 1, color: colors.border, margin: const EdgeInsets.symmetric(vertical: 4));
      case 'table':
        return table(el);
      case 'span':
        return mathBlock(_tex(el));
    }
    if (classes.contains('codehilite')) {
      return codeBlock(el.querySelector('pre')?.text ?? el.text);
    }
    if (classes.contains('message_inline_image')) return inlineImage(el);
    if (classes.contains('youtube-video')) return inlineImage(el, play: true);
    if (classes.contains('message_inline_video')) return videoLink(el);
    if (classes.contains('message_embed')) return embed(el);
    if (classes.contains('spoiler-block')) {
      final header = el.querySelector('.spoiler-header');
      final content = el.querySelector('.spoiler-content');
      return _Spoiler(
        header: header == null || header.text.trim().isEmpty ? null : blocks(header.nodes),
        content: content == null ? const SizedBox.shrink() : blocks(content.nodes),
        colors: colors,
      );
    }
    return blocks(el.nodes);
  }

  Widget paragraph(List<dom.Node> nodes, {TextStyle? style}) {
    final s = style ?? base;
    final spans = <InlineSpan>[];
    for (final node in nodes) {
      spans.addAll(inline(node, s));
    }
    // Leading and trailing newlines from the HTML's layout are not content.
    while (spans.isNotEmpty && spans.first is TextSpan && (spans.first as TextSpan).text?.trim() == '') {
      spans.removeAt(0);
    }
    return Text.rich(TextSpan(style: s, children: spans));
  }

  Widget list(dom.Element el, {required bool ordered}) {
    final start = int.tryParse(el.attributes['start'] ?? '') ?? 1;
    var n = start;
    final items = <Widget>[];
    for (final li in el.children.where((c) => c.localName == 'li')) {
      final marker = ordered ? '${n++}.' : '•';
      items.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: ordered ? 22 : 16,
            child: Text(marker, style: base.copyWith(color: colors.secondary)),
          ),
          Flexible(child: blocks(li.nodes)),
        ],
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: items,
    );
  }

  Widget codeBlock(String code) => Container(
        decoration: BoxDecoration(
          color: colors.codeBackground,
          borderRadius: BorderRadius.circular(10),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text(
            code.replaceFirst(RegExp(r'\n$'), ''),
            style: base.copyWith(fontFamily: _monospace, fontSize: 13, height: 1.5, letterSpacing: 0),
          ),
        ),
      );

  Widget mathBlock(String tex) => codeBlock(tex);

  Widget table(dom.Element el) {
    final rows = el.querySelectorAll('tr');
    if (rows.isEmpty) return const SizedBox.shrink();
    final width = rows.map((r) => r.children.length).reduce((a, b) => a > b ? a : b);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: colors.border, borderRadius: BorderRadius.circular(8)),
          children: [
            for (final row in rows)
              TableRow(
                decoration: row.children.any((c) => c.localName == 'th')
                    ? BoxDecoration(color: colors.codeBackground)
                    : null,
                children: [
                  for (var i = 0; i < width; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: i < row.children.length
                          ? paragraph(row.children[i].nodes,
                              style: row.children[i].localName == 'th'
                                  ? base.copyWith(fontWeight: FontWeight.w600)
                                  : base)
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget inlineImage(dom.Element el, {bool play = false}) {
    final link = el.querySelector('a');
    final img = el.querySelector('img');
    final src = img?.attributes['src'];
    if (src == null) return const SizedBox.shrink();
    final loading = img!.classes.contains('image-loading-placeholder');
    final href = link?.attributes['href'];
    double? aspect;
    final dims = img.attributes['data-original-dimensions']?.split('x');
    if (dims != null && dims.length == 2) {
      final w = double.tryParse(dims[0]);
      final h = double.tryParse(dims[1]);
      if (w != null && h != null && w > 0 && h > 0) aspect = w / h;
    }
    final full = play ? null : fullImageSrc(img, href);
    return _ContentImage(
      url: store.resolveUrl(src),
      fullUrl: full == null ? null : store.resolveUrl(full),
      link: play && href != null ? store.resolveUrl(href) : null,
      aspectRatio: aspect,
      loading: loading,
      play: play,
      colors: colors,
    );
  }

  Widget videoLink(dom.Element el) {
    final href = el.querySelector('a')?.attributes['href'];
    if (href == null) return const SizedBox.shrink();
    final url = store.resolveUrl(href);
    return _Card(
      colors: colors,
      onTap: () => openLink(context, store, url),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.play_circle_fill_rounded, size: 32, color: colors.link),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            Uri.decodeComponent(url.pathSegments.isEmpty ? href : url.pathSegments.last),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: base.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
      ]),
    );
  }

  Widget embed(dom.Element el) {
    final titleLink = el.querySelector('.message_embed_title a');
    final title = titleLink?.text.trim() ?? '';
    final description = el.querySelector('.message_embed_description')?.text.trim() ?? '';
    final href = titleLink?.attributes['href'] ?? el.querySelector('a')?.attributes['href'];
    if (href == null || (title.isEmpty && description.isEmpty)) return const SizedBox.shrink();
    final url = store.resolveUrl(href);
    return _Card(
      colors: colors,
      onTap: () => openLink(context, store, url),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(url.host,
              style: base.copyWith(fontSize: 12, color: colors.secondary, height: 1.3)),
          if (title.isNotEmpty)
            Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: base.copyWith(fontWeight: FontWeight.w600, height: 1.35)),
          if (description.isNotEmpty)
            Text(description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: base.copyWith(fontSize: 13, color: colors.secondary, height: 1.4)),
        ],
      ),
    );
  }

  // Inline content.

  TextStyle _linkStyle(TextStyle style) => style.copyWith(
        color: colors.link,
        decoration: colors.underlineLinks ? TextDecoration.underline : null,
        decorationColor: colors.link,
        fontWeight: colors.underlineLinks ? null : FontWeight.w500,
      );

  /// [text] with its telephone numbers as links that call them.
  List<InlineSpan> phoneSpans(String text, TextStyle linkStyle) {
    final spans = <InlineSpan>[];
    var at = 0;
    for (final match in phoneNumberPattern.allMatches(text)) {
      if (match.start > at) spans.add(TextSpan(text: text.substring(at, match.start)));
      final number = match[0]!;
      final recognizer = TapGestureRecognizer()..onTap = () => launchUrl(telUri(number));
      recognizers.add(recognizer);
      spans.add(TextSpan(text: number, style: linkStyle, recognizer: recognizer));
      at = match.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return spans;
  }

  List<InlineSpan> inline(dom.Node node, TextStyle style) {
    if (node is dom.Text) {
      final text = node.text.replaceAll('\n', '');
      if (text.isEmpty) return const [];
      // On a phone, telephone numbers call (not in a link or code).
      if (_dialable && !_inLinkOrCode(node)) return phoneSpans(text, _linkStyle(style));
      return [TextSpan(text: text)];
    }
    if (node is! dom.Element) return const [];
    final el = node;
    final classes = el.classes;
    List<InlineSpan> children(TextStyle s) => [
          for (final child in el.nodes) ...inline(child, s),
        ];
    InlineSpan styled(TextStyle s) => TextSpan(style: s, children: children(s));

    switch (el.localName) {
      case 'br':
        return const [TextSpan(text: '\n')];
      case 'strong' || 'b':
        return [styled(style.copyWith(fontWeight: FontWeight.w700))];
      case 'em' || 'i':
        return [styled(style.copyWith(fontStyle: FontStyle.italic))];
      case 'del' || 's':
        return [styled(style.copyWith(decoration: TextDecoration.lineThrough))];
      case 'code':
        return [
          TextSpan(
            text: ' ${el.text} ',
            style: style.copyWith(
              fontFamily: _monospace,
              fontSize: (style.fontSize ?? 15) * 0.88,
              letterSpacing: 0,
              backgroundColor: colors.codeBackground,
            ),
          ),
        ];
      case 'a':
        final href = el.attributes['href'];
        final linkStyle = _linkStyle(style);
        if (href == null) return [styled(linkStyle)];
        final url = store.resolveUrl(href);
        final recognizer = TapGestureRecognizer()..onTap = () => openLink(context, store, url);
        recognizers.add(recognizer);
        return [linkSpan(children(linkStyle), linkStyle, recognizer)];
      case 'img':
        final src = el.attributes['src'];
        if (src == null) return const [];
        final size = (style.fontSize ?? 15) * 1.3;
        if (classes.contains('emoji')) {
          return [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: networkImage(
                store.resolveUrl(src).toString(),
                width: size,
                height: size,
                errorBuilder: (_, _, _) => Text(el.attributes['alt'] ?? ''),
              ),
            ),
          ];
        }
        // A picture written into the text with `![...](...)`, like a
        // pasted screenshot: a thumbnail, the original at data-original-src.
        final original = classes.contains('inline-image') ? fullImageSrc(el, el.attributes['data-original-src']) : null;
        double? aspect;
        final dims = el.attributes['data-original-dimensions']?.split('x');
        if (dims != null && dims.length == 2) {
          final w = double.tryParse(dims[0]);
          final h = double.tryParse(dims[1]);
          if (w != null && h != null && w > 0 && h > 0) aspect = w / h;
        }
        return [
          WidgetSpan(
            child: _ContentImage(
              url: store.resolveUrl(src),
              fullUrl: original == null ? null : store.resolveUrl(original),
              aspectRatio: original == null ? null : aspect,
              loading: classes.contains('image-loading-placeholder'),
              colors: colors,
              maxWidth: original == null ? 160 : 240,
            ),
          ),
        ];
      case 'time':
        final time = DateTime.tryParse(el.attributes['datetime'] ?? '');
        if (time == null) return children(style);
        final local = time.toLocal();
        return [
          TextSpan(
            text: ' ${(StoreScope.maybeOf(context)?.settings.user['twenty_four_hour_time'] == true
                    ? DateFormat.yMMMEd(context.localeName).add_Hm()
                    : DateFormat.yMMMEd(context.localeName).add_jm())
                .format(local)} ',
            style: style.copyWith(backgroundColor: colors.codeBackground),
          ),
        ];
      case 'span':
        if (classes.contains('emoji')) {
          final emoji = _emojiFromClasses(el);
          return [TextSpan(text: emoji ?? el.text)];
        }
        if (classes.contains('user-mention') ||
            classes.contains('user-group-mention') ||
            classes.contains('topic-mention')) {
          final me = el.attributes['data-user-id'] == '${store.selfUserId}' ||
              el.attributes['data-user-id'] == '*';
          return [
            TextSpan(
              text: el.text,
              style: style.copyWith(
                color: colors.mention,
                fontWeight: FontWeight.w600,
                backgroundColor: me ? colors.mentionBackground : null,
              ),
            ),
          ];
        }
        if (classes.contains('highlight')) {
          // A word a search found.
          return [styled(style.copyWith(backgroundColor: const Color(0xFFFFE27A), color: const Color(0xFF1B1B1B)))];
        }
        if (classes.contains('katex')) {
          return [
            TextSpan(
              text: _tex(el),
              style: style.copyWith(fontFamily: _monospace, fontSize: (style.fontSize ?? 15) * 0.9),
            ),
          ];
        }
        return children(style);
    }
    return children(style);
  }
}

/// A link's text: in the link's [style], and tappable everywhere.
///
/// Whether this device makes calls: a phone's telephone numbers are links.
bool get _dialable => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

bool _inLinkOrCode(dom.Node node) {
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    if (const {'a', 'code', 'pre'}.contains(parent.localName)) return true;
  }
  return false;
}

/// Korean telephone numbers as people write them: mobile (010-1234-5678),
/// with an area code (02-123-4567, 051-510-1234), 070 and 050x numbers,
/// with +82, and company numbers (1588-1234, with the hyphen only).  Not
/// inside longer runs of digits.
final phoneNumberPattern = RegExp(
  r'(?<![\d+])(?:'
  r'(?:\+82[-. ]?|0)(?:1[016789]|2|[3-6][1-5]|70|50[2-8])[-. )]?\d{3,4}[-. ]?\d{4}'
  r'|(?:15|16|18)\d{2}-\d{4}'
  r')(?!\d)',
);

/// A `tel:` link to [number]: its digits, and + for a country code.
Uri telUri(String number) => Uri(scheme: 'tel', path: number.replaceAll(RegExp(r'[^\d+]'), ''));

/// A span's recognizer only hears taps on its own text, not its children's,
/// so every piece of the link's text gets it; the style stays on the outer
/// span, which the pieces inherit.
TextSpan linkSpan(List<InlineSpan> children, TextStyle style, GestureRecognizer recognizer) =>
    TextSpan(style: style, children: [for (final span in children) _linked(span, recognizer)]);

InlineSpan _linked(InlineSpan span, GestureRecognizer recognizer) => span is TextSpan
    ? TextSpan(
        text: span.text,
        style: span.style,
        recognizer: span.recognizer ?? recognizer,
        children: span.children?.map((c) => _linked(c, recognizer)).toList(),
      )
    : span;

/// Opens a link from a message.  Files uploaded to the organization need
/// our credentials, so they open through a short-lived URL from the server.
Future<void> openLink(BuildContext context, ZulipStore store, Uri url) async {
  var target = url;
  if (url.originOrNull == store.api.realmUrl.origin && url.path.startsWith('/user_uploads/')) {
    try {
      final json = await store.api.get('user_uploads/${url.path.substring('/user_uploads/'.length)}');
      target = store.resolveUrl(json['url'] as String);
    } on Object {
      // Fall back to the plain URL; the browser may be logged in.
    }
  }
  await launchUrl(target, mode: LaunchMode.externalApplication);
}

class _Card extends StatelessWidget {
  const _Card({required this.child, required this.colors, this.onTap});

  final Widget child;
  final ContentColors colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: colors.codeBackground,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: child,
          ),
        ),
      );
}

/// An image in a message: tap to see it full screen, or to open [link].
class _ContentImage extends StatelessWidget {
  const _ContentImage({
    required this.url,
    required this.colors,
    this.fullUrl,
    this.link,
    this.aspectRatio,
    this.loading = false,
    this.play = false,
    this.maxWidth = 240,
  });

  final Uri url;
  final Uri? fullUrl;
  final Uri? link;
  final double? aspectRatio;
  final bool loading;
  final bool play;
  final double maxWidth;
  final ContentColors colors;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    // The picture's own shape, whole (never cropped), in a box at most
    // [maxWidth] wide and a little taller than that. Without its size from
    // the server, the picture itself gives it once loaded.
    final maxHeight = maxWidth * 1.25;
    double? width;
    double? height;
    if (aspectRatio case final ratio?) {
      width = math.min(maxWidth, maxHeight * ratio).clamp(40.0, maxWidth);
      height = math.min(width / ratio, maxHeight);
    }
    final placeholder = Container(
      width: width ?? maxWidth,
      height: height ?? maxWidth * 3 / 4,
      color: colors.codeBackground,
      alignment: Alignment.center,
      child: loading
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: colors.secondary))
          : Icon(Icons.image_outlined, color: colors.secondary),
    );
    final image = loading
        ? placeholder
        : networkImage(
            url.toString(),
            headers: store.headersFor(url),
            width: width,
            height: height,
            fit: BoxFit.contain,
            frameBuilder: (context, child, frame, sync) => sync || frame != null
                ? AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: child)
                : placeholder,
            errorBuilder: (_, _, _) => placeholder,
          );
    // A hand under the mouse: it opens.
    return MouseRegion(
      cursor: loading ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          if (link != null) {
            openLink(context, store, link!);
          } else if (!loading) {
            final gallery = ImageGalleryScope.maybeOf(context);
            Navigator.of(context).push(ImageViewerPage.route(fullUrl ?? url,
                preview: url,
                messageId: gallery?.messageId,
                narrow: gallery?.narrow,
                loaded: List.of(LoadedMessagesScope.of(context) ?? const [])));
          }
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(alignment: Alignment.center, children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
              child: image,
            ),
            if (play)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Spoiler extends StatefulWidget {
  const _Spoiler({required this.header, required this.content, required this.colors});

  final Widget? header;
  final Widget content;
  final ContentColors colors;

  @override
  State<_Spoiler> createState() => _SpoilerState();
}

class _SpoilerState extends State<_Spoiler> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          border: Border.all(color: widget.colors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: widget.header ??
                        Text(context.l10n.spoiler,
                            style: TextStyle(
                                color: widget.colors.secondary, fontWeight: FontWeight.w500)),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(Icons.expand_more_rounded, size: 20, color: widget.colors.secondary),
                  ),
                ]),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.topLeft,
              child: _open
                  ? Padding(padding: const EdgeInsets.fromLTRB(10, 0, 10, 10), child: widget.content)
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      );
}

/// A message's HTML as one line of plain text, for previews and copying.
///
/// Images become [image] and the rest of the layout becomes spaces, or
/// newlines when [keepLines] is set.
String plainText(String html, {String image = '', bool keepLines = false}) {
  final out = StringBuffer();
  void walk(dom.Node node) {
    if (node is dom.Text) {
      out.write(node.text.replaceAll('\n', ''));
      return;
    }
    if (node is! dom.Element) return;
    final classes = node.classes;
    if (node.localName == 'span' && classes.contains('emoji')) {
      out.write(_emojiFromClasses(node) ?? node.text);
      return;
    }
    if (node.localName == 'img') {
      out.write(classes.contains('emoji') ? (node.attributes['alt'] ?? '') : image);
      return;
    }
    if (classes.contains('message_inline_image') || classes.contains('youtube-video')) {
      if (image.isNotEmpty) out.write(' $image ');
      return;
    }
    if (classes.contains('message_embed')) return;
    if (classes.contains('katex') || classes.contains('katex-display')) {
      out.write(_tex(node));
      return;
    }
    if (node.localName == 'br') {
      out.write(keepLines ? '\n' : ' ');
      return;
    }
    if (node.localName == 'pre') {
      out.write(keepLines ? '\n${node.text.trimRight()}\n' : ' ${node.text} ');
      return;
    }
    for (final child in node.nodes) {
      walk(child);
    }
    if (_isBlock(node) || node.localName == 'li') out.write(keepLines ? '\n' : ' ');
  }

  for (final node in html_parser.parseFragment(html).nodes) {
    walk(node);
  }
  final text = out.toString();
  if (keepLines) {
    return text.replaceAll(RegExp(r'[ \t]+\n'), '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}
