// lib/widgets/voice_search.dart
//
// Search by voice. The microphone button in the search bar opens a sheet
// that asks the device for microphone permission (the system prompt), then
// listens and shows the words live. The final words become the search.
// English or Bangla can be picked. Uses speech_to_text: the device's speech
// recognition on Android / iOS, the browser's on the web (Chrome, Edge).

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../theme/app_theme.dart';

/// Shared recognizer (one per app, initialised on first use).
final SpeechToText _speech = SpeechToText();

/// Turns spoken words into a search query: trims, drops trailing
/// punctuation the recognizer adds ("Tomato." → "tomato").
String cleanVoiceQuery(String words) => words
    .trim()
    .replaceAll(RegExp(r'[.?!,।]+$'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .toLowerCase();

/// Opens the voice search sheet; returns the spoken query, or null.
Future<String?> showVoiceSearch(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (_) => const _VoiceSearchSheet(),
  );
}

enum _Phase { starting, listening, noMatch, denied, unavailable, error }

class _VoiceSearchSheet extends StatefulWidget {
  const _VoiceSearchSheet();

  @override
  State<_VoiceSearchSheet> createState() => _VoiceSearchSheetState();
}

class _VoiceSearchSheetState extends State<_VoiceSearchSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  _Phase _phase = _Phase.starting;
  String _words = '';
  String _locale = 'en_US';
  double _level = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _pulse.dispose();
    _speech.errorListener = null;
    _speech.statusListener = null;
    if (_speech.isListening) _speech.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.starting;
      _words = '';
    });
    bool ready;
    try {
      // First use: the system asks for microphone permission here.
      ready = await _speech.initialize(
        options: [SpeechToText.androidNoBluetooth],
      );
    } catch (_) {
      ready = false;
    }
    if (!mounted) return;
    _speech.errorListener = _onError;
    _speech.statusListener = _onStatus;
    if (!ready) {
      final allowed = await _speech.hasPermission.catchError((_) => false);
      if (!mounted) return;
      setState(() => _phase = allowed ? _Phase.unavailable : _Phase.denied);
      return;
    }
    try {
      await _speech.listen(
        onResult: _onResult,
        onSoundLevelChange: (l) {
          if (mounted) setState(() => _level = l);
        },
        listenOptions: SpeechListenOptions(
          localeId: _locale,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.search,
          listenFor: const Duration(seconds: 15),
          pauseFor: const Duration(seconds: 3),
        ),
      );
      if (mounted) setState(() => _phase = _Phase.listening);
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.error);
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    if (!mounted) return;
    setState(() => _words = r.recognizedWords);
    if (r.finalResult) _finish();
  }

  void _onStatus(String status) {
    // "done" / "notListening": the recognizer stopped on its own.
    if (!mounted || _phase != _Phase.listening) return;
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      _finish();
    }
  }

  void _onError(SpeechRecognitionError e) {
    if (!mounted || _closing) return;
    final msg = e.errorMsg;
    // Our own cancel (e.g. switching language) aborts the old session.
    if (msg == 'aborted' || msg == 'error_client') return;
    setState(() {
      if (msg.contains('supported')) {
        _phase = _Phase.unavailable;
      } else if (msg.contains('permission') ||
          msg.contains('not-allowed') ||
          msg.contains('service-not-allowed')) {
        _phase = _Phase.denied;
      } else if (msg.contains('no_match') ||
          msg.contains('speech_timeout') ||
          msg.contains('no-speech')) {
        _phase = _Phase.noMatch;
      } else {
        _phase = _Phase.error;
      }
    });
  }

  void _finish() {
    if (_closing) return;
    final q = cleanVoiceQuery(_words);
    if (q.isEmpty) {
      setState(() => _phase = _Phase.noMatch);
      return;
    }
    _closing = true;
    Navigator.of(context).pop(q);
  }

  Future<void> _stop() async {
    await _speech.stop();
    if (mounted) _finish();
  }

  Future<void> _switchLanguage(String locale) async {
    if (locale == _locale) return;
    await _speech.cancel();
    setState(() => _locale = locale);
    await _start();
  }

  @override
  Widget build(BuildContext context) {
    final listening = _phase == _Phase.listening;
    final (title, hint) = switch (_phase) {
      _Phase.starting => ('Getting the microphone ready…', ''),
      _Phase.listening => (
        _words.isEmpty ? 'Listening…' : '“$_words”',
        'Say a product, e.g. “tomato” or “soybean oil”',
      ),
      _Phase.noMatch => (
        "Didn't catch that",
        'Tap the microphone and try again.',
      ),
      _Phase.denied => (
        'Microphone is blocked',
        'Allow microphone access for Daily Basket in your phone or browser '
            'settings, then try again.',
      ),
      _Phase.unavailable => (
        'Voice search is not available here',
        'This device or browser has no speech recognition. Please type '
            'instead.',
      ),
      _Phase.error => (
        'Something went wrong',
        'Check your internet connection and try again.',
      ),
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Search by voice', style: AppText.sectionTitle),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(value: 'en_US', label: Text('English')),
                ButtonSegment(value: 'bn_BD', label: Text('বাংলা')),
              ],
              selected: {_locale},
              onSelectionChanged: (s) => _switchLanguage(s.first),
            ),
            const SizedBox(height: 24),
            _MicButton(
              pulse: _pulse,
              active: listening,
              level: _level,
              onTap: listening
                  ? _stop
                  : (_phase == _Phase.starting ? null : _start),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppText.body.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (listening)
              TextButton(onPressed: _stop, child: const Text('Done'))
            else
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Big round microphone; pulses (and grows with the voice) while listening.
class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.pulse,
    required this.active,
    required this.level,
    required this.onTap,
  });

  final Animation<double> pulse;
  final bool active;
  final double level;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Sound level is roughly -2…10 dB on Android, 0 elsewhere.
    final boost = active ? (level.clamp(0, 10) / 10) * 14 : 0.0;
    return SizedBox(
      width: 150,
      height: 150,
      child: AnimatedBuilder(
        animation: pulse,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            if (active)
              for (final offset in [0.0, 0.5])
                Builder(
                  builder: (context) {
                    final t = (pulse.value + offset) % 1;
                    return Container(
                      width: 84 + 66 * t,
                      height: 84 + 66 * t,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.primary.withValues(
                          alpha: 0.22 * (1 - t),
                        ),
                      ),
                    );
                  },
                ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 84 + boost,
              height: 84 + boost,
              child: Material(
                color: active ? AppColors.primaryFill : AppColors.mint,
                shape: const CircleBorder(),
                elevation: active ? 6 : 0,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onTap,
                  child: Icon(
                    active ? Icons.mic_rounded : Icons.mic_none_rounded,
                    size: 40,
                    color: active ? Colors.white : AppColors.primary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
