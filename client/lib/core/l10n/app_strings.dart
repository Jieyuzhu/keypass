import 'dart:ui';

enum AppLanguage {
  system('system', '跟随系统 / System'),
  zhHans('zh', '简体中文'),
  zhHant('zh_TW', '繁體中文'),
  en('en', 'English'),
  ja('ja', '日本語');

  const AppLanguage(this.code, this.nativeLabel);
  final String code;
  final String nativeLabel;

  static AppLanguage fromCode(String? code) {
    return AppLanguage.values.firstWhere(
      (e) => e.code == code,
      orElse: () => AppLanguage.system,
    );
  }
}

class AppStrings {
  final String localeCode;

  const AppStrings._(this.localeCode);

  static const String appName = 'keypass';

  static AppStrings resolve(AppLanguage language, Locale systemLocale) {
    if (language != AppLanguage.system) {
      return AppStrings._(language.code);
    }
    final lang = systemLocale.languageCode.toLowerCase();
    final script = (systemLocale.scriptCode ?? '').toLowerCase();
    final country = (systemLocale.countryCode ?? '').toUpperCase();
    if (lang == 'zh') {
      if (script == 'hant' || country == 'TW' || country == 'HK' || country == 'MO') {
        return const AppStrings._('zh_TW');
      }
      return const AppStrings._('zh');
    }
    if (lang == 'ja') return const AppStrings._('ja');
    if (lang == 'en') return const AppStrings._('en');
    return const AppStrings._('zh');
  }

  String _t({
    required String zh,
    required String zhTw,
    required String en,
    required String ja,
  }) {
    return switch (localeCode) {
      'zh_TW' => zhTw,
      'en' => en,
      'ja' => ja,
      _ => zh,
    };
  }

  // Common
  String get cancel => _t(zh: '取消', zhTw: '取消', en: 'Cancel', ja: 'キャンセル');
  String get save => _t(zh: '保存', zhTw: '儲存', en: 'Save', ja: '保存');
  String get confirm => _t(zh: '确认', zhTw: '確認', en: 'Confirm', ja: '確認');
  String get delete => _t(zh: '删除', zhTw: '刪除', en: 'Delete', ja: '削除');
  String get edit => _t(zh: '编辑', zhTw: '編輯', en: 'Edit', ja: '編集');
  String get settings => _t(zh: '设置', zhTw: '設定', en: 'Settings', ja: '設定');
  String get language => _t(zh: '语言', zhTw: '語言', en: 'Language', ja: '言語');

