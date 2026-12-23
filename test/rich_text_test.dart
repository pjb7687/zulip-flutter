import 'package:flutter_test/flutter_test.dart';
import 'package:zulip/ui/content.dart' show phoneNumberPattern, telUri;
import 'package:zulip/ui/rich_clipboard.dart';

void main() {
  group('telephone numbers', () {
    List<String> found(String text) => [for (final m in phoneNumberPattern.allMatches(text)) m[0]!];

    test('Korean numbers as people write them', () {
      expect(found('연락처 010-1234-5678 입니다'), ['010-1234-5678']);
      expect(found('01012345678'), ['01012345678']);
      expect(found('사무실 02-123-4567, 051-510-1234'), ['02-123-4567', '051-510-1234']);
      expect(found('070 1234 5678'), ['070 1234 5678']);
      expect(found('+82 10-1234-5678'), ['+82 10-1234-5678']);
      expect(found('대표번호 1588-1234'), ['1588-1234']);
    });

    test('not dates, amounts or longer runs of digits', () {
      expect(found('2026-12-23'), isEmpty);
      expect(found('12,345,678원'), isEmpty);
      expect(found('주문번호 2010123456789'), isEmpty);
      expect(found('15881234'), isEmpty);
    });

    test('the tel: link keeps digits and +', () {
      expect(telUri('010-1234-5678').toString(), 'tel:01012345678');
      expect(telUri('+82 10-1234-5678').toString(), 'tel:+821012345678');
    });
  });

  group('rich text pasted as Markdown', () {
    test('formatting, links and lists', () {
      expect(
        htmlToMarkdown('<p>Hello <b>bold</b> and <i>it</i> <a href="https://zulip.com">Zulip</a></p>'
            '<ul><li>one</li><li>two</li></ul><ol start="3"><li>three</li></ol>'),
        'Hello **bold** and *it* [Zulip](https://zulip.com)\n\n- one\n- two\n\n3. three',
      );
    });

    test('headings, quotes, code and tables', () {
      expect(htmlToMarkdown('<h2>Title</h2><blockquote><p>said</p></blockquote><pre>a\n  b</pre>'),
          '## Title\n\n> said\n\n```\na\n  b\n```');
      expect(htmlToMarkdown('<table><tr><th>A</th><th>B</th></tr><tr><td>1</td><td>2</td></tr></table>'),
          '| A | B |\n| --- | --- |\n| 1 | 2 |');
    });

    test('without formatting the plain text is pasted instead', () {
      expect(htmlToMarkdown('<div><span style="color:red">const x = 1;</span></div>'), isNull);
      // Google Docs wraps the whole copy in a <b> that is not bold.
      expect(htmlToMarkdown('<b style="font-weight:normal"><span>plain</span></b>'), isNull);
      expect(htmlToMarkdown('<b style="font-weight:normal"><span style="font-weight:700">bold</span></b>'), '**bold**');
    });
  });
}
