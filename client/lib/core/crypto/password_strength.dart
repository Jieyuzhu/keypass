import 'dart:math';

enum PasswordStrengthLevel {
  weak('弱', 0.25),
  fair('中', 0.5),
  strong('强', 0.75),
  veryStrong('极强', 1.0);

  const PasswordStrengthLevel(this.label, this.progress);
  final String label;
  final double progress;
}

class PasswordStrengthResult {
  final PasswordStrengthLevel level;
  final int score; // 0..100
  final List<String> suggestions;

  const PasswordStrengthResult({
    required this.level,
    required this.score,
    required this.suggestions,
  });
}

class PasswordStrengthEvaluator {
  static const _commonWeak = {
    'password',
    '123456',
    '12345678',
    '123456789',
    'qwerty',
    'admin',
    'letmein',
    'welcome',
    'iloveyou',
    'abc123',
    'passw0rd',
  };

  static PasswordStrengthResult evaluate(String password) {
    if (password.isEmpty) {
      return const PasswordStrengthResult(
        level: PasswordStrengthLevel.weak,
        score: 0,
        suggestions: ['请输入密码'],
      );
    }

    final suggestions = <String>[];
    final lower = password.toLowerCase();

    var poolSize = 0;
    final hasLower = RegExp(r'[a-z]').hasMatch(password);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    final hasSymbol = RegExp(r'[^a-zA-Z0-9]').hasMatch(password);

    if (hasLower) poolSize += 26;
    if (hasUpper) poolSize += 26;
    if (hasDigit) poolSize += 10;
    if (hasSymbol) poolSize += 32;

    if (!hasUpper) suggestions.add('增加大写字母');
    if (!hasDigit) suggestions.add('增加数字');
    if (!hasSymbol) suggestions.add('增加特殊符号');
    if (password.length < 12) suggestions.add('建议长度不少于 12 位');

    var entropy =
        password.length * (log(poolSize == 0 ? 1 : poolSize) / ln2);

    if (_commonWeak.contains(lower)) {
      entropy = min(entropy, 18);
      suggestions.insert(0, '属于常见高危弱密码，请立即更换');
    }

    if (RegExp(r'(.)\1{2,}').hasMatch(password)) {
      entropy -= 15;
      suggestions.add('避免连续重复字符');
    }

    if (RegExp(r'1234|2345|3456|4567|5678|6789|abcd|qwerty|asdf',
            caseSensitive: false)
        .hasMatch(password)) {
      entropy -= 22;
      suggestions.add('避免连续键盘序列或顺序列');
    }

    if (password.length < 8) {
      entropy = min(entropy, 32);
    }

    final clampedScore = entropy.clamp(0, 100).round();

    final PasswordStrengthLevel level;
    if (clampedScore < 40 || password.length < 8) {
      level = PasswordStrengthLevel.weak;
    } else if (clampedScore < 60) {
      level = PasswordStrengthLevel.fair;
    } else if (clampedScore < 80) {
      level = PasswordStrengthLevel.strong;
    } else {
      level = PasswordStrengthLevel.veryStrong;
    }

    return PasswordStrengthResult(
      level: level,
      score: clampedScore,
      suggestions: suggestions,
    );
  }
}
