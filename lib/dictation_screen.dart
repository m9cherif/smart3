import 'dart:async';

import 'package:flutter/material.dart';

import 'package:smart_student_ai/app_controller.dart';
import 'package:smart_student_ai/app_strings.dart';
import 'package:smart_student_ai/dictation_feedback.dart';
import 'package:smart_student_ai/dictation_highlight.dart';
import 'package:smart_student_ai/dictation_monitor.dart';
import 'package:smart_student_ai/database_service.dart';
import 'package:smart_student_ai/speech_service.dart';
import 'package:smart_student_ai/app_customization_panel.dart';
import 'package:smart_student_ai/ai_service.dart';
import 'package:smart_student_ai/auth_service.dart';

class DictationScreen extends StatefulWidget {
  final String? initialText;
  const DictationScreen({super.key, this.initialText});

  @override
  State<DictationScreen> createState() => _DictationScreenState();
}

class _DictationScreenState extends State<DictationScreen>
    with SingleTickerProviderStateMixin {
  final SpeechService _speechService = SpeechService();

  String _sourceText = '';
  String _spokenText = '';
  String _statusMessage = '';
  bool _isRecording = false;
  DictationAnalysis? _analysis;
  DictationHighlight? _highlight;
  DictationMonitor? _monitor;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _sourceText = (widget.initialText ?? '').trim();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sourceText.isNotEmpty && _statusMessage.isEmpty) {
      _statusMessage = AppStrings.of(context).dictationPassageLoaded;
    }
  }

  Future<void> _recordSpeech() async {
    final strings = AppStrings.of(context);
    if (_sourceText.trim().isEmpty || _isRecording) {
      if (_sourceText.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.dictationLoadBeforeRecording)),
        );
      }
      return;
    }

    _monitor = DictationMonitor(expectedText: _sourceText);

    setState(() {
      _isRecording = true;
      _analysis = null;
      _statusMessage = strings.dictationListening;
    });
    unawaited(DictationFeedback.playStart());

    try {
      final sttLocale = switch (AIService.detectTextLanguage(_sourceText)) {
        AppLanguage.arabic => const Locale('ar'),
        AppLanguage.french => const Locale('fr'),
        AppLanguage.english => const Locale('en'),
      };
      final speech = await _speechService.recordRealtime(
        maxDuration: const Duration(seconds: 60),
        locale: sttLocale,
        onText: (text) {
          if (!mounted) return;
          final cue = _monitor?.update(text);
          if (cue != null) {
            unawaited(DictationFeedback.play(cue));
          }
          setState(() {
            _spokenText = text;
            _highlight = buildDictationHighlight(_sourceText, text);
            _statusMessage = strings.dictationListening;
          });
        },
      );
      if (!mounted) {
        return;
      }

      final cue = _monitor?.flush(speech);
      if (cue != null) {
        unawaited(DictationFeedback.play(cue));
      }

      final analysis = _buildAnalysis(_sourceText, speech);
      setState(() {
        _spokenText = speech;
        _analysis = analysis;
        _highlight = buildDictationHighlight(_sourceText, speech);
        _statusMessage = speech.isEmpty
            ? strings.dictationNoSpeech
            : strings.dictationAnalysisReady;
      });

      if (speech.trim().isNotEmpty) {
        await _saveDictationSession(analysis);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _statusMessage = error is StateError
            ? error.message
            : error is AiException
            ? error.message
            : strings.dictationSpeechFailed;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isRecording = false;
        });
      }
    }
  }

  Future<void> _stopRecording() async {
    await _speechService.stop();
  }

  void _resetSession() {
    _monitor?.reset();
    setState(() {
      _spokenText = '';
      _analysis = null;
      _highlight = null;
      _statusMessage = '';
    });
  }

  Future<void> _saveDictationSession(DictationAnalysis analysis) async {
    final strings = AppStrings.of(context);

    try {
      final result = await DatabaseService.instance.recordDictationSession(
        sourceText: _sourceText.trim(),
        spokenText: _spokenText.trim(),
        accuracy: analysis.accuracy,
        matchedWordCount: analysis.matchedWordCount,
        missedWords: analysis.missedWords,
        extraWords: analysis.extraWords,
        mismatchedPairs: analysis.mismatchedPairs,
      );

      // Sync the award to the cloud account (fire-and-forget).
      AuthService.instance.pushProgress(
        xpDelta: result.xpEarned,
        dictationDelta: 1,
        source: 'dictation',
      );

      if (!mounted) {
        return;
      }

      // Progress is recorded but we no longer show XP/Level UI here
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.progressSaveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final analysis = _analysis;
    final highlight = _highlight;
    final accuracy = highlight?.accuracy ?? 0;
    final hasHighlight =
        highlight != null &&
        (highlight.expected.isNotEmpty || highlight.spoken.isNotEmpty);

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.dictationTitle),
        actions: <Widget>[
          IconButton(
            onPressed: () {
              setState(() {
                DictationFeedback.enabled = !DictationFeedback.enabled;
              });
              if (DictationFeedback.enabled) {
                unawaited(DictationFeedback.play(DictationCue.added));
              }
            },
            tooltip: DictationFeedback.enabled
                ? strings.dictationFeedbackOn
                : strings.dictationFeedbackOff,
            icon: Icon(
              DictationFeedback.enabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
            ),
          ),
          const AppSettingsButton(),
          IconButton(
            onPressed: _resetSession,
            tooltip: strings.dictationResetTooltip,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: <Widget>[
          _RecordingHeader(
            strings: strings,
            statusMessage: _statusMessage.isEmpty
                ? strings.dictationInitialStatus
                : _statusMessage,
            isRecording: _isRecording,
            accuracy: accuracy,
            highlight: hasHighlight ? highlight : null,
            pulse: _pulse,
            onToggle: _isRecording ? _stopRecording : _recordSpeech,
            canRecord: _sourceText.trim().isNotEmpty,
          ),
          const SizedBox(height: 18),
          // The loaded passage is hidden while recording so the reader is not
          // reading along with the app.
          if (!_isRecording) ...[
            _HighlightPanel(
              icon: Icons.menu_book_rounded,
              title: strings.dictationExpectedPassage,
              emptyState: strings.dictationSourcesInHub,
              fallbackText: _sourceText,
              words: highlight?.expected ?? const <HighlightedWord>[],
              showLegend: true,
            ),
            const SizedBox(height: 18),
          ],
          _HighlightPanel(
            icon: Icons.record_voice_over_rounded,
            title: strings.dictationCapturedSpeech,
            emptyState: strings.dictationEmptySpeech,
            fallbackText: _spokenText,
            words: highlight?.spoken ?? const <HighlightedWord>[],
            showLegend: false,
          ),
          if (analysis != null) ...[
            const SizedBox(height: 22),
            Row(
              children: <Widget>[
                Icon(Icons.insights_rounded, color: scheme.primary, size: 22),
                const SizedBox(width: 8),
                Text(
                  strings.dictationPerformanceSummary,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: <Widget>[
                _AnalysisMetricCard(
                  label: strings.dictationAccuracy,
                  value: '${analysis.accuracy.toStringAsFixed(1)}%',
                  accent: _scoreColor(analysis.accuracy),
                  icon: Icons.speed_rounded,
                ),
                _AnalysisMetricCard(
                  label: strings.dictationMatched,
                  value: '${analysis.matchedWordCount}',
                  accent: _matchedColor,
                  icon: Icons.check_circle_rounded,
                ),
                _AnalysisMetricCard(
                  label: strings.dictationMissed,
                  value: '${analysis.missedWords.length}',
                  accent: _missedColor,
                  icon: Icons.error_rounded,
                ),
                _AnalysisMetricCard(
                  label: strings.dictationExtra,
                  value: '${analysis.extraWords.length}',
                  accent: _extraColor,
                  icon: Icons.add_circle_rounded,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (analysis.mismatchedPairs.isNotEmpty)
              _FeedbackPanel(
                title: strings.dictationChangedWords,
                accent: _changedColor,
                icon: Icons.swap_horiz_rounded,
                items: analysis.mismatchedPairs,
              ),
            if (analysis.missedWords.isNotEmpty) ...[
              const SizedBox(height: 12),
              _FeedbackPanel(
                title: strings.dictationMissedWords,
                accent: _missedColor,
                icon: Icons.arrow_downward_rounded,
                items: analysis.missedWords,
              ),
            ],
            if (analysis.extraWords.isNotEmpty) ...[
              const SizedBox(height: 12),
              _FeedbackPanel(
                title: strings.dictationExtraWords,
                accent: _extraColor,
                icon: Icons.arrow_upward_rounded,
                items: analysis.extraWords,
              ),
            ],
            if (analysis.missedWords.isEmpty &&
                analysis.extraWords.isEmpty &&
                analysis.mismatchedPairs.isEmpty) ...[
              const SizedBox(height: 12),
              _FeedbackPanel(
                title: strings.dictationResult,
                accent: _matchedColor,
                icon: Icons.verified_rounded,
                content: strings.dictationPerfectMatch,
              ),
            ],
          ],
        ],
      ),
    );
  }

  DictationAnalysis _buildAnalysis(String expectedText, String spokenText) {
    final highlight = buildDictationHighlight(expectedText, spokenText);
    return DictationAnalysis(
      accuracy: highlight.accuracy,
      matchedWordCount: highlight.matchedCount,
      missedWords: highlight.missedWords,
      extraWords: highlight.extraWords,
      mismatchedPairs: highlight.changedPairs,
    );
  }
}

const Color _matchedColor = Color(0xFF1B7F4B);
const Color _changedColor = Color(0xFFB26A00);
const Color _missedColor = Color(0xFFC63D2F);
const Color _extraColor = Color(0xFF6B4BC4);

Color _scoreColor(double accuracy) {
  if (accuracy >= 90) return _matchedColor;
  if (accuracy >= 70) return _changedColor;
  return _missedColor;
}

Color _wordTone(Color base, Brightness brightness) {
  if (brightness == Brightness.dark) {
    return Color.lerp(base, Colors.white, 0.45)!;
  }
  return base;
}

TextStyle _wordStyle(WordStatus status, Brightness brightness) {
  final base = switch (status) {
    WordStatus.matched => _matchedColor,
    WordStatus.changed => _changedColor,
    WordStatus.missed => _missedColor,
    WordStatus.extra => _extraColor,
  };
  final tone = _wordTone(base, brightness);
  return TextStyle(
    color: tone,
    fontWeight: FontWeight.w600,
    height: 1.7,
    background: Paint()..color = tone.withValues(alpha: 0.14),
    decoration: status == WordStatus.missed ? TextDecoration.lineThrough : null,
    decorationColor: tone,
    decorationThickness: 2,
  );
}

class _RecordingHeader extends StatelessWidget {
  const _RecordingHeader({
    required this.strings,
    required this.statusMessage,
    required this.isRecording,
    required this.accuracy,
    required this.highlight,
    required this.pulse,
    required this.onToggle,
    required this.canRecord,
  });

  final AppStrings strings;
  final String statusMessage;
  final bool isRecording;
  final double accuracy;
  final DictationHighlight? highlight;
  final Animation<double> pulse;
  final VoidCallback onToggle;
  final bool canRecord;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = isRecording
        ? scheme.onErrorContainer
        : scheme.onPrimaryContainer;
    final gradient = isRecording
        ? <Color>[
            scheme.errorContainer,
            Color.lerp(scheme.errorContainer, scheme.surface, 0.35)!,
          ]
        : <Color>[scheme.primaryContainer, scheme.secondaryContainer];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: (isRecording ? scheme.error : scheme.primary).withValues(
              alpha: 0.18,
            ),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _PulseMic(pulse: pulse, active: isRecording, color: foreground),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isRecording
                          ? strings.dictationReadingNow
                          : strings.dictationLiveFeedback,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foreground.withValues(alpha: 0.75),
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusMessage,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _AccuracyRing(value: accuracy, color: _scoreColor(accuracy)),
            ],
          ),
          if (highlight != null) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _StatPill(
                  label: strings.dictationLegendCorrect,
                  value: highlight!.matchedCount,
                  color: _matchedColor,
                ),
                _StatPill(
                  label: strings.dictationLegendChanged,
                  value: highlight!.changedCount,
                  color: _changedColor,
                ),
                _StatPill(
                  label: strings.dictationLegendMissed,
                  value: highlight!.missedWords.length,
                  color: _missedColor,
                ),
                _StatPill(
                  label: strings.dictationLegendExtra,
                  value: highlight!.extraWords.length,
                  color: _extraColor,
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed: canRecord ? onToggle : null,
              style: FilledButton.styleFrom(
                backgroundColor: isRecording ? scheme.error : scheme.primary,
                foregroundColor: isRecording
                    ? scheme.onError
                    : scheme.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: Icon(isRecording ? Icons.stop_rounded : Icons.mic_rounded),
              label: Text(
                isRecording
                    ? strings.dictationStopRecording
                    : strings.dictationRecord,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseMic extends StatelessWidget {
  const _PulseMic({
    required this.pulse,
    required this.active,
    required this.color,
  });

  final Animation<double> pulse;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (BuildContext context, Widget? child) {
        final value = active ? pulse.value : 0.0;
        return Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.16),
            boxShadow: active
                ? <BoxShadow>[
                    BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 8 + 14 * value,
                      spreadRadius: 1 + 5 * value,
                    ),
                  ]
                : null,
          ),
          child: Transform.scale(
            scale: 1 + 0.1 * value,
            child: Icon(Icons.graphic_eq_rounded, color: color, size: 26),
          ),
        );
      },
    );
  }
}

