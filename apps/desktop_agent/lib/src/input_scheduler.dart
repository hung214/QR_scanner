/// 送出後綴鍵（B3.2）。
enum SuffixKey {
  /// Enter。
  enter('Enter'),

  /// Tab。
  tab('Tab'),

  /// 無後綴。
  none('無');

  const SuffixKey(this.label);

  /// UI 顯示名稱。
  final String label;

  static SuffixKey fromName(String? name) => SuffixKey.values
      .firstWhere((v) => v.name == name, orElse: () => SuffixKey.enter);
}

/// 單一輸入事件：文字碼點或後綴鍵。
sealed class ScheduledInput {
  /// 執行前的等待時間。
  final Duration delayBefore;

  const ScheduledInput(this.delayBefore);
}

/// 輸入一個 Unicode 碼點。
class CharInput extends ScheduledInput {
  /// 要輸入的字元（單一碼點）。
  final String char;

  const CharInput(this.char, super.delayBefore);
}

/// 按下特殊鍵（Enter／Tab）。
class KeyInput extends ScheduledInput {
  /// 鍵名（`enter` / `tab`）。
  final String key;

  const KeyInput(this.key, super.delayBefore);
}

/// 輸入排程器（B3.2，純邏輯可測試）。
///
/// 「收到掃描結果 → 逐字輸入 → 送出後綴鍵」：
/// - 每個字元前有 [charDelayMs] 的間隔（預設 10ms）；
/// - 最後依 [suffix] 附加 Enter／Tab／無。
class InputScheduler {
  /// 產生輸入序列。
  ///
  /// [text] 為空時只回傳後綴鍵（或空序列）。
  static List<ScheduledInput> schedule(
    String text, {
    required SuffixKey suffix,
    required int charDelayMs,
  }) {
    final delay = Duration(milliseconds: charDelayMs.clamp(0, 500));
    final inputs = <ScheduledInput>[
      for (final rune in text.runes) CharInput(String.fromCharCode(rune), delay),
    ];
    switch (suffix) {
      case SuffixKey.enter:
        inputs.add(KeyInput('enter', delay));
      case SuffixKey.tab:
        inputs.add(KeyInput('tab', delay));
      case SuffixKey.none:
        break;
    }
    return inputs;
  }
}
