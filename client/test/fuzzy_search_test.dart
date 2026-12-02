import 'package:flutter_test/flutter_test.dart';
import 'package:vault_pass/core/search/fuzzy_search.dart';

class _TestEntry implements SearchableEntry {
  @override
  final String id;
  @override
  final String name;
  @override
  final String url;
  @override
  final String username;

  const _TestEntry(this.id, this.name, this.url, this.username);
}

void main() {
  group('FuzzySearchController', () {
    const entries = [
      _TestEntry('1', 'GitHub', 'https://github.com', 'alice@dev.io'),
      _TestEntry('2', 'Gmail', 'https://mail.google.com', 'alice@gmail.com'),
      _TestEntry('3', 'GitLab', 'https://gitlab.company.com', 'alice.corp'),
      _TestEntry('4', 'Steam', 'https://store.steampowered.com', 'gamer_alice'),
    ];

    test('matches across name, url, username and cycles Next/Previous', () {
      final ctrl = FuzzySearchController();

      // Match GitHub & GitLab by "git"
      final hits = ctrl.search(entries, 'git');
      expect(hits, equals([0, 2]));
      expect(ctrl.activeEntryIndex, equals(0));
      expect(ctrl.progressLabel, equals('1 / 2'));

      // Next wraps around
      expect(ctrl.nextMatch(), equals(2));
      expect(ctrl.progressLabel, equals('2 / 2'));
      expect(ctrl.nextMatch(), equals(0));
      expect(ctrl.progressLabel, equals('1 / 2'));

      // Previous wraps backward
      expect(ctrl.previousMatch(), equals(2));
      expect(ctrl.progressLabel, equals('2 / 2'));
    });

    test('supports subsequence fuzzy matching and 1-edit typo tolerance', () {
      final ctrl = FuzzySearchController();

      // Subsequence: "ghb" matches "GitHub"
      expect(ctrl.search(entries, 'ghb'), equals([0]));

      // 1-edit typo: "githbu" matches "GitHub"
      expect(ctrl.search(entries, 'githbu'), equals([0]));

      // URL / username match: "steampowered" -> Steam
      expect(ctrl.search(entries, 'steampowered'), equals([3]));
      expect(ctrl.search(entries, 'gamer_alice'), equals([3]));

      // Non-existent query
      expect(ctrl.search(entries, 'nonexistent-xyz'), isEmpty);
      expect(ctrl.progressLabel, equals('0 / 0'));
      expect(ctrl.nextMatch(), isNull);
    });
  });
}
