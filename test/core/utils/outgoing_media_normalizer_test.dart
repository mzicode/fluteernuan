import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:customer/core/utils/outgoing_media_format.dart';
import 'package:customer/core/utils/outgoing_media_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps JPEG bytes and treats JFIF as JPEG', () async {
    var ran = false;
    final normalizer = OutgoingMediaNormalizer(
      ffmpegPath: () => 'ffmpeg',
      run: (_, __) async {
        ran = true;
        return const FfmpegRunResult(exitCode: 0);
      },
    );
    final jpeg = Uint8List.fromList(<int>[0xff, 0xd8, 0xff, 0x00]);
    final normalized = await normalizer.normalizeImageBytes(
      jpeg,
      extension: 'png',
      convertCameraOriginals: true,
      windowsConverterRequired: true,
    );

    expect(ran, isFalse);
    expect(normalized.extension, 'jpg');
    expect(normalized.mimeType, 'image/jpeg');
    expect(normalized.bytes, jpeg);

    final jfif = planOutgoingImage(
      extension: 'jfif',
      convertCameraOriginals: true,
    );
    expect(jfif.convertToJpeg, isFalse);
    expect(jfif.extension, 'jpg');
  });

  test('converts BMP with ffmpeg and fails closed when it is missing', () async {
    final temp = await Directory.systemTemp.createTemp('nuanlin-media-test');
    addTearDown(() => temp.delete(recursive: true));
    final calls = <List<String>>[];
    final normalizer = OutgoingMediaNormalizer(
      ffmpegPath: () => 'ffmpeg',
      tempDirectory: temp,
      run: (_, arguments) async {
        calls.add(arguments);
        await File(arguments.last).writeAsBytes(<int>[0xff, 0xd8, 0xff]);
        return const FfmpegRunResult(exitCode: 0);
      },
    );
    final bmp = Uint8List.fromList(<int>[0x42, 0x4d, 0x00, 0x00]);
    final normalized = await normalizer.normalizeImageBytes(
      bmp,
      extension: 'png',
      convertCameraOriginals: true,
      windowsConverterRequired: true,
    );

    expect(normalized.extension, 'jpg');
    expect(normalized.mimeType, 'image/jpeg');
    expect(calls.single.first, '-nostdin');
    expect(calls.single.last.endsWith('.jpg'), isTrue);

    final missing = OutgoingMediaNormalizer(
      ffmpegPath: () => null,
      tempDirectory: temp,
    );
    expect(
      () => missing.normalizeImageBytes(
        bmp,
        extension: 'bmp',
        convertCameraOriginals: true,
        windowsConverterRequired: true,
      ),
      throwsA(
        isA<OutgoingMediaConversionException>().having(
          (error) => error.converterMissing,
          'converterMissing',
          isTrue,
        ),
      ),
    );
  });

  test('keeps HEIC when the converter is absent', () async {
    final heic = Uint8List(12);
    heic.setRange(4, 8, 'ftyp'.codeUnits);
    heic.setRange(8, 12, 'heic'.codeUnits);
    final normalized = await OutgoingMediaNormalizer(
      ffmpegPath: () => null,
    ).normalizeImageBytes(
      heic,
      extension: 'heic',
      convertCameraOriginals: true,
      windowsConverterRequired: true,
    );

    expect(normalized.extension, 'heic');
    expect(normalized.mimeType, 'image/heic');
    expect(normalized.bytes, heic);
  });

  test('remuxes H.264 MKV and re-encodes WMV', () async {
    final temp = await Directory.systemTemp.createTemp('nuanlin-video-test');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/clip.mkv');
    await source.writeAsBytes(<int>[0, 1, 2, 3]);

    final h264Calls = <List<String>>[];
    final remuxed = await OutgoingMediaNormalizer(
      ffmpegPath: () => 'ffmpeg',
      ffprobePath: () => 'ffprobe',
      tempDirectory: temp,
      run: (executable, arguments) async {
        h264Calls.add(<String>[executable, ...arguments]);
        if (executable == 'ffprobe') {
          return const FfmpegRunResult(exitCode: 0, stdout: 'h264\n');
        }
        await File(arguments.last).writeAsBytes(<int>[9, 9, 9]);
        return const FfmpegRunResult(exitCode: 0);
      },
    ).normalizeVideoPath(source.path, windowsConverterRequired: true);

    expect(remuxed.endsWith('.mp4'), isTrue);
    expect(
      h264Calls.any((call) => call.contains('copy')),
      isTrue,
    );
    expect(
      h264Calls.any((call) => call.contains('h264_mf')),
      isFalse,
    );

    final wmv = File('${temp.path}/clip.wmv');
    await wmv.writeAsBytes(<int>[4, 5, 6]);
    final wmvCalls = <List<String>>[];
    await OutgoingMediaNormalizer(
      ffmpegPath: () => 'ffmpeg',
      ffprobePath: () => 'ffprobe',
      tempDirectory: temp,
      run: (executable, arguments) async {
        wmvCalls.add(arguments);
        if (executable == 'ffprobe') {
          return const FfmpegRunResult(exitCode: 0, stdout: 'wmv3\n');
        }
        await File(arguments.last).writeAsBytes(<int>[8, 8, 8]);
        return const FfmpegRunResult(exitCode: 0);
      },
    ).normalizeVideoPath(wmv.path, windowsConverterRequired: true);

    expect(wmvCalls.any((call) => call.contains('h264_mf')), isTrue);
    expect(wmvCalls.any((call) => call.contains('copy')), isFalse);
  });

  test('leaves supported video paths unchanged', () async {
    var ran = false;
    final output = await OutgoingMediaNormalizer(
      ffmpegPath: () => 'ffmpeg',
      run: (_, __) async {
        ran = true;
        return const FfmpegRunResult(exitCode: 0);
      },
    ).normalizeVideoPath(
      r'C:\videos\clip.mp4',
      windowsConverterRequired: true,
    );

    expect(ran, isFalse);
    expect(output, r'C:\videos\clip.mp4');
    expect(OutgoingMediaFormat.isConvertibleVideoExtension('mkv'), isTrue);
    expect(OutgoingMediaFormat.isDirectVideoExtension('mp4'), isTrue);
  });

  test('a hung image conversion fails instead of waiting forever', () async {
    final temp = await Directory.systemTemp.createTemp('nuanlin-hang-test');
    addTearDown(() => temp.delete(recursive: true));
    final source = File('${temp.path}/shot.bmp');
    await source.writeAsBytes(<int>[0x42, 0x4d, 0x00, 0x00]);
    final normalizer = OutgoingMediaNormalizer(
      ffmpegPath: () => 'ffmpeg',
      tempDirectory: temp,
      imageTimeout: const Duration(milliseconds: 40),
      run: (_, __) => Completer<FfmpegRunResult>().future,
    );

    expect(
      normalizer.normalizeImagePath(
        source.path,
        convertCameraOriginals: true,
        windowsConverterRequired: true,
      ),
      throwsA(
        isA<OutgoingMediaConversionException>().having(
          (error) => error.converterMissing,
          'converterMissing',
          isFalse,
        ),
      ),
    );
  });
}
