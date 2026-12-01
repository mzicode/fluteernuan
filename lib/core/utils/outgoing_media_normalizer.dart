// 文件用途：把 Windows 上选中的非常规图片和视频转成聊天双方都能打开的 JPEG / MP4。
// 核心逻辑：JPEG、PNG、GIF、WebP 和已支持的视频原样上传；BMP、剪贴板位图、HEIC 转 JPEG，MKV/WMV 等转 H.264 MP4。
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:universal_io/io.dart';

import 'image_file_format.dart';
import 'outgoing_media_format.dart';

class OutgoingMediaConversionException implements Exception {
  const OutgoingMediaConversionException.missing()
      : converterMissing = true,
        detail = '';

  const OutgoingMediaConversionException.failed(this.detail)
      : converterMissing = false;

  final bool converterMissing;
  final String detail;

  @override
  String toString() {
    if (converterMissing) return 'OutgoingMediaConversionException.missing';
    return 'OutgoingMediaConversionException.failed: $detail';
  }
}

class FfmpegRunResult {
  const FfmpegRunResult({
    required this.exitCode,
    this.stdout = '',
    this.stderr = '',
  });

  final int exitCode;
  final String stdout;
  final String stderr;
}

class NormalizedOutgoingImage {
  const NormalizedOutgoingImage({
    required this.bytes,
    required this.extension,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String extension;
  final String mimeType;
}

typedef FfmpegCommandRunner = Future<FfmpegRunResult> Function(
  String executable,
  List<String> arguments,
);

class OutgoingMediaNormalizer {
  OutgoingMediaNormalizer({
    String? Function()? ffmpegPath,
    String? Function()? ffprobePath,
    this.run,
    this.tempDirectory,
    this.imageTimeout = const Duration(seconds: 20),
    this.videoTimeout = const Duration(seconds: 90),
  })  : _ffmpegPath = ffmpegPath,
        _ffprobePath = ffprobePath;

  final String? Function()? _ffmpegPath;
  final String? Function()? _ffprobePath;
  final FfmpegCommandRunner? run;
  final Directory? tempDirectory;
  final Duration imageTimeout;
  final Duration videoTimeout;
  static int _tempSequence = 0;

  Future<NormalizedOutgoingImage> normalizeImageBytes(
    Uint8List bytes, {
    String extension = '',
    required bool convertCameraOriginals,
    required bool windowsConverterRequired,
  }) async {
    final plan = planOutgoingImage(
      bytes: bytes,
      extension: extension,
      convertCameraOriginals: convertCameraOriginals,
    );
    if (!plan.convertToJpeg || kIsWeb) {
      return NormalizedOutgoingImage(
        bytes: bytes,
        extension: plan.convertToJpeg
            ? (OutgoingMediaFormat.cleanExtension(extension).isEmpty
                ? 'png'
                : OutgoingMediaFormat.cleanExtension(extension))
            : plan.extension,
        mimeType: plan.convertToJpeg
            ? _mimeForHint(extension)
            : plan.mimeType,
      );
    }

    final ffmpeg = _resolveFfmpeg();
    if (ffmpeg == null) {
      if (windowsConverterRequired && plan.requiresConverter) {
        throw const OutgoingMediaConversionException.missing();
      }
      return NormalizedOutgoingImage(
        bytes: bytes,
        extension: plan.fallbackExtension,
        mimeType: plan.fallbackMimeType,
      );
    }

    final sourceExt = _sourceExtension(bytes, extension);
    final input = _tempFile('img-src', sourceExt);
    final output = _tempFile('img', 'jpg');
    try {
      await input.writeAsBytes(bytes, flush: true);
      await _convertImageFile(
        ffmpeg: ffmpeg,
        inputPath: input.path,
        outputPath: output.path,
        timeout: imageTimeout,
      );
      final converted = await output.readAsBytes();
      if (converted.isEmpty) {
        throw const OutgoingMediaConversionException.failed('empty jpeg');
      }
      return NormalizedOutgoingImage(
        bytes: converted,
        extension: 'jpg',
        mimeType: 'image/jpeg',
      );
    } finally {
      await _deleteQuietly(input);
      await _deleteQuietly(output);
    }
  }

  Future<String> normalizeImagePath(
    String sourcePath, {
    required bool convertCameraOriginals,
    required bool windowsConverterRequired,
  }) async {
    if (kIsWeb) return sourcePath;
    final file = File(sourcePath);
    if (!await file.exists()) return sourcePath;
    final header = await _readHeader(file);
    final currentExt = _extensionOfPath(sourcePath);
    final plan = planOutgoingImage(
      bytes: header,
      extension: currentExt,
      convertCameraOriginals: convertCameraOriginals,
    );
    if (!plan.convertToJpeg) {
      if (_sameImageExtension(currentExt, plan.extension)) return sourcePath;
      if (const {'jpg', 'png', 'gif', 'webp'}.contains(plan.extension)) {
        return _copyWithExtension(sourcePath, plan.extension);
      }
      return sourcePath;
    }

    final ffmpeg = _resolveFfmpeg();
    if (ffmpeg == null) {
      if (windowsConverterRequired && plan.requiresConverter) {
        throw const OutgoingMediaConversionException.missing();
      }
      return sourcePath;
    }

    final output = _tempFile('img', 'jpg');
    await _convertImageFile(
      ffmpeg: ffmpeg,
      inputPath: sourcePath,
      outputPath: output.path,
      timeout: imageTimeout,
    );
    return output.path;
  }

  Future<String> normalizeVideoPath(
    String sourcePath, {
    required bool windowsConverterRequired,
  }) async {
    if (kIsWeb) return sourcePath;
    final ext = _extensionOfPath(sourcePath);
    if (!OutgoingMediaFormat.isConvertibleVideoExtension(ext)) {
      return sourcePath;
    }
    final ffmpeg = _resolveFfmpeg();
    if (ffmpeg == null) {
      if (windowsConverterRequired) {
        throw const OutgoingMediaConversionException.missing();
      }
      return sourcePath;
    }

    final output = _tempFile('video', 'mp4');
    final codec = await _videoCodec(ffmpeg, sourcePath);
    if (codec == 'h264' || codec == 'hevc' || codec == 'h265') {
      final remux = await _run(ffmpeg, videoTimeout, [
        '-hide_banner',
        '-loglevel',
        'error',
        '-y',
        '-i',
        sourcePath,
        '-map',
        '0:v:0',
        '-map',
        '0:a:0?',
        '-c:v',
        'copy',
        '-c:a',
        'aac',
        '-b:a',
        '160k',
        '-movflags',
        '+faststart',
        output.path,
      ]);
      if (await _usableOutput(remux, output)) return output.path;
      await _deleteQuietly(output);
    }

    final encoded = await _run(ffmpeg, videoTimeout, [
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-i',
      sourcePath,
      '-map',
      '0:v:0',
      '-map',
      '0:a:0?',
      '-c:v',
      'h264_mf',
      '-rate_control',
      'quality',
      '-quality',
      '67',
      '-c:a',
      'aac',
      '-b:a',
      '160k',
      '-movflags',
      '+faststart',
      output.path,
    ]);
    if (await _usableOutput(encoded, output)) return output.path;
    await _deleteQuietly(output);

    final fallback = await _run(ffmpeg, videoTimeout, [
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-i',
      sourcePath,
      '-map',
      '0:v:0',
      '-map',
      '0:a:0?',
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '23',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-b:a',
      '160k',
      '-movflags',
      '+faststart',
      output.path,
    ]);
    if (await _usableOutput(fallback, output)) return output.path;
    throw OutgoingMediaConversionException.failed(fallback.stderr);
  }

  Future<void> _convertImageFile({
    required String ffmpeg,
    required String inputPath,
    required String outputPath,
    required Duration timeout,
  }) async {
    final result = await _run(ffmpeg, timeout, [
      '-hide_banner',
      '-loglevel',
      'error',
      '-y',
      '-i',
      inputPath,
      '-frames:v',
      '1',
      outputPath,
    ]);
    final output = File(outputPath);
    if (result.exitCode != 0 ||
        !await output.exists() ||
        await output.length() <= 0) {
      throw OutgoingMediaConversionException.failed(result.stderr);
    }
  }

  Future<String?> _videoCodec(String ffmpeg, String sourcePath) async {
    final probe = _resolveFfprobe(ffmpeg);
    if (probe == null) return null;
    final result = await _run(probe, imageTimeout, [
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-show_entries',
      'stream=codec_name',
      '-of',
      'default=nw=1:nk=1',
      sourcePath,
    ]);
    if (result.exitCode != 0) return null;
    final codec = result.stdout.trim().toLowerCase();
    return codec.isEmpty ? null : codec;
  }

  Future<FfmpegRunResult> _run(
    String executable,
    Duration timeout,
    List<String> arguments,
  ) async {
    final args = arguments.contains('-nostdin')
        ? arguments
        : <String>['-nostdin', ...arguments];
    final runner = run;
    try {
      if (runner != null) {
        return await runner(executable, args).timeout(timeout);
      }
      final result = await _defaultRun(executable, args, timeout: timeout);
      if (result.exitCode == -1 && result.stderr == 'timed out') {
        throw const OutgoingMediaConversionException.failed('timed out');
      }
      return result;
    } on TimeoutException {
      throw const OutgoingMediaConversionException.failed('timed out');
    }
  }

  String? _resolveFfmpeg() {
    final override = _ffmpegPath;
    if (override != null) return override();
    return bundledFfmpegPath();
  }

  String? _resolveFfprobe(String ffmpeg) {
    final override = _ffprobePath;
    if (override != null) return override();
    if (kIsWeb) return null;
    final siblingName = Platform.isWindows ? 'ffprobe.exe' : 'ffprobe';
    final sibling = File(
      '${File(ffmpeg).parent.path}${Platform.pathSeparator}$siblingName',
    );
    if (sibling.existsSync()) return sibling.path;
    return null;
  }

  File _tempFile(String prefix, String extension) {
    final directory = tempDirectory ?? Directory.systemTemp;
    final sequence = _tempSequence++;
    return File(
      '${directory.path}${Platform.pathSeparator}'
      'nuanlin-$prefix-${DateTime.now().microsecondsSinceEpoch}-$sequence.$extension',
    );
  }

  Future<String> _copyWithExtension(String sourcePath, String extension) async {
    final target = _tempFile('alias', extension);
    await File(sourcePath).copy(target.path);
    return target.path;
  }
}

String? bundledFfmpegPath() {
  if (kIsWeb) return null;
  if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
    return null;
  }
  final executable = File(Platform.resolvedExecutable);
  final name = Platform.isWindows ? 'ffmpeg.exe' : 'ffmpeg';
  final candidate = File(
    '${executable.parent.path}${Platform.pathSeparator}$name',
  );
  if (candidate.existsSync()) return candidate.path;
  return null;
}

Future<FfmpegRunResult> _defaultRun(
  String executable,
  List<String> arguments, {
  required Duration timeout,
}) async {
  final process = await Process.start(executable, arguments);
  final stdoutBuffer = StringBuffer();
  final stderrBuffer = StringBuffer();
  final stdoutDone =
      process.stdout.transform(utf8.decoder).forEach(stdoutBuffer.write);
  final stderrDone =
      process.stderr.transform(utf8.decoder).forEach(stderrBuffer.write);
  try {
    final exitCode = await process.exitCode.timeout(timeout);
    await stdoutDone;
    await stderrDone;
    return FfmpegRunResult(
      exitCode: exitCode,
      stdout: stdoutBuffer.toString(),
      stderr: stderrBuffer.toString(),
    );
  } on TimeoutException {
    process.kill();
    return const FfmpegRunResult(exitCode: -1, stderr: 'timed out');
  }
}

Future<Uint8List> _readHeader(File file) async {
  final handle = await file.open();
  try {
    return await handle.read(64);
  } finally {
    await handle.close();
  }
}

Future<bool> _usableOutput(FfmpegRunResult result, File output) async {
  return result.exitCode == 0 &&
      await output.exists() &&
      await output.length() > 0;
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {}
}

String _extensionOfPath(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

bool _sameImageExtension(String current, String wanted) {
  if (current == wanted) return true;
  return wanted == 'jpg' && (current == 'jpg' || current == 'jpeg');
}

String _sourceExtension(Uint8List bytes, String hinted) {
  return imageSignatureExtension(bytes) ??
      (OutgoingMediaFormat.cleanExtension(hinted).isEmpty
          ? 'img'
          : OutgoingMediaFormat.cleanExtension(hinted));
}

String _mimeForHint(String extension) {
  switch (OutgoingMediaFormat.cleanExtension(extension)) {
    case 'jpg':
    case 'jpeg':
    case 'jfif':
      return 'image/jpeg';
    case 'gif':
      return 'image/gif';
    case 'webp':
      return 'image/webp';
    case 'heic':
      return 'image/heic';
    case 'heif':
      return 'image/heif';
    case 'avif':
      return 'image/avif';
    default:
      return 'image/png';
  }
}