  // Auth setup
  String get setupTitle => _t(
        zh: 'keypass 个人密码库',
        zhTw: 'keypass 個人密碼庫',
        en: 'keypass Vault',
        ja: 'keypass パスワード管理',
      );
  String get setupSubtitle => _t(
        zh: '本地硬件安全模块 + 端到端零知识加密',
        zhTw: '本地硬體安全模組 + 端對端零知識加密',
        en: 'Hardware Security Module + Zero-Knowledge E2EE',
        ja: 'ハードウェア保護 + ゼロ知識エンドツーエンド暗号化',
      );
  String get createVaultTab => _t(
        zh: '创建新保险库',
        zhTw: '建立新保險庫',
        en: 'Create Vault',
        ja: '新規作成',
      );
  String get loginAccountTab => _t(
        zh: '登录跨设备账号',
        zhTw: '登入跨裝置帳號',
        en: 'Sign In',
        ja: 'ログイン',
      );
  String get emailLabel => _t(
        zh: '邮箱账号',
        zhTw: '電子郵件帳號',
        en: 'Email',
        ja: 'メールアドレス',
      );
  String get emailInvalid => _t(
        zh: '请输入有效邮箱',
        zhTw: '請輸入有效的電子郵件',
        en: 'Please enter a valid email',
        ja: '有効なメールアドレスを入力してください',
      );
  String get masterPasswordLabel => _t(
        zh: '主密码（Master Password）',
        zhTw: '主密碼（Master Password）',
        en: 'Master Password',
        ja: 'マスターパスワード',
      );
  String get masterPasswordTooShort => _t(
        zh: '主密码至少需要 8 个字符',
        zhTw: '主密碼至少需要 8 個字元',
        en: 'Master password must be at least 8 characters',
        ja: 'マスターパスワードは8文字以上にしてください',
      );
  String get confirmMasterPasswordLabel => _t(
        zh: '确认主密码',
        zhTw: '確認主密碼',
        en: 'Confirm Master Password',
        ja: 'マスターパスワード（確認）',
      );
  String get passwordMismatch => _t(
        zh: '两次输入的主密码不一致',
        zhTw: '兩次輸入的主密碼不一致',
        en: 'Passwords do not match',
        ja: 'パスワードが一致しません',
      );
  String get enableCloudSyncTitle => _t(
        zh: '启用零知识云同步（跨设备查看）',
        zhTw: '啟用零知識雲端同步（跨裝置查看）',
        en: 'Enable Zero-Knowledge Cloud Sync',
        ja: 'ゼロ知識クラウド同期を有効にする',
      );
  String get enableCloudSyncSubtitle => _t(
        zh: '仅上传端到端加密密文，可选填自建同步服务端',
        zhTw: '僅上傳端對端加密密文，可選填自建同步伺服器',
        en: 'Uploads end-to-end ciphertext only (optional)',
        ja: '暗号化データのみを同期します（任意）',
      );
  String get syncServerUrlLabel => _t(
        zh: '同步服务器地址',
        zhTw: '同步伺服器位址',
        en: 'Sync Server URL',
        ja: '同期サーバーURL',
      );
  String get syncServerUrlRequired => _t(
        zh: '请填写同步服务器 URL',
        zhTw: '請填寫同步伺服器 URL',
        en: 'Please enter the sync server URL',
        ja: '同期サーバーのURLを入力してください',
      );
  String get bindBiometricsTitle => _t(
        zh: '绑定指纹 / 人脸识别快速解锁',
        zhTw: '綁定指紋 / 臉部辨識快速解鎖',
        en: 'Enable Biometric Unlock',
        ja: '生体認証（指紋・顔）で素早くロック解除',
      );
  String get bindBiometricsSubtitle => _t(
        zh: '使用系统安全芯片加密封装主密钥',
        zhTw: '使用系統安全晶片加密封裝主金鑰',
        en: 'Wrap vault key inside hardware keystore',
        ja: '端末のハードウェア安全モジュールで鍵を保護します',
      );
  String get createVaultButton => _t(
        zh: '创建加密保险库',
        zhTw: '建立加密保險庫',
        en: 'Create Encrypted Vault',
        ja: '暗号化保管庫を作成',
      );
  String get loginAndSyncButton => _t(
        zh: '登录并拉取同步',
        zhTw: '登入並拉取同步',
        en: 'Sign In & Sync',
        ja: 'ログインして同期',
      );
  String get recoveryTitle => _t(
        zh: '请妥善保存离线恢复码',
        zhTw: '請妥善保存離線恢復碼',
        en: 'Save Your Recovery Key',
        ja: 'リカバリーキーを保管してください',
      );
  String get recoveryBody => _t(
        zh: 'keypass 采用零知识端到端加密，服务器不保存您的主密码，无法为您重置密码。请将以下恢复码抄写并存放在安全位置：',
        zhTw: 'keypass 採用零知識端對端加密，伺服器不保存您的主密碼，無法重設密碼。請將以下恢復碼抄寫並存放在安全位置：',
        en: 'keypass uses zero-knowledge encryption. We cannot reset your master password. Store this recovery key safely offline:',
        ja: 'keypassはゼロ知識暗号化を採用しており、マスターパスワードは再発行できません。以下のリカバリーキーを安全な場所に保管してください：',
      );
  String get copyRecoveryKey => _t(
        zh: '复制恢复码',
        zhTw: '複製恢復碼',
        en: 'Copy Key',
        ja: 'キーをコピー',
      );
  String get recoveryCopied => _t(
        zh: '恢复码已复制',
        zhTw: '恢復碼已複製',
        en: 'Recovery key copied',
        ja: 'リカバリーキーをコピーしました',
      );
  String get savedRecoveryButton => _t(
        zh: '我已安全保存',
        zhTw: '我已安全保存',
        en: 'I Have Saved It',
        ja: '安全に保管しました',
      );
  String operationFailed(Object err) => _t(
        zh: '操作失败：$err',
        zhTw: '操作失敗：$err',
        en: 'Action failed: $err',
        ja: '操作に失敗しました：$err',
      );

