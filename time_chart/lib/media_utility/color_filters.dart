// ============================================================
// FILE: lib/media_utility/color_filters.dart
// Each filter now exposes both 'filter' (ColorFilter for preview)
// and 'matrix' (List<double> for server-side image processing)
// ============================================================

import 'package:flutter/material.dart';

class ColorFilters {
  // ── Raw matrix constants (reused for both ColorFilter and processing) ──

  static const List<double> _clarendonMatrix = [
    1.2,
    0,
    0,
    0,
    0,
    0,
    1.2,
    0,
    0,
    0,
    0,
    0,
    1.2,
    0,
    10,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _ginghamMatrix = [
    0.95,
    0.05,
    0.05,
    0,
    10,
    0.05,
    0.95,
    0.05,
    0,
    10,
    0.05,
    0.05,
    0.90,
    0,
    20,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _moonMatrix = [
    0.25,
    0.65,
    0.15,
    0,
    -10,
    0.20,
    0.70,
    0.15,
    0,
    -10,
    0.20,
    0.60,
    0.30,
    0,
    10,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _larkMatrix = [
    1.1,
    0,
    0,
    0,
    20,
    0,
    1.0,
    0,
    0,
    15,
    0,
    0,
    0.9,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _reyesMatrix = [
    1.05,
    0.1,
    0.05,
    0,
    15,
    0.05,
    1.0,
    0.05,
    0,
    10,
    0.05,
    0.1,
    0.95,
    0,
    5,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _junoMatrix = [
    1.2,
    0.05,
    0,
    0,
    0,
    0,
    1.1,
    0.05,
    0,
    0,
    -0.05,
    0,
    1.0,
    0,
    10,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _slumberMatrix = [
    0.9,
    0.1,
    0.05,
    0,
    20,
    0.05,
    0.85,
    0.1,
    0,
    15,
    0.05,
    0.1,
    0.85,
    0,
    25,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _cremaMatrix = [
    1.0,
    0.1,
    0.1,
    0,
    25,
    0.1,
    0.95,
    0.05,
    0,
    20,
    0.05,
    0.05,
    0.9,
    0,
    15,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _ludwigMatrix = [
    1.05,
    0.05,
    0,
    0,
    5,
    0,
    1.0,
    0.05,
    0,
    0,
    0,
    0.05,
    0.95,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _adenMatrix = [
    0.9,
    0.1,
    0.1,
    0,
    30,
    0.1,
    0.9,
    0.1,
    0,
    25,
    0.1,
    0.1,
    0.85,
    0,
    35,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _valenciaMatrix = [
    1.15,
    0.1,
    0,
    0,
    15,
    0.05,
    1.05,
    0,
    0,
    10,
    0,
    0,
    0.95,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _nashvilleMatrix = [
    1.1,
    0.15,
    0.05,
    0,
    20,
    0,
    1.0,
    0.05,
    0,
    10,
    -0.05,
    0.1,
    0.95,
    0,
    30,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _sierraMatrix = [
    1.05,
    0.2,
    0.1,
    0,
    10,
    0.1,
    1.0,
    0.1,
    0,
    5,
    0.05,
    0.1,
    0.9,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _mayfairMatrix = [
    1.1,
    0.1,
    0.1,
    0,
    10,
    0.05,
    1.0,
    0.05,
    0,
    5,
    0.05,
    0.1,
    0.95,
    0,
    15,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _hudsonMatrix = [
    1.0,
    0,
    0,
    0,
    0,
    0,
    1.0,
    0.1,
    0,
    0,
    0.1,
    0.15,
    1.1,
    0,
    20,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _riseMatrix = [
    1.1,
    0.1,
    0,
    0,
    25,
    0.05,
    1.05,
    0.05,
    0,
    20,
    0,
    0.05,
    0.95,
    0,
    15,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _amaroMatrix = [
    1.1,
    0.1,
    0.1,
    0,
    30,
    0.1,
    1.1,
    0.1,
    0,
    25,
    0.1,
    0.1,
    1.0,
    0,
    20,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _brannanMatrix = [
    1.3,
    0.1,
    0,
    0,
    -20,
    0,
    1.1,
    0.1,
    0,
    -10,
    -0.1,
    0.1,
    1.1,
    0,
    10,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _vividMatrix = [
    1.3,
    0,
    0,
    0,
    0,
    0,
    1.3,
    0,
    0,
    0,
    0,
    0,
    1.3,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _sepiaMatrix = [
    0.393,
    0.769,
    0.189,
    0,
    0,
    0.349,
    0.686,
    0.168,
    0,
    0,
    0.272,
    0.534,
    0.131,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _blackAndWhiteMatrix = [
    0.299,
    0.587,
    0.114,
    0,
    0,
    0.299,
    0.587,
    0.114,
    0,
    0,
    0.299,
    0.587,
    0.114,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _coolMatrix = [
    0.9,
    0,
    0,
    0,
    0,
    0,
    1.0,
    0.05,
    0,
    0,
    0.1,
    0.1,
    1.15,
    0,
    10,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _warmMatrix = [
    1.15,
    0.05,
    0,
    0,
    10,
    0,
    1.0,
    0,
    0,
    5,
    0,
    0,
    0.9,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _vintageMatrix = [
    0.9,
    0.4,
    0.1,
    0,
    15,
    0.2,
    0.8,
    0.1,
    0,
    10,
    0.1,
    0.3,
    0.6,
    0,
    20,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _dramaticMatrix = [
    1.4,
    0,
    0,
    0,
    -30,
    0,
    1.4,
    0,
    0,
    -30,
    0,
    0,
    1.4,
    0,
    -30,
    0,
    0,
    0,
    1,
    0,
  ];

  static const List<double> _fadedMatrix = [
    0.9,
    0,
    0,
    0,
    30,
    0,
    0.9,
    0,
    0,
    30,
    0,
    0,
    0.9,
    0,
    30,
    0,
    0,
    0,
    1,
    0,
  ];

  // ── Static ColorFilter getters (use the constants above) ──

  static ColorFilter clarendon() => const ColorFilter.matrix(_clarendonMatrix);
  static ColorFilter gingham() => const ColorFilter.matrix(_ginghamMatrix);
  static ColorFilter moon() => const ColorFilter.matrix(_moonMatrix);
  static ColorFilter lark() => const ColorFilter.matrix(_larkMatrix);
  static ColorFilter reyes() => const ColorFilter.matrix(_reyesMatrix);
  static ColorFilter juno() => const ColorFilter.matrix(_junoMatrix);
  static ColorFilter slumber() => const ColorFilter.matrix(_slumberMatrix);
  static ColorFilter crema() => const ColorFilter.matrix(_cremaMatrix);
  static ColorFilter ludwig() => const ColorFilter.matrix(_ludwigMatrix);
  static ColorFilter aden() => const ColorFilter.matrix(_adenMatrix);
  static ColorFilter valencia() => const ColorFilter.matrix(_valenciaMatrix);
  static ColorFilter nashville() => const ColorFilter.matrix(_nashvilleMatrix);
  static ColorFilter sierra() => const ColorFilter.matrix(_sierraMatrix);
  static ColorFilter mayfair() => const ColorFilter.matrix(_mayfairMatrix);
  static ColorFilter hudson() => const ColorFilter.matrix(_hudsonMatrix);
  static ColorFilter rise() => const ColorFilter.matrix(_riseMatrix);
  static ColorFilter amaro() => const ColorFilter.matrix(_amaroMatrix);
  static ColorFilter brannan() => const ColorFilter.matrix(_brannanMatrix);
  static ColorFilter vivid() => const ColorFilter.matrix(_vividMatrix);
  static ColorFilter sepia() => const ColorFilter.matrix(_sepiaMatrix);
  static ColorFilter blackAndWhite() =>
      const ColorFilter.matrix(_blackAndWhiteMatrix);
  static ColorFilter cool() => const ColorFilter.matrix(_coolMatrix);
  static ColorFilter warm() => const ColorFilter.matrix(_warmMatrix);
  static ColorFilter vintage() => const ColorFilter.matrix(_vintageMatrix);
  static ColorFilter dramatic() => const ColorFilter.matrix(_dramaticMatrix);
  static ColorFilter faded() => const ColorFilter.matrix(_fadedMatrix);

  // ── Master filter list (curated Top 10 Snapchat-style presets with emojis) ──
  static List<Map<String, dynamic>> getAllFilters() {
    return [
      {
        'name': 'Original',
        'emoji': '✨',
        'accent': const Color(0xFF94A3B8),
        'filter': null,
        'matrix': null,
        'icon': Icons.filter_none,
      },
      {
        'name': 'Clarendon',
        'emoji': '⚡',
        'accent': const Color(0xFF00E5FF),
        'filter': clarendon(),
        'matrix': _clarendonMatrix,
        'icon': Icons.wb_sunny_outlined,
      },
      {
        'name': 'Vivid',
        'emoji': '🌈',
        'accent': const Color(0xFFFF4081),
        'filter': vivid(),
        'matrix': _vividMatrix,
        'icon': Icons.colorize,
      },
      {
        'name': 'Warm',
        'emoji': '☀️',
        'accent': const Color(0xFFFFA726),
        'filter': warm(),
        'matrix': _warmMatrix,
        'icon': Icons.whatshot,
      },
      {
        'name': 'Cool',
        'emoji': '❄️',
        'accent': const Color(0xFF29B6F6),
        'filter': cool(),
        'matrix': _coolMatrix,
        'icon': Icons.ac_unit,
      },
      {
        'name': 'Slumber',
        'emoji': '🌙',
        'accent': const Color(0xFFAB47BC),
        'filter': slumber(),
        'matrix': _slumberMatrix,
        'icon': Icons.bedtime_outlined,
      },
      {
        'name': 'Vintage',
        'emoji': '🎞️',
        'accent': const Color(0xFFD4A373),
        'filter': vintage(),
        'matrix': _vintageMatrix,
        'icon': Icons.camera_alt_outlined,
      },
      {
        'name': 'Sepia',
        'emoji': '🏜️',
        'accent': const Color(0xFFA1887F),
        'filter': sepia(),
        'matrix': _sepiaMatrix,
        'icon': Icons.filter_vintage_outlined,
      },
      {
        'name': 'Black & White',
        'emoji': '🖤',
        'accent': const Color(0xFFE2E8F0),
        'filter': blackAndWhite(),
        'matrix': _blackAndWhiteMatrix,
        'icon': Icons.contrast,
      },
      {
        'name': 'Dramatic',
        'emoji': '🎭',
        'accent': const Color(0xFFFF5252),
        'filter': dramatic(),
        'matrix': _dramaticMatrix,
        'icon': Icons.theater_comedy_outlined,
      },
    ];
  }

  /// Resolves the Snapchat-style emoji badge for any filter preset [name].
  static String getFilterEmoji(String? name) {
    if (isIdentityOrNoFilter(name)) return '✨';
    switch (name!.trim().toLowerCase()) {
      case 'clarendon':
        return '⚡';
      case 'vivid':
        return '🌈';
      case 'warm':
      case 'rise':
      case 'valencia':
        return '☀️';
      case 'cool':
      case 'hudson':
        return '❄️';
      case 'slumber':
        return '🌙';
      case 'vintage':
      case 'nashville':
      case 'amaro':
        return '🎞️';
      case 'sepia':
        return '🏜️';
      case 'black & white':
      case 'black and white':
      case 'b&w':
      case 'bw':
      case 'grayscale':
      case 'mono':
      case 'moon':
        return '🖤';
      case 'dramatic':
      case 'brannan':
        return '🎭';
      default:
        return '🎨';
    }
  }

  /// Resolves the highlight ring accent color for a filter preset [name].
  static Color getFilterAccentColor(String? name) {
    if (isIdentityOrNoFilter(name)) return const Color(0xFF00E5FF);
    switch (name!.trim().toLowerCase()) {
      case 'clarendon':
        return const Color(0xFF00E5FF);
      case 'vivid':
        return const Color(0xFFFF4081);
      case 'warm':
      case 'rise':
      case 'valencia':
        return const Color(0xFFFFA726);
      case 'cool':
      case 'hudson':
        return const Color(0xFF29B6F6);
      case 'slumber':
        return const Color(0xFFAB47BC);
      case 'vintage':
      case 'nashville':
      case 'amaro':
        return const Color(0xFFD4A373);
      case 'sepia':
        return const Color(0xFFA1887F);
      case 'black & white':
      case 'black and white':
      case 'b&w':
      case 'bw':
      case 'grayscale':
      case 'mono':
      case 'moon':
        return const Color(0xFFE2E8F0);
      case 'dramatic':
        return const Color(0xFFFF5252);
      default:
        return const Color(0xFF00E5FF);
    }
  }

  // ── Adjustment helpers (unchanged) ──

  static List<double> brightnessAdjust(double value) {
    if (value == 0) return _identityMatrix();
    final brightness = value * 100;
    return [
      1,
      0,
      0,
      0,
      brightness,
      0,
      1,
      0,
      0,
      brightness,
      0,
      0,
      1,
      0,
      brightness,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  static List<double> contrastAdjust(double value) {
    if (value == 0) return _identityMatrix();
    final factor = 1.0 + value;
    final offset = 128 * (1 - factor);
    return [
      factor,
      0,
      0,
      0,
      offset,
      0,
      factor,
      0,
      0,
      offset,
      0,
      0,
      factor,
      0,
      offset,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  static List<double> saturationAdjust(double value) {
    if (value == 0) return _identityMatrix();
    final s = value + 1.0;
    const lumR = 0.3086, lumG = 0.6094, lumB = 0.0820;
    return [
      lumR * (1 - s) + s,
      lumG * (1 - s),
      lumB * (1 - s),
      0,
      0,
      lumR * (1 - s),
      lumG * (1 - s) + s,
      lumB * (1 - s),
      0,
      0,
      lumR * (1 - s),
      lumG * (1 - s),
      lumB * (1 - s) + s,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  static List<double> identityMatrix() => [
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static List<double> _identityMatrix() => identityMatrix();

  /// Returns `true` when [name] represents the unfiltered original appearance.
  static bool isIdentityOrNoFilter(String? name) {
    if (name == null) return true;
    final lower = name.trim().toLowerCase();
    return lower.isEmpty ||
        lower == 'original' ||
        lower == 'normal' ||
        lower == 'none';
  }

  /// Returns `true` when [m] is null, invalid, or within [epsilon] of identity.
  static bool isIdentityMatrix(List<double>? m, {double epsilon = 1e-4}) {
    if (m == null || m.length != 20) return true;
    const identity = <double>[
      1, 0, 0, 0, 0,
      0, 1, 0, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 0, 1, 0,
    ];
    for (int i = 0; i < 20; i++) {
      if ((m[i] - identity[i]).abs() > epsilon) return false;
    }
    return true;
  }

  /// Resolves a preset [name] directly into a Flutter [ColorFilter], or `null`
  /// when unfiltered.
  static ColorFilter? getColorFilter(String? name) {
    final matrix = getFilterMatrix(name);
    return matrix != null ? ColorFilter.matrix(matrix) : null;
  }

  /// Composes tone adjustments (`brightness -> contrast -> saturation`) and an
  /// optional preset filter (`filterName` or `baseMatrix`) in the exact visual
  /// order used across preview and export, returning `null` if unmodified.
  static List<double>? composeMatrix({
    String? filterName,
    List<double>? baseMatrix,
    double brightness = 0.0,
    double contrast = 0.0,
    double saturation = 0.0,
  }) {
    final filterMatrix = baseMatrix ?? getFilterMatrix(filterName);
    final hasB = brightness != 0.0;
    final hasC = contrast != 0.0;
    final hasS = saturation != 0.0;
    final hasF = filterMatrix != null && !isIdentityMatrix(filterMatrix);

    if (!hasB && !hasC && !hasS && !hasF) return null;
    if (!hasB && !hasC && !hasS) return filterMatrix;

    List<double>? result;
    if (hasB) result = brightnessAdjust(brightness);
    if (hasC) {
      final cMat = contrastAdjust(contrast);
      result = result == null ? cMat : multiplyMatrices(cMat, result);
    }
    if (hasS) {
      final sMat = saturationAdjust(saturation);
      result = result == null ? sMat : multiplyMatrices(sMat, result);
    }
    if (hasF) {
      result = result == null
          ? filterMatrix
          : multiplyMatrices(filterMatrix, result);
    }
    return result;
  }

  static List<double>? getFilterMatrix(String? name) {
    if (isIdentityOrNoFilter(name)) {
      return null;
    }
    switch (name!.trim().toLowerCase()) {
      case 'clarendon':
        return _clarendonMatrix;
      case 'vivid':
        return _vividMatrix;
      case 'moon':
        return _moonMatrix;
      case 'slumber':
        return _slumberMatrix;
      case 'warm':
        return _warmMatrix;
      case 'cool':
        return _coolMatrix;
      case 'vintage':
        return _vintageMatrix;
      case 'sepia':
        return _sepiaMatrix;
      case 'black & white':
      case 'black and white':
      case 'b&w':
      case 'bw':
      case 'grayscale':
      case 'mono':
        return _blackAndWhiteMatrix;
      case 'gingham':
        return _ginghamMatrix;
      case 'lark':
        return _larkMatrix;
      case 'reyes':
        return _reyesMatrix;
      case 'juno':
        return _junoMatrix;
      case 'crema':
        return _cremaMatrix;
      case 'ludwig':
        return _ludwigMatrix;
      case 'aden':
        return _adenMatrix;
      case 'valencia':
        return _valenciaMatrix;
      case 'nashville':
        return _nashvilleMatrix;
      case 'sierra':
        return _sierraMatrix;
      case 'mayfair':
        return _mayfairMatrix;
      case 'hudson':
        return _hudsonMatrix;
      case 'rise':
        return _riseMatrix;
      case 'amaro':
        return _amaroMatrix;
      case 'brannan':
        return _brannanMatrix;
      case 'dramatic':
        return _dramaticMatrix;
      case 'faded':
        return _fadedMatrix;
      default:
        return null;
    }
  }

  static List<double> multiplyMatrices(List<double> a, List<double> b) {
    final result = List<double>.filled(20, 0.0);
    for (int row = 0; row < 4; row++) {
      for (int col = 0; col < 5; col++) {
        double sum = 0.0;
        for (int k = 0; k < 4; k++) {
          sum += a[row * 5 + k] * b[k * 5 + col];
        }
        if (col == 4) {
          sum += a[row * 5 + 4];
        }
        result[row * 5 + col] = sum;
      }
    }
    return result;
  }

  static ({
    Color? color,
    List<Color>? gradientColors,
    Alignment? begin,
    Alignment? end,
  })?
  getLiveOverlaySpec(String? filterName) {
    if (isIdentityOrNoFilter(filterName)) return null;

    switch (filterName!.trim().toLowerCase()) {
      case 'moon':
      case 'b&w':
      case 'bw':
      case 'grayscale':
      case 'mono':
      case 'black & white':
      case 'black and white':
        // Crisp monochrome comes purely from luminance matrix without opaque gray haze
        return null;

      case 'slumber':
        return (
          color: null,
          gradientColors: const [
            Color(0x2E673AB7), // Rich dusky violet
            Color(0x24FF9800), // Sunset amber
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );

      case 'sepia':
        return (
          color: const Color(0x22795548), // Subtle antique bronze glaze
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'cool':
      case 'hudson':
        return (
          color: const Color(0x2200BCD4), // Crisp cyan frost
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'warm':
      case 'rise':
      case 'valencia':
        return (
          color: const Color(0x22FFA000), // Warm golden sunlight
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'vintage':
      case 'nashville':
      case 'amaro':
        return (
          color: null,
          gradientColors: const [
            Color(0x26FFB74D), // Polaroid gold
            Color(0x1CBA68C8), // Magenta fade
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        );

      case 'clarendon':
      case 'vivid':
      case 'juno':
        return (
          color: null,
          gradientColors: const [
            Color(0x1C00E5FF), // Cyan pop
            Color(0x1CFF4081), // Vivid pink pop
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );

      case 'reyes':
      case 'crema':
      case 'aden':
        return (
          color: const Color(0x22FFCCBC), // Soft pastel peach
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'lark':
        return (
          color: null,
          gradientColors: const [
            Color(0x1A00E676),
            Color(0x1A00B0FF),
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        );

      case 'ludwig':
        return (
          color: const Color(0x1EFF5722), // Crimson warmth
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'sierra':
      case 'mayfair':
        return (
          color: const Color(0x1CFF80AB), // Soft rose blush
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'faded':
      case 'gingham':
        return (
          color: const Color(0x1CECEFF1), // Matte film fade
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'dramatic':
        return (
          color: const Color(0x1E000000), // Deep cinema contrast
          gradientColors: null,
          begin: null,
          end: null,
        );

      case 'brannan':
        return (
          color: null,
          gradientColors: const [
            Color(0x1C5D4037),
            Color(0x183949AB),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );

      default:
        return null;
    }
  }

  /// Paints the matching filter tint/gradient overlay onto an export [canvas]
  /// so captured photos match live camera/preview rendering identically.
  static void paintOverlayOnCanvas(
    Canvas canvas,
    Rect rect,
    String? filterName,
  ) {
    final spec = getLiveOverlaySpec(filterName);
    if (spec == null) return;

    final paint = Paint()..blendMode = BlendMode.srcOver;
    if (spec.color != null) {
      paint.color = spec.color!;
      canvas.drawRect(rect, paint);
    } else if (spec.gradientColors != null && spec.gradientColors!.length >= 2) {
      paint.shader = LinearGradient(
        begin: spec.begin ?? Alignment.topLeft,
        end: spec.end ?? Alignment.bottomRight,
        colors: spec.gradientColors!,
      ).createShader(rect);
      canvas.drawRect(rect, paint);
    }
  }

  // ── Unified Live Camera Filter Overlay Builder ──
  static Widget buildLiveFilterOverlay(String? filterName) {
    final spec = getLiveOverlaySpec(filterName);
    if (spec == null) return const SizedBox.shrink();

    if (spec.color != null) {
      return DecoratedBox(decoration: BoxDecoration(color: spec.color));
    }
    if (spec.gradientColors != null && spec.gradientColors!.length >= 2) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: spec.begin ?? Alignment.topLeft,
            end: spec.end ?? Alignment.bottomRight,
            colors: spec.gradientColors!,
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Snapchat-style circular filter lens card showing clean emoji lens art (no photo thumbnail).
class SnapchatFilterLensCard extends StatelessWidget {
  final String filterName;
  final String? emoji;
  final Color? accentColor;
  final bool isSelected;
  final Widget? previewChild;
  final VoidCallback onTap;
  final double size;
  final Color unselectedLabelColor;
  final Color? unselectedBorderColor;
  final bool showSelectedRingGlow;

  const SnapchatFilterLensCard({
    super.key,
    required this.filterName,
    this.emoji,
    this.accentColor,
    required this.isSelected,
    this.previewChild,
    required this.onTap,
    this.size = 62,
    this.unselectedLabelColor = Colors.white70,
    this.unselectedBorderColor,
    this.showSelectedRingGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedEmoji =
        (emoji != null && emoji!.trim().isNotEmpty)
            ? emoji!
            : ColorFilters.getFilterEmoji(filterName);
    final ringColor = accentColor ?? ColorFilters.getFilterAccentColor(filterName);
    final isOriginal = ColorFilters.isIdentityOrNoFilter(filterName);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeDiameter = isSelected ? size + 6 : size;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: size + 16,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: activeDiameter,
              height: activeDiameter,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? ringColor
                      : (unselectedBorderColor ??
                            (isDark
                                ? Colors.white.withValues(alpha: 0.42)
                                : Colors.black.withValues(alpha: 0.16))),
                  width: isSelected ? 2.8 : 1.5,
                ),
                boxShadow: isSelected && showSelectedRingGlow
                    ? [
                        BoxShadow(
                          color: ringColor.withValues(alpha: 0.48),
                          blurRadius: 12,
                          spreadRadius: 1.5,
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: ClipOval(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    previewChild ??
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isOriginal
                                  ? [
                                      Colors.white.withValues(
                                        alpha: isSelected ? 0.26 : 0.14,
                                      ),
                                      isDark
                                          ? const Color(0xCC0F172A)
                                          : const Color(0xE61E293B),
                                    ]
                                  : [
                                      ringColor.withValues(
                                        alpha: isSelected ? 0.44 : 0.24,
                                      ),
                                      const Color(0xDD0F172A),
                                    ],
                            ),
                          ),
                        ),
                    if (!isOriginal)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ColorFilters.buildLiveFilterOverlay(filterName),
                        ),
                      ),
                    // Top glass reflection highlight
                    Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        height: activeDiameter * 0.42,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha: 0.22),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Pure centered Snapchat-style lens emoji
                    Center(
                      child: AnimatedScale(
                        scale: isSelected ? 1.14 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        child: Text(
                          resolvedEmoji,
                          style: TextStyle(
                            fontSize: size * 0.44,
                            height: 1.05,
                          ),
                        ),
                      ),
                    ),
                    if (!isOriginal && isSelected)
                      Positioned(
                        bottom: 3,
                        right: 4,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: ringColor,
                            border: Border.all(color: Colors.white, width: 1),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              filterName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isSelected ? ringColor : unselectedLabelColor,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                fontSize: isSelected ? 11.5 : 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