class _AccuracyRing extends StatelessWidget {
  const _AccuracyRing({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0, 100) / 100;
    return SizedBox(
      width: 64,
      height: 64,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: target),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        builder: (BuildContext context, double animated, Widget? child) {
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: animated,
                  strokeWidth: 6,
                  strokeCap: StrokeCap.round,
                  backgroundColor: Colors.white.withValues(alpha: 0.35),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              Text(
                '${(animated * 100).round()}%',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: color,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$label $value',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _HighlightPanel extends StatelessWidget {
  const _HighlightPanel({
    required this.icon,
    required this.title,
    required this.emptyState,
    required this.fallbackText,
    required this.words,
    required this.showLegend,
  });

  final IconData icon;
  final String title;
  final String emptyState;
  final String fallbackText;
  final List<HighlightedWord> words;
  final bool showLegend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brightness = theme.brightness;
    final hasWords = words.isNotEmpty;

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (hasWords)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${words.length}',
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            if (showLegend) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 8,
                children: <Widget>[
                  _LegendItem(
                    color: _matchedColor,
                    label: AppStrings.of(context).dictationLegendCorrect,
                    brightness: brightness,
                  ),
                  _LegendItem(
                    color: _changedColor,
                    label: AppStrings.of(context).dictationLegendChanged,
                    brightness: brightness,
                  ),
                  _LegendItem(
                    color: _missedColor,
                    label: AppStrings.of(context).dictationLegendMissed,
                    brightness: brightness,
                  ),
                  _LegendItem(
                    color: _extraColor,
                    label: AppStrings.of(context).dictationLegendExtra,
                    brightness: brightness,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            if (!hasWords)
              Text(
                fallbackText.isEmpty ? emptyState : fallbackText,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.6,
                ),
              )
            else
              SelectableText.rich(
                TextSpan(
                  children: <InlineSpan>[
                    for (var index = 0; index < words.length; index++)
                      TextSpan(
                        text: index == words.length - 1
                            ? words[index].text
                            : '${words[index].text} ',
                        style: _wordStyle(words[index].status, brightness),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.brightness,
  });

  final Color color;
  final String label;
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    final tone = _wordTone(color, brightness);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: tone,
          ),
        ),
      ],
    );
  }
}

class _AnalysisMetricCard extends StatelessWidget {
  const _AnalysisMetricCard({
    required this.label,
    required this.value,
    required this.accent,
    required this.icon,
  });

  final String label;
  final String value;
  final Color accent;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SizedBox(
      width: 156,
      child: Card(
        elevation: 0,
        color: accent.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: accent.withValues(alpha: 0.25)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedbackPanel extends StatelessWidget {
  const _FeedbackPanel({
    required this.title,
    required this.accent,
    required this.icon,
    this.content,
    this.items = const <String>[],
  });

  final String title;
  final Color accent;
  final IconData icon;
  final String? content;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = _wordTone(accent, theme.brightness);

    return Card(
      elevation: 0,
      color: accent.withValues(alpha: 0.07),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: accent.withValues(alpha: 0.22)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 18, color: tone),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: tone,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              Text(
                content ?? '',
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final item in items)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item,
                        style: TextStyle(
                          color: tone,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class DictationAnalysis {
  const DictationAnalysis({
    required this.accuracy,
    required this.matchedWordCount,
    required this.missedWords,
    required this.extraWords,
    required this.mismatchedPairs,
  });

  final double accuracy;
  final int matchedWordCount;
  final List<String> missedWords;
  final List<String> extraWords;
  final List<String> mismatchedPairs;
}