  // Lock screen
  String get vaultLockedTitle => _t(
        zh: '密码库已锁定',
        zhTw: '密碼庫已鎖定',
        en: 'Vault Locked',
        ja: 'ロック中',
      );
  String get vaultLockedSubtitle => _t(
        zh: '通过身份验证前不会加载或展示任何密码内容',
        zhTw: '通過身分驗證前不會載入或顯示任何密碼內容',
        en: 'No passwords are loaded or shown until authenticated',
        ja: '認証が完了するまでパスワードは表示されません',
      );
  String get unlockWithBiometrics => _t(
        zh: '使用指纹 / 人脸识别解锁',
        zhTw: '使用指紋 / 臉部辨識解鎖',
        en: 'Unlock with Biometrics',
        ja: '生体認証でロック解除',
      );
  String get switchToMasterPassword => _t(
        zh: '改用主密码解锁',
        zhTw: '改用主密碼解鎖',
        en: 'Use Master Password Instead',
        ja: 'マスターパスワードで解除',
      );
  String get masterPasswordShort => _t(
        zh: '主密码',
        zhTw: '主密碼',
        en: 'Master Password',
        ja: 'マスターパスワード',
      );
  String get unlockWithMasterPassword => _t(
        zh: '使用主密码解锁',
        zhTw: '使用主密碼解鎖',
        en: 'Unlock with Master Password',
        ja: 'マスターパスワードで解除',
      );
  String lockoutCooldown(int seconds) => _t(
        zh: '防爆破冷却中 ($seconds 秒)',
        zhTw: '防暴力破解冷卻中 ($seconds 秒)',
        en: 'Cooldown active (${seconds}s)',
        ja: 'ロックアウト中 ($seconds 秒)',
      );

  // Home screen
  String get searchHint => _t(
        zh: '搜索名称、网址或账号（支持模糊匹配）',
        zhTw: '搜尋名稱、網址或帳號（支援模糊比對）',
        en: 'Search name, URL, or username (fuzzy)',
        ja: '名称・URL・IDを検索（あいまい検索対応）',
      );
  String get clearSearchTooltip => _t(
        zh: '清空搜索',
        zhTw: '清除搜尋',
        en: 'Clear search',
        ja: '検索をクリア',
      );
  String get nextMatchButton => _t(
        zh: '下一个',
        zhTw: '下一個',
        en: 'Next',
        ja: '次へ',
      );
  String get syncNowTooltip => _t(
        zh: '立即跨设备同步',
        zhTw: '立即跨裝置同步',
        en: 'Sync now',
        ja: '今すぐ同期',
      );
  String get lockNowTooltip => _t(
        zh: '立即锁定',
        zhTw: '立即鎖定',
        en: 'Lock now',
        ja: '今すぐロック',
      );
  String get biometricOnTooltip => _t(
        zh: '生物识别解锁：已开启（点击关闭）',
        zhTw: '生物辨識解鎖：已開啟（點擊關閉）',
        en: 'Biometric unlock: On (tap to disable)',
        ja: '生体認証ロック解除：オン（タップでオフ）',
      );
  String get biometricOffTooltip => _t(
        zh: '开启指纹/人脸快速解锁',
        zhTw: '開啟指紋/臉部快速解鎖',
        en: 'Enable biometric unlock',
        ja: '生体認証ロック解除を有効にする',
      );
  String get emptyVaultHint => _t(
        zh: '还没有保存任何密码条目',
        zhTw: '尚未儲存任何密碼條目',
        en: 'No password entries yet',
        ja: 'パスワードがまだ登録されていません',
      );
  String get addFirstEntry => _t(
        zh: '添加第一条密码',
        zhTw: '新增第一筆密碼',
        en: 'Add First Password',
        ja: '最初のパスワードを追加',
      );
  String get addEntryFab => _t(
        zh: '新增密码',
        zhTw: '新增密碼',
        en: 'Add Entry',
        ja: '追加',
      );
  String get deleteConfirmTitle => _t(
        zh: '确认删除密码条目？',
        zhTw: '確認刪除密碼條目？',
        en: 'Delete Entry?',
        ja: '項目を削除しますか？',
      );
  String deleteConfirmBody(String name) => _t(
        zh: '将删除「$name」的账号记录，此操作会同步到关联设备。',
        zhTw: '將刪除「$name」的帳號記錄，此操作會同步至關聯裝置。',
        en: 'Delete "$name"? This change will sync across your devices.',
        ja: '「$name」を削除します。この変更は同期された端末にも反映されます。',
      );
  String get confirmDelete => _t(
        zh: '确认删除',
        zhTw: '確認刪除',
        en: 'Delete',
        ja: '削除する',
      );
  String copiedWithAutoClear(String label, int seconds) => _t(
        zh: '已复制$label（$seconds 秒后自动清理剪贴板）',
        zhTw: '已複製$label（$seconds 秒後自動清除剪貼簿）',
        en: '$label copied (clipboard clears in ${seconds}s)',
        ja: '$labelをコピーしました（$seconds秒後に自動消去）',
      );
  String get passwordWord => _t(zh: '密码', zhTw: '密碼', en: 'Password', ja: 'パスワード');
  String get usernameWord => _t(zh: '账号', zhTw: '帳號', en: 'Username', ja: 'アカウント');

