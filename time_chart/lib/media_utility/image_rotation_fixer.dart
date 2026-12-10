// ============================================================
// FILE: lib/media_utility/image_rotation_fixer.dart
// Centralized High-Speed Image Rotation & Compression Utility
// ============================================================

import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../widgets/logger.dart';
import 'color_filters.dart';

class _RgbaToJpegParams {
  final TransferableTypedData rgbaTransfer;
  final int width;
  final int height;
  final int maxDimension;
  final int quality;

  const _RgbaToJpegParams({
    required this.rgbaTransfer,
    required this.width,
    required this.height,
    required this.maxDimension,
    required this.quality,
  });
}

Uint8List _encodeRgbaToJpegIsolate(_RgbaToJpegParams params) {
  final rgbaBytes = params.rgbaTransfer.materialize().asUint8List();
  var image = img.Image.fromBytes(
    width: params.width,
    height: params.height,
    bytes: rgbaBytes.buffer,
    bytesOffset: rgbaBytes.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );

  final maxSide = image.width > image.height ? image.width : image.height;
  if (params.maxDimension > 0 && maxSide > params.maxDimension) {
    if (image.width >= image.height) {
      image = img.copyResize(
        image,
        width: params.maxDimension,
        interpolation: img.Interpolation.linear,
      );
    } else {
      image = img.copyResize(
        image,
        height: params.maxDimension,
        interpolation: img.Interpolation.linear,
      );
    }
  }

  return Uint8List.fromList(img.encodeJpg(image, quality: params.quality));
}

class _SingleIsolateParams {
  final Uint8List bytes;
  final int maxDimension;
  final int quality;
  final bool flipHorizontal;
  final bool skipIfUnrotated;
  final bool forceJpeg;

  const _SingleIsolateParams({
    required this.bytes,
    required this.maxDimension,
    required this.quality,
    required this.flipHorizontal,
    required this.skipIfUnrotated,
    required this.forceJpeg,
  });
}

/// Top-level single-isolate processor: decodes, downscales if needed, bakes
/// EXIF orientation, optionally flips horizontally, and encodes in ONE hop.
Uint8List? _processImageSingleIsolate(_SingleIsolateParams params) {
  try {
    final headerOrient = ImageRotationFixer.readJpegExifOrientationFromBytes(
      params.bytes,
    );
    final decoded = img.decodeImage(params.bytes);
    if (decoded == null) return null;

    final origW = decoded.width;
    final origH = decoded.height;
    // package:image 4.x decodeImage auto-applies JPEG EXIF orientation on decode
    // and clears imageIfd.orientation; bakeOrientation handles any leftover tag.
    var processed = img.bakeOrientation(decoded);
    final rotated =
        (headerOrient >= 2 && headerOrient <= 8) ||
        processed.width != origW ||
        processed.height != origH;

    final maxSide = processed.width > processed.height
        ? processed.width
        : processed.height;
    final needsResize =
        params.maxDimension > 0 && maxSide > params.maxDimension;

    if (params.skipIfUnrotated &&
        !rotated &&
        !params.flipHorizontal &&
        !needsResize) {
      return null;
    }

    if (needsResize) {
      if (processed.width >= processed.height) {
        processed = img.copyResize(
          processed,
          width: params.maxDimension,
          interpolation: img.Interpolation.linear,
        );
      } else {
        processed = img.copyResize(
          processed,
          height: params.maxDimension,
          interpolation: img.Interpolation.linear,
        );
      }
    }

    if (params.flipHorizontal) {
      processed = img.flipHorizontal(processed);
    }

    final isPng = !params.forceJpeg && _isPngBytes(params.bytes);
    if (isPng) {
      return Uint8List.fromList(img.encodePng(processed));
    }
    return Uint8List.fromList(
      img.encodeJpg(processed, quality: params.quality),
    );
  } catch (_) {
    return null;
  }
}

bool _isPngBytes(Uint8List bytes) {
  return bytes.length >= 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47;
}

class ImageRotationFixer {
  ImageRotationFixer._();

  static const int _fastSkipMaxBytes = 2 * 1024 * 1024;
  static const int _defaultMaxDimension = 1920;

