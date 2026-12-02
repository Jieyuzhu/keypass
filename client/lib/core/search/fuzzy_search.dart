import 'dart:math';

abstract class SearchableEntry {
  String get id;
  String get name;
  String get url;
  String get username;
}

class FuzzySearchMatch {
  final int entryIndex;
  final int score;

  const FuzzySearchMatch({
    required this.entryIndex,
    required this.score,
  });
}

class FuzzySearchController {
  List<int> _matchedIndices = const [];
  int _currentCursor = -1;
  String _lastQuery = '';

  List<int> get matchedIndices => _matchedIndices;
  int get currentCursor => _currentCursor;
  String get lastQuery => _lastQuery;

  int? get activeEntryIndex =>
      (_currentCursor >= 0 && _currentCursor < _matchedIndices.length)
          ? _matchedIndices[_currentCursor]
          : null;

  bool isMatched(int entryIndex) => _matchedIndices.contains(entryIndex);

  bool isActive(int entryIndex) => activeEntryIndex == entryIndex;

  String get progressLabel {
    if (_matchedIndices.isEmpty) return '0 / 0';
    return '${_currentCursor + 1} / ${_matchedIndices.length}';
  }

  /// Searches [entries] across name, url, and username with substring, subsequence,
  /// and 1-edit-distance fuzzy matching. Preserves order in list for intuitive "Next" navigation.
  List<int> search(List<SearchableEntry> entries, String rawQuery) {
    final query = rawQuery.trim().toLowerCase();
    _lastQuery = query;
    if (query.isEmpty) {
      _matchedIndices = const [];
      _currentCursor = -1;
      return _matchedIndices;
    }

    final hits = <int>[];
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (_fieldScore(entry.name, query) > 0 ||
          _fieldScore(entry.url, query) > 0 ||
          _fieldScore(entry.username, query) > 0) {
        hits.add(i);
      }
    }

    _matchedIndices = List.unmodifiable(hits);
    _currentCursor = _matchedIndices.isEmpty ? -1 : 0;
    return _matchedIndices;
  }

  /// Moves cursor to the next matched item (wrapping around) and returns its list index.
  int? nextMatch() {
    if (_matchedIndices.isEmpty) return null;
    _currentCursor = (_currentCursor + 1) % _matchedIndices.length;
    return _matchedIndices[_currentCursor];
  }

  /// Moves cursor to the previous matched item (wrapping around) and returns its list index.
  int? previousMatch() {
    if (_matchedIndices.isEmpty) return null;
    _currentCursor =
        (_currentCursor - 1 + _matchedIndices.length) % _matchedIndices.length;
    return _matchedIndices[_currentCursor];
  }

  void clear() {
    _matchedIndices = const [];
    _currentCursor = -1;
    _lastQuery = '';
  }

  static int _fieldScore(String rawSource, String query) {
    final source = rawSource.toLowerCase();
    if (source.isEmpty) return 0;

    if (source == query) return 100;
    if (source.startsWith(query)) return 90;
    if (source.contains(query)) return 75;

    // Ordered subsequence fuzzy match (e.g. "ghb" -> "GitHub")
    if (query.length >= 2) {
      var qi = 0;
      for (var si = 0; si < source.length && qi < query.length; si++) {
        if (source[si] == query[qi]) qi++;
      }
      if (qi == query.length) return 50;
    }

    // 1-edit-distance tolerance (including adjacent swap, e.g. "githbu" -> "github")
    if (query.length >= 4) {
      final tokens = source.split(RegExp(r'[\s./:@_-]+'));
      for (final token in tokens) {
        if (token.isEmpty) continue;
        if ((token.length - query.length).abs() <= 1 &&
            _damerauLevenshteinBounded(token, query, 1) <= 1) {
          return 40;
        }
      }
    }

    return 0;
  }

  static int _damerauLevenshteinBounded(String a, String b, int maxDist) {
    if ((a.length - b.length).abs() > maxDist) return maxDist + 1;
    final dp = List.generate(
      a.length + 1,
      (_) => List<int>.filled(b.length + 1, maxDist + 1),
    );
    for (var i = 0; i <= a.length; i++) {
      dp[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      dp[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      var rowMin = maxDist + 1;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var val = min(
          min(dp[i - 1][j] + 1, dp[i][j - 1] + 1),
          dp[i - 1][j - 1] + cost,
        );
        if (i > 1 &&
            j > 1 &&
            a[i - 1] == b[j - 2] &&
            a[i - 2] == b[j - 1]) {
          val = min(val, dp[i - 2][j - 2] + 1);
        }
        dp[i][j] = val;
        if (val < rowMin) rowMin = val;
      }
      if (rowMin > maxDist) return maxDist + 1;
    }
    return dp[a.length][b.length];
  }
}
