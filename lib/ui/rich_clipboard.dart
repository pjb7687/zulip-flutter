import 'package:flutter/services.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// Text with its formatting on the system clipboard: a message copied goes
/// as its Markdown (what Zulip takes) and as HTML (for apps that take rich
/// text: mail, documents); rich text pasted into a message comes in as
/// Markdown.  The platform side is the channel zulip/clipboard
/// (MainActivity.kt, AppDelegate.swift, MainFlutterWindow.swift,
/// flutter_window.cpp, my_application.cc); without it, plain text only.
abstract final class RichClipboard {
  static const _channel = MethodChannel('zulip/clipboard');

  /// The text of our own last copy: pasted back, it goes in as it was,
  /// not through its HTML.
  static String? _lastText;

  /// Puts [text] (Markdown) on the clipboard, with [html] as its rich form.
  static Future<void> copy({required String text, required String html}) async {
    _lastText = text;
    try {
      await _channel.invokeMethod<void>('writeRich', {'text': text, 'html': html});
      return;
    } on Object {
      // No rich clipboard here: the text alone.
    }
    await Clipboard.setData(ClipboardData(text: text));
  }

  /// What to paste into a message: rich text from another app as Markdown,
  /// anything else as its plain text.
  static Future<String?> pasteText() async {
    final plain = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (plain != null && plain == _lastText) return plain;
    String? html;
    try {
      html = await _channel.invokeMethod<String>('readHtml');
    } on Object {
      html = null;
    }
    if (html != null && html.trim().isNotEmpty) {
      final markdown = htmlToMarkdown(html);
      if (markdown != null && markdown.trim().isNotEmpty) return markdown;
    }
    return plain;
  }
}

