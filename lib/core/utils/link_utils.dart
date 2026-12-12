// 文件用途：提供 LinkUtils 相关工具函数与通用转换逻辑，属于通用工具。
// 核心逻辑：提供 LinkUtils 的无状态转换或校验函数，集中处理平台差异、空值、格式和边界输入。
import 'package:flutter/foundation.dart';
// 流程逻辑：本文件没有可执行方法，关键行为由导出的常量、条件实现或模块声明决定；修改时需保持公共导出契约稳定。
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/widgets/in_app_browser.dart';

// 关键声明：link utils 提供无状态工具逻辑，集中处理格式、平台差异和边界输入，调用方无需重复实现校验。
class LinkSpan {
  const LinkSpan({
    required this.start,
    required this.end,
    required this.url,
  });

  final int start;
  final int end;
  final String url;
}

/// 链接工具类
class LinkUtils {
  /// 只匹配 http(s) 或 www 开头、主机是域名 / localhost / IPv4 的网址。
  /// 路径只保留 URL 字符，中文、空白和句末标点不会被吃进链接。
  static final RegExp urlRegex = RegExp(
    r"(?<![A-Za-z0-9@])(?:https?://|www\.)"
    r"(?:(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}"
    r"|localhost"
    r"|(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d))"
    r"(?::\d{1,5})?"
    r"(?:[/?#][A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]+)?",
    caseSensitive: false,
  );

  static const String _trailingLinkPunctuation = '.,;:!?，。！？、)）]】}>》"\'”’';

  /// 检查文本是否包含链接
  static bool containsLink(String text) {
    return locateLinks(text).isNotEmpty;
  }

  /// 提取文本中的所有链接
  static List<String> extractLinks(String text) {
    return locateLinks(text).map((link) => link.url).toList();
  }

  /// 提取可复制的链接。去掉句末标点，并按出现顺序去重。
  static List<String> extractCopyableLinks(String text) {
    final links = <String>[];
    final seen = <String>{};
    for (final link in locateLinks(text)) {
      if (seen.add(link.url)) links.add(link.url);
    }
    return links;
  }

  static List<LinkSpan> locateLinks(String text) {
    final spans = <LinkSpan>[];
    for (final match in urlRegex.allMatches(text)) {
      final raw = match.group(0);
      if (raw == null || raw.isEmpty) continue;
      final url = trimDetectedLink(raw);
      if (url.isEmpty) continue;
      final exact = urlRegex.matchAsPrefix(url);
      if (exact == null || exact.end != url.length) continue;
      spans.add(LinkSpan(
        start: match.start,
        end: match.start + url.length,
        url: url,
      ));
    }
    return spans;
  }

  static String trimDetectedLink(String raw) {
    var end = raw.length;
    while (end > 0 && _shouldTrimTrailingLinkChar(raw, end)) {
      end--;
    }
    return raw.substring(0, end);
  }

  static bool _shouldTrimTrailingLinkChar(String link, int end) {
    final char = link[end - 1];
    if (char == ')' || char == '）' || char == ']' || char == '】') {
      final slice = link.substring(0, end);
      final open = char == ')' || char == ']' ? (char == ')' ? '(' : '[') : (char == '）' ? '（' : '【');
      final close = char;
      if (close.allMatches(slice).length <= open.allMatches(slice).length) {
        return false;
      }
    }
    return _trailingLinkPunctuation.contains(char);
  }

  /// 打开链接
  static Future<void> openLink(BuildContext context, String url) async {
    // 确保 URL 有协议前缀
    String finalUrl = url;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      finalUrl = 'https://$url';
    }

    final uri = Uri.parse(finalUrl);
    
    // 特殊协议使用系统处理
    if (uri.scheme == 'tel' || uri.scheme == 'mailto' || uri.scheme == 'sms') {
      await launchUrl(uri);
      return;
    }

    // Web 端不支持 WebView，直接在新标签页打开
    if (kIsWeb) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }

    // 原生平台使用内置浏览器
    if (context.mounted) {
      await InAppBrowser.open(context, finalUrl);
    }
  }

  /// 构建带链接高亮的 TextSpan
  static TextSpan buildLinkText({
    required String text,
    required TextStyle defaultStyle,
    required TextStyle linkStyle,
    required BuildContext context,
  }) {
    final List<InlineSpan> spans = [];
    int lastEnd = 0;

    for (final match in locateLinks(text)) {
      // 添加链接前的普通文本
      if (match.start > lastEnd) {
        spans.add(TextSpan(
          text: text.substring(lastEnd, match.start),
          style: defaultStyle,
        ));
      }

      // 添加链接
      spans.add(TextSpan(
        text: match.url,
        style: linkStyle,
        recognizer: TapGestureRecognizer()
          ..onTap = () => openLink(context, match.url),
      ));

      lastEnd = match.end;
    }

    // 添加剩余文本
    if (lastEnd < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastEnd),
        style: defaultStyle,
      ));
    }

    return TextSpan(children: spans);
  }

  /// 构建带链接的 RichText Widget
  static Widget buildLinkTextWidget({
    required String text,
    required TextStyle defaultStyle,
    Color? linkColor,
    required BuildContext context,
  }) {
    final linkStyle = defaultStyle.copyWith(
      color: linkColor ?? Colors.blue,
      decoration: TextDecoration.underline,
      decorationColor: linkColor ?? Colors.blue,
    );

    if (!containsLink(text)) {
      return Text(text, style: defaultStyle);
    }

    return RichText(
      text: buildLinkText(
        text: text,
        defaultStyle: defaultStyle,
        linkStyle: linkStyle,
        context: context,
      ),
    );
  }
}