  // Entry card
  String get activeMatchBadge => _t(
        zh: '当前匹配',
        zhTw: '目前符合',
        en: 'Active',
        ja: '一致中',
      );
  String get noUsername => _t(
        zh: '(无账号)',
        zhTw: '(無帳號)',
        en: '(No username)',
        ja: '(アカウントなし)',
      );
  String get copyUsername => _t(
        zh: '复制账号',
        zhTw: '複製帳號',
        en: 'Copy ID',
        ja: 'IDコピー',
      );
  String get copyPassword => _t(
        zh: '复制密码',
        zhTw: '複製密碼',
        en: 'Copy Pass',
        ja: 'コピー',
      );
  String get hidePasswordTooltip => _t(
        zh: '隐藏密码',
        zhTw: '隱藏密碼',
        en: 'Hide password',
        ja: 'パスワードを隠す',
      );
  String showPasswordTooltip(int seconds) => _t(
        zh: '显示密码（$seconds秒后自动隐藏）',
        zhTw: '顯示密碼（$seconds秒後自動隱藏）',
        en: 'Show password (auto-hides in ${seconds}s)',
        ja: 'パスワードを表示（$seconds秒後に自動非表示）',
      );

  // Entry editor
  String get editEntryTitle => _t(
        zh: '编辑密码条目',
        zhTw: '編輯密碼條目',
        en: 'Edit Entry',
        ja: '項目を編集',
      );
  String get addEntryTitle => _t(
        zh: '新增密码条目',
        zhTw: '新增密碼條目',
        en: 'New Entry',
        ja: '新規パスワード',
      );
  String get entryNameLabel => _t(
        zh: '网站或软件名称 *',
        zhTw: '網站或軟體名稱 *',
        en: 'Website or App Name *',
        ja: 'サイト・アプリ名 *',
      );
  String get entryNameHint => _t(
        zh: '例如：GitHub、招商银行、Steam',
        zhTw: '例如：GitHub、銀行、Steam',
        en: 'e.g. GitHub, Bank, Steam',
        ja: '例：GitHub、銀行、Steam',
      );
  String get entryNameRequired => _t(
        zh: '请输入网站或软件名称',
        zhTw: '請輸入網站或軟體名稱',
        en: 'Name is required',
        ja: '名称を入力してください',
      );
  String get entryUrlLabel => _t(
        zh: '网址 (URL)',
        zhTw: '網址 (URL)',
        en: 'Website URL',
        ja: 'URL',
      );
  String get entryUsernameLabel => _t(
        zh: '账号 / 用户名 *',
        zhTw: '帳號 / 使用者名稱 *',
        en: 'Username / Account *',
        ja: 'アカウント / ユーザー名 *',
      );
  String get entryUsernameRequired => _t(
        zh: '请输入账号或用户名',
        zhTw: '請輸入帳號或使用者名稱',
        en: 'Username is required',
        ja: 'アカウントを入力してください',
      );
  String get entryPasswordLabel => _t(
        zh: '密码 *',
        zhTw: '密碼 *',
        en: 'Password *',
        ja: 'パスワード *',
      );
  String get entryPasswordRequired => _t(
        zh: '请输入密码',
        zhTw: '請輸入密碼',
        en: 'Password is required',
        ja: 'パスワードを入力してください',
      );
  String get generatePasswordTooltip => _t(
        zh: '生成高强度随机密码',
        zhTw: '產生高強度隨機密碼',
        en: 'Generate strong password',
        ja: '強力なパスワードを生成',
      );
  String get entryNotesLabel => _t(
        zh: '备注',
        zhTw: '備註',
        en: 'Notes',
        ja: 'メモ',
      );
  String get entryNotesHint => _t(
        zh: '安全提示、恢复码存放位置等',
        zhTw: '安全提示、恢復碼存放位置等',
        en: 'Security hints, recovery notes, etc.',
        ja: 'セキュリティメモなど',
      );
  String get savingEncrypted => _t(
        zh: '加密保存中...',
        zhTw: '加密儲存中...',
        en: 'Encrypting...',
        ja: '暗号化して保存中...',
      );
  String get saveEncrypted => _t(
        zh: '加密保存',
        zhTw: '加密儲存',
        en: 'Encrypt & Save',
        ja: '暗号化して保存',
      );

