class ScoredWord {
  final String word;
  final bool matched;
  const ScoredWord(this.word, {required this.matched});
}

List<ScoredWord> scoreAccuracy(String transcript, String target) {
  final targetWords = _normalize(target);
  final transcriptWords = _normalize(transcript);
  if (targetWords.isEmpty) return const [];
  final matched = _lcsMatched(transcriptWords, targetWords);
  return List.generate(
    targetWords.length,
    (i) => ScoredWord(targetWords[i], matched: matched[i]),
  );
}

double accuracyScore(List<ScoredWord> scored) {
  if (scored.isEmpty) return 1.0;
  return scored.where((w) => w.matched).length / scored.length;
}

List<String> _normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .toList();

List<bool> _lcsMatched(List<String> a, List<String> b) {
  final m = a.length, n = b.length;
  final dp = List.generate(m + 1, (_) => List.filled(n + 1, 0));
  for (var i = 1; i <= m; i++) {
    for (var j = 1; j <= n; j++) {
      dp[i][j] = a[i - 1] == b[j - 1]
          ? dp[i - 1][j - 1] + 1
          : (dp[i - 1][j] > dp[i][j - 1] ? dp[i - 1][j] : dp[i][j - 1]);
    }
  }
  final result = List.filled(n, false);
  var i = m, j = n;
  while (i > 0 && j > 0) {
    if (a[i - 1] == b[j - 1]) { result[j - 1] = true; i--; j--; }
    else if (dp[i - 1][j] > dp[i][j - 1]) { i--; }
    else { j--; }
  }
  return result;
}