  /// Parses the EXIF Orientation tag (0x0112) from the first <=64 KB of a JPEG
  /// without decoding pixel data (< 1 ms). Returns 1 if normal or unknown.
  static int readJpegExifOrientationFromBytes(Uint8List bytes) {
    if (bytes.length < 12) return 1;
    if (bytes[0] != 0xFF || bytes[1] != 0xD8) return 1; // Not JPEG

    int offset = 2;
    while (offset + 4 <= bytes.length) {
      if (bytes[offset] != 0xFF) break;
      final marker = bytes[offset + 1];
      // Start of Scan / EOI — stop before scanning entropy-coded data
      if (marker == 0xDA || marker == 0xD9) break;
      if (marker == 0x00 || (marker >= 0xD0 && marker <= 0xD7)) {
        offset += 2;
        continue;
      }

      final segmentLength = (bytes[offset + 2] << 8) | bytes[offset + 3];
      if (segmentLength < 2 || offset + 2 + segmentLength > bytes.length) {
        break;
      }

      // APP1 Exif marker: 0xE1 starting with "Exif\0\0"
      if (marker == 0xE1 &&
          segmentLength >= 16 &&
          bytes[offset + 4] == 0x45 && // E
          bytes[offset + 5] == 0x78 && // x
          bytes[offset + 6] == 0x69 && // i
          bytes[offset + 7] == 0x66 && // f
          bytes[offset + 8] == 0x00 &&
          bytes[offset + 9] == 0x00) {
        final tiffStart = offset + 10;
        if (tiffStart + 8 > bytes.length) break;

        final littleEndian =
            bytes[tiffStart] == 0x49 && bytes[tiffStart + 1] == 0x49;
        final bigEndian =
            bytes[tiffStart] == 0x4D && bytes[tiffStart + 1] == 0x4D;
        if (!littleEndian && !bigEndian) return 1;

        int readU16(int pos) => littleEndian
            ? (bytes[pos] | (bytes[pos + 1] << 8))
            : ((bytes[pos] << 8) | bytes[pos + 1]);
        int readU32(int pos) => littleEndian
            ? (bytes[pos] |
                  (bytes[pos + 1] << 8) |
                  (bytes[pos + 2] << 16) |
                  (bytes[pos + 3] << 24))
            : ((bytes[pos] << 24) |
                  (bytes[pos + 1] << 16) |
                  (bytes[pos + 2] << 8) |
                  bytes[pos + 3]);

        final ifdOffset = readU32(tiffStart + 4);
        final ifdStart = tiffStart + ifdOffset;
        if (ifdStart + 2 > bytes.length) return 1;

        final entryCount = readU16(ifdStart);
        for (int i = 0; i < entryCount; i++) {
          final entryPos = ifdStart + 2 + (i * 12);
          if (entryPos + 12 > bytes.length) break;
          final tag = readU16(entryPos);
          if (tag == 0x0112) {
            final orientation = readU16(entryPos + 8);
            if (orientation >= 1 && orientation <= 8) {
              return orientation;
            }
            return 1;
          }
        }
        return 1;
      }

      offset += 2 + segmentLength;
    }
    return 1;
  }

  /// Reads only the first 64 KB of [file] to check its EXIF orientation (< 1 ms).
  static Future<int> readJpegExifOrientation(File file) async {
    try {
      final raf = await file.open(mode: FileMode.read);
      try {
        final header = await raf.read(64 * 1024);
        return readJpegExifOrientationFromBytes(header);
      } finally {
        await raf.close();
      }
    } catch (_) {
      return 1;
    }
  }