  // Strength meter
  String get strengthEmpty => _t(zh: '未输入', zhTw: '未輸入', en: 'Empty', ja: '未入力');
  String strengthLabel(String levelKey, int score) {
    final levelText = switch (levelKey) {
      'weak' => _t(zh: '弱', zhTw: '弱', en: 'Weak', ja: '弱い'),
      'fair' => _t(zh: '中', zhTw: '中', en: 'Fair', ja: '普通'),
      'strong' => _t(zh: '强', zhTw: '強', en: 'Strong', ja: '強い'),
      _ => _t(zh: '极强', zhTw: '極強', en: 'Very Strong', ja: '非常に強い'),
    };
    return _t(
      zh: '强度：$levelText ($score)',
      zhTw: '強度：$levelText ($score)',
      en: 'Strength: $levelText ($score)',
      ja: '強度：$levelText ($score)',
    );
  }

  String suggestionPrefix(String joined) => _t(
        zh: '建议：$joined',
        zhTw: '建議：$joined',
        en: 'Tips: $joined',
        ja: 'ヒント：$joined',
      );

  // Settings screen
  String get sectionGeneral => _t(zh: '通用与外观', zhTw: '一般與外觀', en: 'General & Appearance', ja: '一般・外観');
  String get sectionSecurity => _t(zh: '安全与锁定', zhTw: '安全與鎖定', en: 'Security & Locking', ja: 'セキュリティ・ロック');
  String get sectionGenerator => _t(zh: '密码生成器默认设置', zhTw: '密碼產生器預設設定', en: 'Password Generator Defaults', ja: 'パスワード生成の既定値');
  String get sectionSyncData => _t(zh: '跨设备同步与数据', zhTw: '跨裝置同步與資料', en: 'Sync & Data', ja: '同期・データ');
  String get sectionAbout => _t(zh: '关于 keypass', zhTw: '關於 keypass', en: 'About keypass', ja: 'keypass について');

  String get themeTitle => _t(zh: '界面主题', zhTw: '介面主題', en: 'Theme', ja: 'テーマ');
  String get themeSystem => _t(zh: '跟随系统', zhTw: '跟隨系統', en: 'System', ja: 'システムに従う');
  String get themeLight => _t(zh: '浅色模式', zhTw: '淺色模式', en: 'Light', ja: 'ライト');
  String get themeDark => _t(zh: '深色模式', zhTw: '深色模式', en: 'Dark', ja: 'ダーク');

