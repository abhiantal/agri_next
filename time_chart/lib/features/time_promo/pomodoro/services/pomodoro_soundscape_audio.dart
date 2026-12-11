import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import '../models/pomodoro_session_model.dart';

/// Pure-Dart synthesizer that generates seamless looping PCM WAV files for
/// built-in focus [AmbientSoundscape] presets in the app temporary cache.
class PomodoroSoundscapeAudio {
  PomodoroSoundscapeAudio._();

  static const int sampleRate = 22050;
  static const int loopSeconds = 4;

  static final Map<AmbientSoundscape, String> _cachedPaths = {};

  /// Returns a cached local `.wav` file path for [soundscape], or `null` for
  /// [AmbientSoundscape.none] or if filesystem access is unavailable.
  static Future<String?> ensureWavFilePath(AmbientSoundscape soundscape) async {
    if (soundscape == AmbientSoundscape.none) return null;
    final cached = _cachedPaths[soundscape];
    if (cached != null) {
      try {
        if (await File(cached).exists()) {
          return cached;
        }
      } catch (_) {}
    }

    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}${Platform.pathSeparator}pomodoro_soundscape_${soundscape.name}.wav',
      );
      final bytes = buildWavBytes(soundscape);
      await file.writeAsBytes(bytes, flush: true);
      _cachedPaths[soundscape] = file.path;
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Generates a seamless 4-second 16-bit mono PCM WAV buffer for [soundscape].
  static Uint8List buildWavBytes(AmbientSoundscape soundscape) {
    if (soundscape == AmbientSoundscape.none) {
      return Uint8List(0);
    }

    final int numSamples = sampleRate * loopSeconds;
    final Float64List raw = Float64List(numSamples);

    switch (soundscape) {
      case AmbientSoundscape.binaural40Hz:
        _synthesizeGammaWaves(raw);
        break;
      case AmbientSoundscape.cyberRain:
        _synthesizeCyberRain(raw);
        break;
      case AmbientSoundscape.deepSpace:
        _synthesizeDeepSpace(raw);
        break;
      case AmbientSoundscape.lofiBeats:
        _synthesizeLofiBeats(raw);
        break;
      case AmbientSoundscape.none:
        break;
    }

    return _encodePcm16MonoWav(raw, sampleRate);
  }

  static void _synthesizeGammaWaves(Float64List out) {
    const double twoPi = 2.0 * math.pi;
    for (int i = 0; i < out.length; i++) {
      final t = i / sampleRate;
      // 160 Hz warm carrier + 200 Hz (40 Hz beat interval) + 40 Hz gentle pulse
      final carrier = 0.55 * math.sin(twoPi * 160.0 * t);
      final offset = 0.35 * math.sin(twoPi * 200.0 * t);
      final sub = 0.25 * math.sin(twoPi * 80.0 * t);
      final gammaPulse = 0.85 + 0.15 * math.sin(twoPi * 40.0 * t);
      final swell = 0.88 + 0.12 * math.sin(twoPi * 0.25 * t);
      out[i] = 0.32 * swell * gammaPulse * (carrier + offset + sub);
    }
  }

  static void _synthesizeCyberRain(Float64List out) {
    final rng = math.Random(4242);
    final int fadeSamples = (sampleRate * 0.25).round();
    final Float64List work = Float64List(out.length + fadeSamples);

    // 3-stage Voss-style running pink filter for warm rain texture
    double b0 = 0.0, b1 = 0.0, b2 = 0.0;
    const double twoPi = 2.0 * math.pi;

    for (int i = 0; i < work.length; i++) {
      final white = rng.nextDouble() * 2.0 - 1.0;
      b0 = 0.997 * b0 + white * 0.099;
      b1 = 0.985 * b1 + white * 0.055;
      b2 = 0.940 * b2 + white * 0.035;
      double sample = (b0 + b1 + b2 + white * 0.04) * 0.35;

      // Occasional soft raindrop shimmer
      if (i % 735 == 0 || i % 1180 == 0) {
        sample += 0.08 * math.sin(twoPi * 880.0 * (i / sampleRate));
      }
      work[i] = sample;
    }

    for (int i = 0; i < out.length; i++) {
      if (i < fadeSamples) {
        final alpha = i / fadeSamples;
        out[i] = work[i] * alpha + work[out.length + i] * (1.0 - alpha);
      } else {
        out[i] = work[i];
      }
    }
  }

  static void _synthesizeDeepSpace(Float64List out) {
    const double twoPi = 2.0 * math.pi;
    // All frequencies are integer multiples over 4s loop -> zero boundary click
    for (int i = 0; i < out.length; i++) {
      final t = i / sampleRate;
      final swell = 0.75 + 0.25 * math.sin(twoPi * 0.25 * t);
      final pad1 = math.sin(twoPi * 65.0 * t); // Low C2-ish drone
      final pad2 = 0.55 * math.sin(twoPi * 97.5 * t); // Fifth resonance
      final pad3 = 0.35 * math.sin(twoPi * 130.0 * t); // Octave
      final shimmer =
          0.12 *
          math.sin(twoPi * 260.0 * t) *
          (0.5 + 0.5 * math.sin(twoPi * 0.5 * t));
      out[i] = 0.30 * swell * (pad1 + pad2 + pad3 + shimmer) / 1.8;
    }
  }

  static void _synthesizeLofiBeats(Float64List out) {
    const double twoPi = 2.0 * math.pi;
    for (int i = 0; i < out.length; i++) {
      final t = i / sampleRate;
      // 4 beats over 4 seconds (60 BPM warm Rhodes pad + soft kick impulse)
      final beatPhase = t - t.floorToDouble();
      final barHalf = t < 2.0;

      // Warm jazz seventh chord (Am7 -> Fmaj7)
      final f1 = barHalf ? 220.0 : 174.5;
      final f2 = barHalf ? 261.5 : 220.0;
      final f3 = barHalf ? 329.5 : 261.5;
      final f4 = barHalf ? 392.0 : 329.5;
      final chord =
          (math.sin(twoPi * f1 * t) +
              0.7 * math.sin(twoPi * f2 * t) +
              0.5 * math.sin(twoPi * f3 * t) +
              0.35 * math.sin(twoPi * f4 * t)) *
          0.18;

      // Muted warm kick on each quarter note
      final kickEnv = math.exp(-beatPhase * 12.0);
      final kickFreq = 52.0 + 48.0 * math.exp(-beatPhase * 22.0);
      final kick = 0.24 * kickEnv * math.sin(twoPi * kickFreq * beatPhase);

      out[i] = (chord + kick).clamp(-0.95, 0.95);
    }
  }

  static Uint8List _encodePcm16MonoWav(Float64List samples, int sr) {
    final int dataSize = samples.length * 2;
    final byteData = ByteData(44 + dataSize);

    // RIFF header
    byteData.setUint8(0, 0x52); // R
    byteData.setUint8(1, 0x49); // I
    byteData.setUint8(2, 0x46); // F
    byteData.setUint8(3, 0x46); // F
    byteData.setUint32(4, 36 + dataSize, Endian.little);
    byteData.setUint8(8, 0x57); // W
    byteData.setUint8(9, 0x41); // A
    byteData.setUint8(10, 0x56); // V
    byteData.setUint8(11, 0x45); // E

    // fmt chunk
    byteData.setUint8(12, 0x66); // f
    byteData.setUint8(13, 0x6D); // m
    byteData.setUint8(14, 0x74); // t
    byteData.setUint8(15, 0x20); // ' '
    byteData.setUint32(16, 16, Endian.little); // PCM chunk size
    byteData.setUint16(20, 1, Endian.little); // PCM format
    byteData.setUint16(22, 1, Endian.little); // Mono
    byteData.setUint32(24, sr, Endian.little);
    byteData.setUint32(28, sr * 2, Endian.little); // ByteRate
    byteData.setUint16(32, 2, Endian.little); // BlockAlign
    byteData.setUint16(34, 16, Endian.little); // BitsPerSample

    // data chunk
    byteData.setUint8(36, 0x64); // d
    byteData.setUint8(37, 0x61); // a
    byteData.setUint8(38, 0x74); // t
    byteData.setUint8(39, 0x61); // a
    byteData.setUint32(40, dataSize, Endian.little);

    for (int i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      final pcm = (clamped * 32767.0).round().clamp(-32768, 32767);
      byteData.setInt16(44 + i * 2, pcm, Endian.little);
    }

    return byteData.buffer.asUint8List();
  }
}
