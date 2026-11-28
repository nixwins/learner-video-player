import 'package:flutter/material.dart';
import 'package:learner_video_player/core/theme.dart';
import 'package:learner_video_player/features/subtitles/domain/subtitle_tokenizer.dart';

class ClickableWords extends StatelessWidget {
  const ClickableWords({
    super.key,
    required this.text,
    required this.style,
    required this.onWordTap,
    this.highlightedWord,
    this.highlightAll = false,
    this.alignment = WrapAlignment.center,
    this.highlightedPhrases = const {},
    this.onPhraseTap,
  });

  final String text;
  final TextStyle style;
  final ValueChanged<String> onWordTap;
  final String? highlightedWord;
  final bool highlightAll;
  final WrapAlignment alignment;
  final Set<String> highlightedPhrases;
  final ValueChanged<String>? onPhraseTap;

  @override
  Widget build(BuildContext context) {
    final highlighted = highlightedWord?.toLowerCase();
    final tokens = tokenizeSubtitle(text);
    final groups = _groupPhrases(tokens, highlightedPhrases);

    return Wrap(
      alignment: alignment,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final group in groups)
          switch (group) {
            _PhraseGroup g => _Phrase(
              g.display,
              g.canonical,
              style: style,
              onTap: onPhraseTap ?? onWordTap,
            ),
            _WordGroup g => _Word(
              g.text,
              style: style,
              active: highlightAll || g.text.toLowerCase() == highlighted,
              onTap: () => onWordTap(g.text),
            ),
            _SepGroup g => Text(g.text, style: style),
          },
      ],
    );
  }
}

sealed class _Group {}

class _PhraseGroup extends _Group {
  _PhraseGroup(this.display, this.canonical);
  final String display;
  final String canonical;
}

class _WordGroup extends _Group {
  _WordGroup(this.text);
  final String text;
}

class _SepGroup extends _Group {
  _SepGroup(this.text);
  final String text;
}

List<_Group> _groupPhrases(List<SubtitleToken> tokens, Set<String> phrases) {
  if (phrases.isEmpty) {
    return [
      for (final t in tokens)
        t.isWord ? _WordGroup(t.text) : _SepGroup(t.text),
    ];
  }

  final groups = <_Group>[];
  var i = 0;
  while (i < tokens.length) {
    if (!tokens[i].isWord) {
      groups.add(_SepGroup(tokens[i].text));
      i++;
      continue;
    }
    var matched = false;
    // Try trigram then bigram
    for (final len in [3, 2]) {
      final wordTokens = <SubtitleToken>[];
      var j = i;
      while (j < tokens.length && wordTokens.length < len) {
        if (tokens[j].isWord) wordTokens.add(tokens[j]);
        j++;
      }
      if (wordTokens.length == len) {
        final canonical = wordTokens.map((t) => t.text.toLowerCase()).join(' ');
        if (phrases.contains(canonical)) {
          final display = tokens
              .sublist(i, j)
              .map((t) => t.text)
              .join();
          groups.add(_PhraseGroup(display, canonical));
          i = j;
          matched = true;
          break;
        }
      }
    }
    if (!matched) {
      groups.add(_WordGroup(tokens[i].text));
      i++;
    }
  }
  return groups;
}

class _Phrase extends StatefulWidget {
  const _Phrase(
    this.display,
    this.canonical, {
    required this.style,
    required this.onTap,
  });

  final String display;
  final String canonical;
  final TextStyle style;
  final ValueChanged<String> onTap;

  @override
  State<_Phrase> createState() => _PhraseState();
}

class _PhraseState extends State<_Phrase> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: () => widget.onTap(widget.canonical),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: BoxDecoration(
            color: _hovered
                ? Colors.amber.withValues(alpha: 0.5)
                : Colors.amber.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(widget.display, style: widget.style),
        ),
      ),
    );
  }
}

class _Word extends StatefulWidget {
  const _Word(
    this.word, {
    required this.style,
    required this.active,
    required this.onTap,
  });

  final String word;
  final TextStyle style;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_Word> createState() => _WordState();
}

class _WordState extends State<_Word> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final highlighted = _hovered || widget.active;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Text(
          widget.word,
          style: widget.style.copyWith(
            color: highlighted ? AppColors.accentSoft : widget.style.color,
            decoration: highlighted ? TextDecoration.underline : null,
            decorationColor: AppColors.accentSoft,
            decorationThickness: 2,
          ),
        ),
      ),
    );
  }
}