  String get biometricSettingTitle => _t(zh: '指纹 / 人脸识别解锁', zhTw: '指紋 / 臉部辨識解鎖', en: 'Biometric Unlock', ja: '生体認証ロック解除');
  String get biometricHardwareUnavailable => _t(
        zh: '当前设备未检测到可用的强生物识别硬件',
        zhTw: '目前裝置未偵測到可用的強生物辨識硬體',
        en: 'Strong biometric hardware unavailable on this device',
        ja: 'この端末では強力な生体認証が利用できません',
      );
  String get lockOnBackgroundTitle => _t(zh: '切后台自动锁定', zhTw: '切換背景自動鎖定', en: 'Lock on Background', ja: 'バックグラウンド時に自動ロック');
  String get lockOnBackgroundSubtitle => _t(
        zh: '离开应用或锁屏时立即清除内存密钥并锁定',
        zhTw: '離開應用程式或鎖屏時立即清除記憶體金鑰並鎖定',
        en: 'Immediately wipe in-memory vault key when leaving app',
        ja: 'アプリを離れると直ちにメモリ上の鍵を消去してロックします',
      );
  String get autoLockTimeoutTitle => _t(zh: '无操作自动锁定', zhTw: '無操作自動鎖定', en: 'Inactivity Auto-Lock', ja: '無操作時の自動ロック');
  String get autoHidePasswordTitle => _t(zh: '明文密码自动隐藏', zhTw: '明文密碼自動隱藏', en: 'Auto-Hide Password', ja: 'パスワード表示の自動非表示');
  String get clipboardClearTitle => _t(zh: '剪贴板自动清理', zhTw: '剪貼簿自動清除', en: 'Clipboard Auto-Clear', ja: 'クリップボード自動消去');
  String get screenProtectionTitle => _t(zh: '防截屏与后台隐私遮罩', zhTw: '防截圖與背景隱私遮罩', en: 'Screen Capture Protection', ja: 'スクリーンショット防止・プライバシー保護');
  String get screenProtectionSubtitle => _t(
        zh: '防止截屏、录屏及多任务切换缩略图泄露密码',
        zhTw: '防止截圖、錄影及多工切換縮圖外洩密碼',
        en: 'Blocks screenshots and hides recent-app previews',
        ja: 'スクリーンショットやアプリ切替時のプレビュー表示を防ぎます',
      );

  String secondsLabel(int sec) {
    if (sec >= 60 && sec % 60 == 0) {
      final min = sec ~/ 60;
      return _t(zh: '$min 分钟', zhTw: '$min 分鐘', en: '$min min', ja: '$min 分');
    }
    return _t(zh: '$sec 秒', zhTw: '$sec 秒', en: '${sec}s', ja: '$sec 秒');
  }

  String generatorLengthTitle(int len) => _t(
        zh: '默认密码长度：$len 位',
        zhTw: '預設密碼長度：$len 位',
        en: 'Default Length: $len chars',
        ja: 'デフォルト文字数：$len 文字',
      );
  String get generatorSymbolsTitle => _t(zh: '包含特殊符号 (!@#\$...)', zhTw: '包含特殊符號 (!@#\$...)', en: 'Include Symbols (!@#\$...)', ja: '記号を含める (!@#\$...)');
  String get generatorAmbiguousTitle => _t(zh: '排除易混淆字符 (0/O, 1/l/I)', zhTw: '排除易混淆字元 (0/O, 1/l/I)', en: 'Exclude Ambiguous (0/O, 1/l/I)', ja: '紛らわしい文字を除外 (0/O, 1/l/I)');

  String get currentAccountTitle => _t(zh: '当前账号', zhTw: '目前帳號', en: 'Account', ja: 'アカウント');
  String get offlineModeLabel => _t(zh: '纯本地离线模式（未配置同步服务器）', zhTw: '純本地離線模式（未設定同步伺服器）', en: 'Local Offline Mode (No sync server)', ja: 'ローカルオフラインモード（未設定）');
  String get configureServerTitle => _t(zh: '配置同步服务器地址', zhTw: '設定同步伺服器位址', en: 'Configure Sync Server', ja: '同期サーバー設定');
  String get serverSavedMessage => _t(zh: '同步服务器地址已更新', zhTw: '同步伺服器位址已更新', en: 'Sync server URL updated', ja: '同期サーバーURLを更新しました');
  String get resetVaultTitle => _t(zh: '重置本地保险库', zhTw: '重設本地保險庫', en: 'Reset Local Vault', ja: 'ローカル保管庫をリセット');
  String get resetVaultSubtitle => _t(
        zh: '清空本机加密数据库与生物识别绑定（不影响云端备份）',
        zhTw: '清空本機加密資料庫與生物辨識綁定（不影響雲端備份）',
        en: 'Erase local encrypted vault & biometric binding',
        ja: '端末内の暗号化データと生体認証設定を消去します',
      );
  String get resetVaultDialogBody => _t(
        zh: '此操作会永久删除本机保存的所有本地密码记录与主密钥封装！若未开启云同步，数据将无法恢复，确定继续吗？',
        zhTw: '此操作會永久刪除本機儲存的所有本地密碼記錄與主金鑰封裝！若未開啟雲端同步，資料將無法恢復，確定繼續嗎？',
        en: 'This permanently erases all local entries and key bindings on this device. If cloud sync is off, data cannot be recovered. Continue?',
        ja: 'この端末上のすべてのパスワードと鍵設定が完全に削除されます。クラウド同期がオフの場合、復元できません。続行しますか？',
      );

