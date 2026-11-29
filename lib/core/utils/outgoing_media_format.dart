// 文件用途：判断即将发送的图片和视频应该原样上传，还是先转成通用格式。
// 核心逻辑：以文件头为准识别图片；Windows 常见但不在原上传白名单里的视频单独标记为需要转码。
import 'dart:typed_data';

import 'image_file_format.dart';

class OutgoingImagePlan {
  const OutgoingImagePlan({
    required this.extension,
    required this.mimeType,
    required this.convertToJpeg,
    required this.requiresConverter,
    required this.fallbackExtension,
    required this.fallbackMimeType,
  });

  final String extension;
  final String mimeType;
  final bool convertToJpeg;

  /// BMP/TIFF 没有可用的原样上传类型，转换组件缺失时必须失败。
  /// HEIC/AVIF 原本就能按原格式上传，转换组件缺失时保留原文件。
  final bool requiresConverter;
  final String fallbackExtension;
  final String fallbackMimeType;

  const OutgoingImagePlan.keep({
    required String extension,
    required String mimeType,
  }) : this(
          extension: extension,
          mimeType: mimeType,
          convertToJpeg: false,
          requiresConverter: false,
          fallbackExtension: extension,
          fallbackMimeType: mimeType,
        );
}

class OutgoingMediaFormat {
  OutgoingMediaFormat._();

  static const Set<String> directVideoExtensions = {
    'mp4',
    'm4v',
    'mov',
    'avi',
    'webm',
  };

  static const Set<String> convertibleVideoExtensions = {
    'mkv',
    'mk3d',
    'wmv',
    'asf',
    'flv',
    'f4v',
    'mpeg',
    'mpg',
    'mpe',
    'ts',
    'm2ts',
    'mts',
    'vob',
    '3gp',
    '3gpp',
    '3g2',
  };

  static const Set<String> convertibleImageExtensions = {
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
    'avif',
  };

  static const List<String> directPickerExtensions = [
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
    'heic',
    'heif',
    'mp4',
    'm4v',
    'mov',
    'avi',
    'webm',
  ];

  static const List<String> windowsPickerExtensions = [
    'jpg',
    'jpeg',
    'jfif',
    'png',
    'gif',
    'webp',
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
    'avif',
    'mp4',
    'm4v',
    'mov',
    'avi',
    'webm',
    'mkv',
    'wmv',
    'asf',
    'flv',
    'mpeg',
    'mpg',
    '3gp',
    'ts',
    'm2ts',
  ];

  static bool isDirectVideoExtension(String extension) {
    return directVideoExtensions.contains(_clean(extension));
  }

  static bool isConvertibleVideoExtension(String extension) {
    return convertibleVideoExtensions.contains(_clean(extension));
  }

  static bool isConvertibleImageExtension(String extension) {
    return convertibleImageExtensions.contains(_clean(extension));
  }

  static String cleanExtension(String extension) => _clean(extension);
}

OutgoingImagePlan planOutgoingImage({
  Uint8List? bytes,
  String extension = '',
  required bool convertCameraOriginals,
}) {
  final hinted = OutgoingMediaFormat.cleanExtension(extension);
  final signature =
      bytes == null || bytes.isEmpty ? null : imageSignatureExtension(bytes);
  final resolved = signature ?? hinted;

  switch (resolved) {
    case 'jpg':
    case 'jpeg':
    case 'jfif':
      return const OutgoingImagePlan.keep(
        extension: 'jpg',
        mimeType: 'image/jpeg',
      );
    case 'png':
      return const OutgoingImagePlan.keep(
        extension: 'png',
        mimeType: 'image/png',
      );
    case 'gif':
      return const OutgoingImagePlan.keep(
        extension: 'gif',
        mimeType: 'image/gif',
      );
    case 'webp':
      return const OutgoingImagePlan.keep(
        extension: 'webp',
        mimeType: 'image/webp',
      );
    case 'bmp':
    case 'tif':
    case 'tiff':
      return OutgoingImagePlan(
        extension: 'jpg',
        mimeType: 'image/jpeg',
        convertToJpeg: true,
        requiresConverter: true,
        fallbackExtension: resolved == 'tiff' || resolved == 'tif'
            ? 'tiff'
            : 'bmp',
        fallbackMimeType: 'application/octet-stream',
      );
    case 'heic':
    case 'heif':
      if (convertCameraOriginals) {
        return OutgoingImagePlan(
          extension: 'jpg',
          mimeType: 'image/jpeg',
          convertToJpeg: true,
          requiresConverter: false,
          fallbackExtension: resolved,
          fallbackMimeType:
              resolved == 'heif' ? 'image/heif' : 'image/heic',
        );
      }
      return OutgoingImagePlan.keep(
        extension: resolved,
        mimeType: resolved == 'heif' ? 'image/heif' : 'image/heic',
      );
    case 'avif':
      if (convertCameraOriginals) {
        return const OutgoingImagePlan(
          extension: 'jpg',
          mimeType: 'image/jpeg',
          convertToJpeg: true,
          requiresConverter: false,
          fallbackExtension: 'avif',
          fallbackMimeType: 'image/avif',
        );
      }
      return const OutgoingImagePlan.keep(
        extension: 'avif',
        mimeType: 'image/avif',
      );
    default:
      final fallback = hinted.isEmpty ? 'png' : hinted;
      return OutgoingImagePlan.keep(
        extension: fallback,
        mimeType: _mimeForExtension(fallback),
      );
  }
}

String _clean(String extension) {
  var value = extension.trim().toLowerCase();
  if (value.startsWith('.')) value = value.substring(1);
  final slash = value.lastIndexOf(RegExp(r'[/\\]'));
  if (slash >= 0) value = value.substring(slash + 1);
  return value;
}

String _mimeForExtension(String extension) {
  switch (extension) {
    case 'jpg':
    case 'jpeg':
    case 'jfif':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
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
      return 'application/octet-stream';
  }
}
