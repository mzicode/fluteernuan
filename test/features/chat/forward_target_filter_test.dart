import 'package:flutter_test/flutter_test.dart';
import 'package:customer/features/chat/utils/forward_target_filter.dart';

void main() {
  const names = {'a': '项目群', 'b': 'Family', 'c': 'Design Team'};

  List<String> search(String keyword) => filterForwardTargets(
        names.keys,
        keyword,
        namesOf: (id) => [names[id]!],
      );

  group('filterForwardTargets', () {
    test('an empty keyword keeps every target', () {
      expect(search(''), ['a', 'b', 'c']);
      expect(search('   '), ['a', 'b', 'c']);
    });

    test('matches part of any name, ignoring case and surrounding spaces', () {
      expect(search('family'), ['b']);
      expect(search(' TEAM '), ['c']);
      expect(search('项目'), ['a']);
    });

    test('returns nothing when no target matches', () {
      expect(search('nothing'), isEmpty);
    });

    test('keeps the original order', () {
      final result = filterForwardTargets(
        ['c', 'a', 'b'],
        '',
        namesOf: (id) => [names[id]!],
      );
      expect(result, ['c', 'a', 'b']);
    });
  });
}