  String get deleteCloudAccountTitle => _t(
        zh: '永久注销云端账号',
        zhTw: '永久註銷雲端帳號',
        en: 'Delete Cloud Account Permanently',
        ja: 'クラウドアカウントを完全削除',
      );
  String get deleteCloudAccountSubtitle => _t(
        zh: '从同步服务器永久删除您的账号及所有加密条目，并清空本机数据',
        zhTw: '從同步伺服器永久刪除您的帳號及所有加密條目，並清空本機資料',
        en: 'Permanently erase your cloud account, encrypted entries, and local vault',
        ja: '同期サーバー上のアカウントと全暗号化データ、および端末内データを削除します',
      );
  String get deleteCloudAccountConfirm => _t(
        zh: '请输入主密码以确认永久注销。注销后云端数据将立即彻底删除且无法恢复。',
        zhTw: '請輸入主密碼以確認永久註銷。註銷後雲端資料將立即徹底刪除且無法恢復。',
        en: 'Enter your master password to confirm permanent deletion. Cloud data cannot be recovered.',
        ja: '完全削除を確定するためマスターパスワードを入力してください。復元はできません。',
      );
  String get privacyPolicyTitle => _t(
        zh: '隐私政策 (Privacy Policy)',
        zhTw: '隱私權政策 (Privacy Policy)',
        en: 'Privacy Policy',
        ja: 'プライバシーポリシー',
      );
  String get privacyPolicyUrl => 'https://jieyuzhu.github.io/keypass/privacy.html';
  String get privacyPolicySummary => _t(
        zh: '1. 零知识加密：您的主密码与明文密码仅在本地设备内存中解密，绝不上传至服务器。\n'
            '2. 生物识别：指纹/面容仅由系统安全芯片（Keystore / Secure Enclave）验证，应用不收集或上传任何生物特征。\n'
            '3. 无广告无追踪：本应用不包含任何第三方广告或行为统计 SDK。\n'
            '4. 账号注销：您可随时在设置中重置本地保险库或永久删除云端同步数据。',
        zhTw: '1. 零知識加密：您的主密碼與明文密碼僅在本地裝置記憶體中解密，絕不上傳至伺服器。\n'
            '2. 生物辨識：指紋/臉部僅由系統安全晶片驗證，應用程式不收集或上傳任何生物特徵。\n'
            '3. 無廣告無追蹤：本應用程式不包含任何第三方廣告或統計 SDK。\n'
            '4. 帳號註銷：您可隨時在設定中重設本地保險庫或永久刪除雲端同步資料。',
        en: '1. Zero-Knowledge Encryption: Your master password and vault entries are encrypted/decrypted locally and never sent in plaintext.\n'
            '2. Biometrics: Fingerprint/Face ID is handled solely by hardware security modules (Keystore / Secure Enclave); biometric data never leaves your device.\n'
            '3. No Ads or Tracking: keypass contains zero third-party analytics or ad SDKs.\n'
            '4. Account Deletion: You can permanently delete your cloud account and local vault at any time in Settings.',
        ja: '1. ゼロ知識暗号化：マスターパスワードと登録情報は端末内でのみ復号され、平文が送信されることはありません。\n'
            '2. 生体認証：指紋・顔認証は端末のハードウェア安全領域で処理され、生体情報は外部に送信されません。\n'
            '3. 広告・追跡なし：第三者の広告や解析SDKを一切含みません。\n'
            '4. アカウント削除：設定画面からいつでもクラウドおよび端末内データを完全削除できます。',
      );
  String get copyPrivacyUrl => _t(
        zh: '复制隐私政策网址',
        zhTw: '複製隱私權政策網址',
        en: 'Copy Policy URL',
        ja: 'URLをコピー',
      );
  String get privacyUrlCopied => _t(
        zh: '隐私政策网址已复制',
        zhTw: '隱私權政策網址已複製',
        en: 'Privacy Policy URL copied',
        ja: 'プライバシーポリシーURLをコピーしました',
      );

  String get versionTitle => _t(zh: '版本与加密引擎', zhTw: '版本與加密引擎', en: 'Version & Cryptography', ja: 'バージョン・暗号仕様');
  String get versionSubtitle => 'keypass v1.0.0 • Argon2id + HKDF-SHA256 + AES-256-GCM';
}