  /// Fixes EXIF orientation and optionally caps oversized camera/gallery photos
  /// using native hardware codecs (~50-120 ms), skipping already-normal files in < 1 ms.
  static Future<File> fixRotation(
    File file, {
    bool deleteOriginal = false,
    int maxDimension = _defaultMaxDimension,
    int quality = 90,
  }) async {
    try {
      if (!await file.exists()) return file;
      final ext = path.extension(file.path).toLowerCase();
      final isJpg = ext == '.jpg' || ext == '.jpeg';
      final fileSize = await file.length();

      if (isJpg) {
        final orientation = await readJpegExifOrientation(file);
        if (orientation <= 1 && fileSize <= _fastSkipMaxBytes) {
          return file;
        }
      }

      final tempDir = await getTemporaryDirectory();
      final isPng = ext == '.png';
      final outExt = isPng ? '.png' : '.jpg';
      final outputPath = path.join(
        tempDir.path,
        'fixed_${DateTime.now().microsecondsSinceEpoch}$outExt',
      );

      File? outputFile;
      try {
        final nativeResult = await FlutterImageCompress.compressAndGetFile(
          file.absolute.path,
          outputPath,
          quality: quality,
          minWidth: maxDimension,
          minHeight: maxDimension,
          format: isPng ? CompressFormat.png : CompressFormat.jpeg,
          keepExif: false,
          autoCorrectionAngle: true,
        );
        if (nativeResult != null) {
          final candidate = File(nativeResult.path);
          if (await candidate.exists() && await candidate.length() > 0) {
            outputFile = candidate;
          }
        }
      } catch (_) {
        // Platform plugin unavailable (e.g. desktop / unit test) — fall through
      }

      if (outputFile == null) {
        final bytes = await file.readAsBytes();
        final fixedBytes = await compute(
          _processImageSingleIsolate,
          _SingleIsolateParams(
            bytes: bytes,
            maxDimension: maxDimension,
            quality: quality,
            flipHorizontal: false,
            skipIfUnrotated: true,
            forceJpeg: false,
          ),
        );
        if (fixedBytes == null) return file;
        outputFile = File(outputPath);
        await outputFile.writeAsBytes(fixedBytes);
      }

      if (deleteOriginal && outputFile.path != file.path) {
        try {
          await file.delete();
        } catch (e) {
          logW('Could not delete original file: $e');
        }
      }

      return outputFile;
    } catch (e) {
      logE('Error fixing rotation: $e');
      return file;
    }
  }

  /// Fixes orientation from raw encoded bytes in native hardware or a single isolate hop.
  /// Returns `null` when no rotation or resize is needed.
  static Future<Uint8List?> fixRotationFromBytes(
    Uint8List bytes, {
    int maxDimension = _defaultMaxDimension,
    int quality = 90,
  }) async {
    try {
      final isPng = _isPngBytes(bytes);
      if (!isPng) {
        final orientation = readJpegExifOrientationFromBytes(bytes);
        if (orientation <= 1 && bytes.length <= _fastSkipMaxBytes) {
          return null;
        }
      }

      try {
        final compressed = await FlutterImageCompress.compressWithList(
          bytes,
          minWidth: maxDimension,
          minHeight: maxDimension,
          quality: quality,
          format: isPng ? CompressFormat.png : CompressFormat.jpeg,
          keepExif: false,
          autoCorrectionAngle: true,
        );
        if (compressed.isNotEmpty) {
          return compressed;
        }
      } catch (_) {
        // Fallback for unit tests / unsupported platforms
      }

      return await compute(
        _processImageSingleIsolate,
        _SingleIsolateParams(
          bytes: bytes,
          maxDimension: maxDimension,
          quality: quality,
          flipHorizontal: false,
          skipIfUnrotated: true,
          forceJpeg: false,
        ),
      );
    } catch (e) {
      logE('Error processing image bytes: $e');
      return null;
    }
  }

  /// Fast header check (< 1 ms) without decoding pixel buffers.
  static Future<bool> needsRotationFix(File file) async {
    final orientation = await readJpegExifOrientation(file);
    return orientation >= 2 && orientation <= 8;
  }

