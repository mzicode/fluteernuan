import 'package:customer/core/utils/link_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extracts http and www links in order and drops duplicates', () {
    final links = LinkUtils.extractCopyableLinks(
      '看 https://a.example/one 和 www.b.example/two ，再看 https://a.example/one',
    );

    expect(links, [
      'https://a.example/one',
      'www.b.example/two',
    ]);
  });

  test('trims sentence punctuation without treating plain text as a link', () {
    expect(
      LinkUtils.extractCopyableLinks('地址是 https://a.example/path。'),
      ['https://a.example/path'],
    );
    expect(LinkUtils.extractCopyableLinks('明天见面，不带网址'), isEmpty);
    expect(LinkUtils.extractCopyableLinks('example.com/no-scheme'), isEmpty);
  });

  test('keeps several links so the caller can ask which one to copy', () {
    final links = LinkUtils.extractCopyableLinks(
      'https://one.example/a https://two.example/b?x=1',
    );

    expect(links, [
      'https://one.example/a',
      'https://two.example/b?x=1',
    ]);
  });

  test('stops at Chinese text and ignores strings that are not real urls', () {
    expect(
      LinkUtils.extractCopyableLinks('打开 https://a.example/path，后面还有说明'),
      ['https://a.example/path'],
    );
    expect(LinkUtils.extractCopyableLinks('https://随便写'), isEmpty);
    expect(LinkUtils.extractCopyableLinks('http://'), isEmpty);
    expect(LinkUtils.extractCopyableLinks('www.notld'), isEmpty);
    expect(LinkUtils.extractCopyableLinks('prefixhttps://a.example/one'), isEmpty);
  });

  test('keeps a real path, port, ipv4 and balanced parentheses', () {
    expect(
      LinkUtils.extractCopyableLinks(
        '接口 http://192.168.1.1:8080/api?x=1 和 https://en.wikipedia.org/wiki/Dart_(programming_language)。',
      ),
      [
        'http://192.168.1.1:8080/api?x=1',
        'https://en.wikipedia.org/wiki/Dart_(programming_language)',
      ],
    );
    expect(
      LinkUtils.extractCopyableLinks('（https://a.example/one）'),
      ['https://a.example/one'],
    );
  });
}