/// [html] as Zulip Markdown, or null when it has no formatting to keep
/// (an editor's coloured code, plain text in spans): its plain text is
/// then the better paste.
String? htmlToMarkdown(String html) {
  final fragment = html_parser.parseFragment(html);
  if (!_hasFormatting(fragment)) return null;
  final text = _Markdown().blocks(fragment.nodes).join('\n\n');
  return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

const _formattingTags = {
  'strong', 'b', 'em', 'i', 'del', 's', 'strike', 'a', 'ul', 'ol', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', //
  'blockquote', 'pre', 'code', 'table',
};

bool _hasFormatting(dom.Node node) {
  for (final child in node.nodes) {
    if (child is dom.Element) {
      final tag = child.localName;
      if (tag == 'a' && (child.attributes['href'] ?? '').isEmpty) {
        // An anchor without a link is no formatting.
      } else if (tag == 'b' && _normalWeight(child)) {
        // Google Docs wraps everything in <b style="font-weight:normal">.
      } else if (_formattingTags.contains(tag) || _styleBold(child) || _styleItalic(child)) {
        return true;
      }
      if (_hasFormatting(child)) return true;
    }
  }
  return false;
}

String _style(dom.Element e) => (e.attributes['style'] ?? '').toLowerCase().replaceAll(' ', '');
bool _normalWeight(dom.Element e) => RegExp(r'font-weight:(normal|400)').hasMatch(_style(e));
bool _styleBold(dom.Element e) => RegExp(r'font-weight:(bold|[6-9]00)').hasMatch(_style(e));
bool _styleItalic(dom.Element e) => _style(e).contains('font-style:italic');

const _blockTags = {
  'p', 'div', 'section', 'article', 'header', 'footer', 'main', 'aside', 'nav', 'figure', 'figcaption', //
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'li', 'blockquote', 'pre', 'table', 'hr', 'dl', 'dt', 'dd',
};
const _skipped = {'script', 'style', 'head', 'title', 'meta', 'link', 'template', 'noscript'};

class _Markdown {
  /// [nodes] as blocks (paragraphs, lists, …), each its Markdown.
  List<String> blocks(Iterable<dom.Node> nodes) {
    final blocks = <String>[];
    final line = StringBuffer();
    void flush() {
      final text = _tidy(line.toString());
      if (text.isNotEmpty) blocks.add(text);
      line.clear();
    }

    for (final node in nodes) {
      if (node is dom.Element && _blockTags.contains(node.localName)) {
        flush();
        final block = this.block(node);
        if (block.trim().isNotEmpty) blocks.add(block);
      } else {
        line.write(inline(node));
      }
    }
    flush();
    return blocks;
  }

  String block(dom.Element e) {
    switch (e.localName) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final level = int.parse(e.localName!.substring(1));
        return '${'#' * level} ${_tidy(inlineOf(e)).replaceAll('\n', ' ')}';
      case 'blockquote':
        return blocks(e.nodes).join('\n\n').split('\n').map((l) => l.isEmpty ? '>' : '> $l').join('\n');
      case 'pre':
        final code = e.text.replaceAll('\u00a0', ' ').trimRight();
        var fence = '```';
        while (code.contains(fence)) {
          fence += '`';
        }
        return '$fence\n$code\n$fence';
      case 'ul' || 'ol':
        return list(e);
      case 'li':
        return '- ${_indent(blocks(e.nodes).join('\n'), '  ')}';
      case 'table':
        return table(e);
      case 'hr':
        return '';
      default:
        return blocks(e.nodes).join('\n\n');
    }
  }

  String list(dom.Element e) {
    final ordered = e.localName == 'ol';
    var number = int.tryParse(e.attributes['start'] ?? '') ?? 1;
    final items = <String>[];
    for (final li in e.children.where((c) => c.localName == 'li')) {
      final marker = ordered ? '${number++}. ' : '- ';
      final body = blocks(li.nodes).join('\n');
      items.add('$marker${_indent(body, ' ' * marker.length)}');
    }
    return items.join('\n');
  }

  String table(dom.Element e) {
    final rows = [
      for (final tr in e.querySelectorAll('tr'))
        [
          for (final cell in tr.children.where((c) => c.localName == 'td' || c.localName == 'th'))
            _tidy(inlineOf(cell)).replaceAll('\n', ' ').replaceAll('|', r'\|'),
        ],
    ].where((r) => r.isNotEmpty).toList();
    if (rows.isEmpty) return '';
    final width = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    String row(List<String> cells) => '| ${[...cells, for (var i = cells.length; i < width; i++) ''].join(' | ')} |';
    return [row(rows.first), row(List.filled(width, '---')), for (final r in rows.skip(1)) row(r)].join('\n');
  }

  String inlineOf(dom.Element e) => e.nodes.map(inline).join();

  String inline(dom.Node node) {
    if (node is dom.Text) return node.text.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ');
    if (node is! dom.Element) return '';
    final e = node;
    final tag = e.localName;
    if (_skipped.contains(tag)) return '';
    if (_blockTags.contains(tag)) return '\n${blocks(e.nodes).join('\n')}\n';
    switch (tag) {
      case 'br':
        return '\n';
      case 'strong':
        return _wrap(inlineOf(e), '**');
      case 'b':
        return _normalWeight(e) ? inlineOf(e) : _wrap(inlineOf(e), '**');
      case 'em' || 'i':
        return _wrap(inlineOf(e), '*');
      case 'del' || 's' || 'strike':
        return _wrap(inlineOf(e), '~~');
      case 'code':
        final code = e.text.replaceAll('\u00a0', ' ');
        return code.contains('`') ? '`` $code ``' : '`$code`';
      case 'a':
        final href = e.attributes['href'] ?? '';
        final text = _tidy(inlineOf(e)).replaceAll('\n', ' ');
        final link = RegExp(r'^(https?:|mailto:)', caseSensitive: false).hasMatch(href);
        if (!link) return text;
        if (text.isEmpty || text == href) return href;
        return '[${text.replaceAll(']', r'\]')}]($href)';
      case 'img':
        final alt = (e.attributes['alt'] ?? '').trim();
        return alt;
      default:
        var text = inlineOf(e);
        if (_styleBold(e)) text = _wrap(text, '**');
        if (_styleItalic(e)) text = _wrap(text, '*');
        return text;
    }
  }
}

/// [text] marked with [mark] on both sides, its outer spaces kept outside.
String _wrap(String text, String mark) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return text;
  final lead = text.substring(0, text.indexOf(trimmed));
  final trail = text.substring(text.indexOf(trimmed) + trimmed.length);
  return '$lead$mark$trimmed$mark$trail';
}

/// Lines without spaces at their ends, and no blank lines at either end.
String _tidy(String text) =>
    text.split('\n').map((l) => l.replaceAll(RegExp(r' {2,}'), ' ').trim()).join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

/// [text]'s lines after the first indented by [indent], under a list marker.
String _indent(String text, String indent) => text.split('\n').join('\n$indent');