  /// Fast camera capture orientation & optional horizontal flip for selfies.
  static Future<File> fixCameraImage(
    File file, {
    required bool isFrontCamera,
    bool deleteOriginal = false,
    int maxDimension = 1600,
    int quality = 88,
  }) async {
    try {
      final oriented = await fixRotation(
        file,
        deleteOriginal: false,
        maxDimension: maxDimension,
        quality: quality,
      );

      if (!isFrontCamera) {
        if (deleteOriginal && oriented.path != file.path) {
          try {
            await file.delete();
          } catch (e) {
            logW('Could not delete original: $e');
          }
        }
        return oriented;
      }

      // Oriented file is already compact (<= maxDimension); flip in one isolate hop
      final bytes = await oriented.readAsBytes();
      final flippedBytes = await compute(
        _processImageSingleIsolate,
        _SingleIsolateParams(
          bytes: bytes,
          maxDimension: maxDimension,
          quality: quality,
          flipHorizontal: true,
          skipIfUnrotated: false,
          forceJpeg: true,
        ),
      );
      if (flippedBytes == null) return oriented;

      final tempDir = await getTemporaryDirectory();
      final outputPath = path.join(
        tempDir.path,
        'camera_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      final fixedFile = File(outputPath);
      await fixedFile.writeAsBytes(flippedBytes);

      if (oriented.path != file.path) {
        try {
          await oriented.delete();
        } catch (_) {}
      }
      if (deleteOriginal) {
        try {
          await file.delete();
        } catch (e) {
          logW('Could not delete original: $e');
        }
      }

      return fixedFile;
    } catch (e) {
      logE('Error fixing camera image: $e');
      return file;
    }
  }

  /// Encodes raw RGBA pixels from [ui.ImageByteFormat.rawRgba] directly into
  /// a JPEG on a background isolate, skipping slow PNG zlib compression/decode.
  static Future<Uint8List> encodeRgbaToJpeg(
    Uint8List rgbaBytes, {
    required int width,
    required int height,
    int maxDimension = _defaultMaxDimension,
    int quality = 86,
  }) async {
    return compute(
      _encodeRgbaToJpegIsolate,
      _RgbaToJpegParams(
        rgbaTransfer: TransferableTypedData.fromList([rgbaBytes]),
        width: width,
        height: height,
        maxDimension: maxDimension,
        quality: quality,
      ),
    );
  }

  /// Encodes raw PNG/image bytes to a compact JPEG natively (~40-80 ms) with
  /// single-isolate fallback, avoiding giant 15-25 MB PNG editor exports.
  static Future<Uint8List> encodeFastJpeg(
    Uint8List encodedBytes, {
    int maxDimension = _defaultMaxDimension,
    int quality = 90,
  }) async {
    try {
      final nativeJpg = await FlutterImageCompress.compressWithList(
        encodedBytes,
        minWidth: maxDimension,
        minHeight: maxDimension,
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: false,
        autoCorrectionAngle: false,
      );
      if (nativeJpg.isNotEmpty) return nativeJpg;
    } catch (_) {}

    final isolateJpg = await compute(
      _processImageSingleIsolate,
      _SingleIsolateParams(
        bytes: encodedBytes,
        maxDimension: maxDimension,
        quality: quality,
        flipHorizontal: false,
        skipIfUnrotated: false,
        forceJpeg: true,
      ),
    );
    return isolateJpg ?? encodedBytes;
  }

  /// Fast single-pass GPU image bake (EXIF check -> single codec decode at target size ->
  /// optional crop, mirror flip, ColorFilter matrix, overlay tint, & extras -> fast isolate JPEG).
  /// Eliminates intermediate disk compression rounds so filtered capture/studio exports finish quickly.
  static Future<File?> bakeFilteredImageFile(
    File sourceFile, {
    List<double>? matrix,
    ColorFilter? fallbackFilter,
    String? filterName,
    bool mirrorHorizontally = false,
    double? targetAspectRatio,
    int maxDimension = 1440,
    int quality = 85,
    String filePrefix = 'baked',
    void Function(Canvas canvas, Size outputSize)? drawExtras,
  }) async {
    try {
      var workingBytes = await sourceFile.readAsBytes();
      final exifOrient = readJpegExifOrientationFromBytes(workingBytes);
      if (exifOrient >= 2) {
        try {
          final corrected = await FlutterImageCompress.compressWithList(
            workingBytes,
            minWidth: maxDimension,
            minHeight: maxDimension,
            quality: 92,
            format: CompressFormat.jpeg,
            keepExif: false,
            autoCorrectionAngle: true,
          );
          if (corrected.isNotEmpty) {
            workingBytes = corrected;
          }
        } catch (_) {}
      }

      int? decodeTargetWidth;
      int? decodeTargetHeight;
      final buffer = await ui.ImmutableBuffer.fromUint8List(workingBytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          if (maxDimension > 0) {
            if (descriptor.width >= descriptor.height &&
                descriptor.width > maxDimension) {
              decodeTargetWidth = maxDimension;
            } else if (descriptor.height > descriptor.width &&
                descriptor.height > maxDimension) {
              decodeTargetHeight = maxDimension;
            }
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }

      final codec = await ui.instantiateImageCodec(
        workingBytes,
        targetWidth: decodeTargetWidth,
        targetHeight: decodeTargetHeight,
      );
      final frame = await codec.getNextFrame();
      final rawImage = frame.image;

      Rect srcRect;
      int outWidth = rawImage.width;
      int outHeight = rawImage.height;

      if (targetAspectRatio != null && targetAspectRatio > 0) {
        final imgRatio = rawImage.width / rawImage.height;
        if (imgRatio > targetAspectRatio) {
          final cropWidth = rawImage.height * targetAspectRatio;
          final left = (rawImage.width - cropWidth) / 2;
          srcRect = Rect.fromLTWH(
            left,
            0,
            cropWidth,
            rawImage.height.toDouble(),
          );
          outWidth = cropWidth.round().clamp(1, rawImage.width);
          outHeight = rawImage.height;
        } else {
          final cropHeight = rawImage.width / targetAspectRatio;
          final top = (rawImage.height - cropHeight) / 2;
          srcRect = Rect.fromLTWH(
            0,
            top,
            rawImage.width.toDouble(),
            cropHeight,
          );
          outWidth = rawImage.width;
          outHeight = cropHeight.round().clamp(1, rawImage.height);
        }
      } else {
        srcRect = Rect.fromLTWH(
          0,
          0,
          rawImage.width.toDouble(),
          rawImage.height.toDouble(),
        );
      }

      if (maxDimension > 0 &&
          (outWidth > maxDimension || outHeight > maxDimension)) {
        if (outWidth >= outHeight) {
          outHeight = (outHeight * maxDimension / outWidth).round().clamp(
            1,
            maxDimension,
          );
          outWidth = maxDimension;
        } else {
          outWidth = (outWidth * maxDimension / outHeight).round().clamp(
            1,
            maxDimension,
          );
          outHeight = maxDimension;
        }
      }

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final dstRect = Rect.fromLTWH(
        0,
        0,
        outWidth.toDouble(),
        outHeight.toDouble(),
      );

      final paint = Paint()..filterQuality = FilterQuality.medium;
      final hasMatrix =
          matrix != null &&
          matrix.length == 20 &&
          !ColorFilters.isIdentityMatrix(matrix);
      if (hasMatrix) {
        paint.colorFilter = ColorFilter.matrix(matrix);
      } else if (fallbackFilter != null) {
        paint.colorFilter = fallbackFilter;
      }

      if (mirrorHorizontally) {
        canvas.save();
        canvas.translate(outWidth.toDouble(), 0);
        canvas.scale(-1.0, 1.0);
        canvas.drawImageRect(rawImage, srcRect, dstRect, paint);
        canvas.restore();
      } else {
        canvas.drawImageRect(rawImage, srcRect, dstRect, paint);
      }
      rawImage.dispose();

      if (filterName != null &&
          !ColorFilters.isIdentityOrNoFilter(filterName)) {
        ColorFilters.paintOverlayOnCanvas(canvas, dstRect, filterName);
      }

      drawExtras?.call(canvas, Size(outWidth.toDouble(), outHeight.toDouble()));

      final picture = recorder.endRecording();
      final rendered = await picture.toImage(outWidth, outHeight);
      final rgbaData = await rendered.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      rendered.dispose();
      if (rgbaData == null) return null;

      final jpgBytes = await encodeRgbaToJpeg(
        rgbaData.buffer.asUint8List(),
        width: outWidth,
        height: outHeight,
        maxDimension: maxDimension,
        quality: quality,
      );

      final tempDir = await getTemporaryDirectory();
      final outFile = File(
        '${tempDir.path}/${filePrefix}_${DateTime.now().microsecondsSinceEpoch}.jpg',
      );
      await outFile.writeAsBytes(jpgBytes);
      return outFile;
    } catch (e) {
      logW('Fast GPU image bake skipped ($filePrefix): $e');
      return null;
    }
  }

  static Future<List<File>> fixMultipleFiles(
    List<File> files, {
    bool deleteOriginals = false,
    void Function(int current, int total)? onProgress,
  }) async {
    int completed = 0;
    return Future.wait(
      files.map((file) async {
        try {
          return await fixRotation(file, deleteOriginal: deleteOriginals);
        } catch (e) {
          logE('Error fixing file: $e');
          return file;
        } finally {
          completed++;
          onProgress?.call(completed, files.length);
        }
      }),
    );
  }

  static double getRotationAngle(int orientation) {
    switch (orientation) {
      case 1:
        return 0;
      case 3:
        return 180;
      case 6:
        return 90;
      case 8:
        return 270;
      default:
        return 0;
    }
  }

  static bool needsHorizontalFlip(int orientation) {
    return orientation == 2 ||
        orientation == 4 ||
        orientation == 5 ||
        orientation == 7;
  }
}

extension FileRotationExtension on File {
  Future<File> fixRotation({bool deleteOriginal = false}) {
    return ImageRotationFixer.fixRotation(this, deleteOriginal: deleteOriginal);
  }

  Future<bool> needsRotationFix() {
    return ImageRotationFixer.needsRotationFix(this);
  }
}
