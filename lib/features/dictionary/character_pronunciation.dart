import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/pronunciation_providers.dart';
import '../../core/async/serial_task_queue.dart';
import '../../core/language/pinyin_utils.dart';

class CharacterPronunciation extends ConsumerStatefulWidget {
  const CharacterPronunciation({required this.readings, super.key});

  final List<String> readings;

  @override
  ConsumerState<CharacterPronunciation> createState() =>
      _CharacterPronunciationState();
}

class _CharacterPronunciationState
    extends ConsumerState<CharacterPronunciation> {
  final _commands = SerialTaskQueue();
  AudioPlayer? _player;
  int _request = 0;

  Future<void> _play(String path) async {
    final request = ++_request;
    try {
      await _commands.add(() async {
        if (request != _request) return;
        final player = _player ??= AudioPlayer();
        await player.stop();
        if (request != _request) return;
        await player.setSource(AssetSource(path.substring('assets/'.length)));
        if (request != _request) return;
        await player.resume();
      });
    } on Exception {
      if (!mounted || request != _request) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('发音播放失败，请重试')),
      );
    }
  }

  @override
  void dispose() {
    ++_request;
    final player = _player;
    if (player != null) {
      unawaited(_commands.add(player.dispose).catchError((Object error) {
        debugPrint('Unable to dispose pronunciation player: $error');
      }));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final assets = ref.watch(mandarinPronunciationAssetsProvider).valueOrNull;
    if (assets == null) return const SizedBox.shrink();

    final clips = <String, String>{};
    for (final reading in widget.readings) {
      if (!PinyinUtils.isValidSyllable(reading)) continue;
      final syllable = PinyinUtils.normalize(reading);
      final tone = PinyinUtils.toneOf(reading);
      final path = '$mandarinPronunciationAssetDirectory$syllable$tone.mp3';
      if (assets.contains(path)) clips.putIfAbsent(path, () => reading);
    }
    if (clips.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 4,
      children: [
        for (final clip in clips.entries)
          Tooltip(
            message: '播放 ${clip.value}',
            child: TextButton.icon(
              onPressed: () => _play(clip.key),
              icon: const Icon(Icons.volume_up_outlined, size: 18),
              label: Text('听 ${clip.value}'),
            ),
          ),
      ],
    );
  }
}
