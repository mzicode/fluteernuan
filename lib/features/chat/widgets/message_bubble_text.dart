// 文件用途：提供 _MessageBubbleText 可复用界面组件，服务于聊天与消息。
// 核心逻辑：根据输入模型和状态渲染 _MessageBubbleText，通过回调向上层提交交互；组件本身不直接持久化跨页面业务数据。
part of 'message_bubble.dart';

final RegExp _mentionRegex = RegExp(r'@[A-Za-z0-9_]{3,32}');
final RegExp _mentionWordCharRegex = RegExp(r'[A-Za-z0-9_]');

bool _isValidMessageMentionMatch(String text, RegExpMatch match) {
  final start = match.start;
  final end = match.end;
  if (start > 0 && _mentionWordCharRegex.hasMatch(text[start - 1])) {
    return false;
  }
  if (end < text.length && _mentionWordCharRegex.hasMatch(text[end])) {
    return false;
  }
  return true;
}

void _openMessageMentionSearch(BuildContext context, String mention) {
  final query = Uri.encodeQueryComponent(mention);
  context.push('/search-users?query=$query');
}

// 关键声明：message bubble text 只负责将输入状态渲染为界面，并通过回调把交互结果交还页面或状态层。
extension _MessageBubbleText on MessageBubble {
  // 流程逻辑：`_containsMention` 根据输入状态生成组件 UI，并通过回调向上层报告交互结果，不在构建阶段直接修改全局状态。
  bool _containsMention(String text) {
    for (final match in _mentionRegex.allMatches(text)) {
      if (_isValidMessageMentionMatch(text, match)) return true;
    }
    return false;
  }

  Widget _buildTextBubble(
    BuildContext context,
    Color bubbleColor,
    Color textColor,
    Color timeColor,
    bool isOutgoing,
  ) {
    if (message.content
        .startsWith(EmojiStoreService.builtInStickerSendPrefix)) {
      return _buildBuiltInStickerBubble(timeColor, isOutgoing);
    }

    final emojiInfo = _detectPureEmoji(message.content);

    if (emojiInfo != null) {
      return _buildEmojiBubble(context, emojiInfo, timeColor, isOutgoing);
    }

    return Container(
      decoration: BoxDecoration(
        color: bubbleColor,
        borderRadius: _getBubbleRadius(isOutgoing),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: _desktopSelectableMessageText(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.replyTo != null)
                    _buildReplyPreview(context, textColor),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: _buildRichTextContent(context, textColor),
                      ),
                    SizedBox(
                      width: message.isEdited
                          ? (isOutgoing ? 88 : 66)
                          : (isOutgoing ? 54 : 42),
                    ),
                  ],
                ),
                ],
              ),
              messageId: message.id,
              onSelected: onPartialTextSelected,
              onSecondaryTapDown: onSecondaryTapDown,
            ),
          ),
          Positioned(
            right: 8,
            bottom: 6,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message.isEdited)
                  Text(
                    '${AppLocalizations.of(context).get('edited')} ',
                    style: TextStyle(
                      color: timeColor.withOpacity(0.8),
                      fontSize: 11,
                    ),
                  ),
                Text(
                  DateFormat('HH:mm')
                      .format(toCurrentLocalTime(message.createdAt)),
                  style: AppTextStyles.timestamp.copyWith(color: timeColor),
                ),
                if (isOutgoing) ...[
                  const SizedBox(width: 3),
                  _buildStatusIcon(timeColor),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBuiltInStickerBubble(Color timeColor, bool isOutgoing) {
    final assetPath = message.content
        .substring(EmojiStoreService.builtInStickerSendPrefix.length)
        .trim();
    if (assetPath.isEmpty || !assetPath.startsWith('assets/stickers/')) {
      return Text(message.content);
    }

    return Column(
      crossAxisAlignment:
          isOutgoing ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          height: 150,
          child: assetPath.endsWith('.json')
              ? VisibleLottie(
                  path: assetPath,
                  width: 150,
                  height: 150,
                  fit: BoxFit.contain,
                  repeat: true,
                )
              : Image.asset(
                  assetPath,
                  width: 150,
                  height: 150,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                DateFormat('HH:mm')
                    .format(toCurrentLocalTime(message.createdAt)),
                style: AppTextStyles.timestamp.copyWith(color: timeColor),
              ),
              if (message.isOutgoing) ...[
                const SizedBox(width: 3),
                _buildStatusIcon(timeColor),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// 检测是否是纯表情消息（1-3个表情，无其他文字）
  _EmojiInfo? _detectPureEmoji(String content) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return null;

    final chars = trimmed.characters.toList();
    if (chars.isEmpty || chars.length > 3) return null;

    final emojis = <AnimatedEmoji>[];
    for (final char in chars) {
      final animated = EmojiAnimations.findByEmoji(char);
      if (animated != null) {
        emojis.add(animated);
      } else if (_isEmoji(char)) {
        emojis.add(
          AnimatedEmoji(
            emoji: char,
            name: '',
            file: '',
            category: EmojiCategory.faces,
          ),
        );
      } else {
        return null;
      }
    }

    return _EmojiInfo(emojis: emojis, count: emojis.length);
  }

  bool _isEmoji(String char) {
    if (char.isEmpty) return false;
    final rune = char.runes.first;
    return (rune >= 0x1F300 && rune <= 0x1F9FF) ||
        (rune >= 0x2600 && rune <= 0x26FF) ||
        (rune >= 0x2700 && rune <= 0x27BF) ||
        (rune >= 0xFE00 && rune <= 0xFE0F) ||
        (rune >= 0x1F600 && rune <= 0x1F64F) ||
        (rune >= 0x1F680 && rune <= 0x1F6FF) ||
        (rune >= 0x1F1E0 && rune <= 0x1F1FF);
  }

  Widget _buildEmojiBubble(
    BuildContext context,
    _EmojiInfo info,
    Color timeColor,
    bool isOutgoing,
  ) {
    final size = info.count == 1 ? 100.0 : (info.count == 2 ? 80.0 : 64.0);

    return Column(
      crossAxisAlignment:
          isOutgoing ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: info.emojis.map((emoji) {
            if (emoji.file.isNotEmpty) {
              return VisibleLottie(
                path: emoji.path,
                width: size,
                height: size,
                fit: BoxFit.contain,
                repeat: true,
              );
            } else {
              return SizedBox(
                width: size,
                height: size,
                child: Center(
                  child: Text(
                    emoji.emoji,
                    style: TextStyle(fontSize: size * 0.8),
                  ),
                ),
              );
            }
          }).toList(),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.isEdited)
                Text(
                  '${AppLocalizations.of(context).get('edited')} ',
                  style: TextStyle(
                    color: timeColor.withOpacity(0.8),
                    fontSize: 11,
                  ),
                ),
              Text(
                DateFormat('HH:mm')
                    .format(toCurrentLocalTime(message.createdAt)),
                style: AppTextStyles.timestamp.copyWith(color: timeColor),
              ),
              if (isOutgoing) ...[
                const SizedBox(width: 3),
                _buildStatusIcon(timeColor),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRichTextContent(BuildContext context, Color textColor) {
    final content = message.content;
    final defaultStyle = AppTextStyles.bodyMedium.copyWith(
      color: textColor,
      fontSize: messageFontSize,
    );
    final hasInteractiveText =
        LinkUtils.containsLink(content) || _containsMention(content);
    final mightHaveAnimatedEmoji =
        content.length >= 2 && _mightContainAnimatedEmoji(content);

    if (!mightHaveAnimatedEmoji && !hasInteractiveText) {
      return Text(content, style: defaultStyle);
    }

    return _InteractiveMessageRichText(
      content: content,
      defaultStyle: defaultStyle,
      mentionColor: AppColors.primaryFor(context),
      checkAnimatedEmoji: mightHaveAnimatedEmoji,
      hasInteractiveText: hasInteractiveText,
    );
  }

  bool _mightContainAnimatedEmoji(String text) {
    for (final rune in text.runes) {
      if ((rune >= 0x1F600 && rune <= 0x1F64F) ||
          (rune >= 0x1F300 && rune <= 0x1F5FF) ||
          (rune >= 0x1F680 && rune <= 0x1F6FF) ||
          (rune >= 0x1F900 && rune <= 0x1F9FF) ||
          (rune >= 0x2600 && rune <= 0x26FF)) {
        return true;
      }
    }
    return false;
  }
}

class _InteractiveMessageRichText extends StatefulWidget {
  final String content;
  final TextStyle defaultStyle;
  final Color mentionColor;
  final bool checkAnimatedEmoji;
  final bool hasInteractiveText;

  const _InteractiveMessageRichText({
    required this.content,
    required this.defaultStyle,
    required this.mentionColor,
    required this.checkAnimatedEmoji,
    required this.hasInteractiveText,
  });

  @override
  State<_InteractiveMessageRichText> createState() =>
      _InteractiveMessageRichTextState();
}

class _InteractiveMessageRichTextState
    extends State<_InteractiveMessageRichText> {
  final List<TapGestureRecognizer> _recognizers = [];
  List<InlineSpan> _spans = const [];
  bool _hasAnimatedEmoji = false;

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(covariant _InteractiveMessageRichText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content != widget.content ||
        oldWidget.defaultStyle != widget.defaultStyle ||
        oldWidget.mentionColor != widget.mentionColor ||
        oldWidget.checkAnimatedEmoji != widget.checkAnimatedEmoji ||
        oldWidget.hasInteractiveText != widget.hasInteractiveText) {
      _rebuildSpans();
    }
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _rebuildSpans() {
    _disposeRecognizers();
    final content = widget.content;
    final defaultStyle = widget.defaultStyle;
    var hasAnimatedEmoji = false;
    final spans = <InlineSpan>[];

    if (widget.checkAnimatedEmoji) {
      final chars = content.characters.toList();
      var currentIndex = 0;
      for (var i = 0; i < chars.length; i++) {
        final animated = EmojiAnimations.findByEmoji(chars[i]);
        if (animated != null) {
          hasAnimatedEmoji = true;
          if (currentIndex < i) {
            final segment = chars.sublist(currentIndex, i).join();
            spans.addAll(_parseSegmentSpans(segment, defaultStyle));
          }
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: VisibleLottie(
                path: animated.path,
                width: 24,
                height: 24,
                fit: BoxFit.contain,
                repeat: true,
              ),
            ),
          );
          currentIndex = i + 1;
        }
      }
      if (hasAnimatedEmoji && currentIndex < chars.length) {
        spans.addAll(
          _parseSegmentSpans(chars.sublist(currentIndex).join(), defaultStyle),
        );
      }
    }

    if (!hasAnimatedEmoji) {
      spans.addAll(_parseSegmentSpans(content, defaultStyle));
    }

    _hasAnimatedEmoji = hasAnimatedEmoji;
    _spans = spans;
  }

  List<InlineSpan> _parseSegmentSpans(String text, TextStyle defaultStyle) {
    if (!widget.hasInteractiveText || text.isEmpty) {
      return [TextSpan(text: text, style: defaultStyle)];
    }

    final mentionStyle = defaultStyle.copyWith(
      color: widget.mentionColor,
      fontWeight: FontWeight.w600,
    );
    final linkStyle = defaultStyle.copyWith(
      color: Colors.blue,
      decoration: TextDecoration.underline,
      decorationColor: Colors.blue,
    );

    final linkMatches = LinkUtils.locateLinks(text);
    final mentionMatches = _mentionRegex
        .allMatches(text)
        .where((match) => _isValidMessageMentionMatch(text, match))
        .toList();

    final spans = <InlineSpan>[];
    var cursor = 0;
    var linkIdx = 0;
    var mentionIdx = 0;

    while (cursor < text.length) {
      while (linkIdx < linkMatches.length &&
          linkMatches[linkIdx].start < cursor) {
        linkIdx++;
      }
      while (mentionIdx < mentionMatches.length &&
          mentionMatches[mentionIdx].start < cursor) {
        mentionIdx++;
      }

      final nextLink = linkIdx < linkMatches.length ? linkMatches[linkIdx] : null;
      final nextMention = mentionIdx < mentionMatches.length
          ? mentionMatches[mentionIdx]
          : null;

      final int nextStart;
      final int nextEnd;
      final String matchedText;
      final bool isLink;
      if (nextLink != null &&
          (nextMention == null || nextLink.start <= nextMention.start)) {
        nextStart = nextLink.start;
        nextEnd = nextLink.end;
        matchedText = nextLink.url;
        isLink = true;
        linkIdx++;
      } else if (nextMention != null) {
        nextStart = nextMention.start;
        nextEnd = nextMention.end;
        matchedText = nextMention.group(0)!;
        isLink = false;
        mentionIdx++;
      } else {
        spans.add(TextSpan(text: text.substring(cursor), style: defaultStyle));
        break;
      }

      if (nextStart > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, nextStart),
            style: defaultStyle,
          ),
        );
      }
      final recognizer = TapGestureRecognizer()
        ..onTap = () {
          if (!mounted) return;
          if (isLink) {
            LinkUtils.openLink(context, matchedText);
          } else {
            _openMessageMentionSearch(context, matchedText);
          }
        };
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: matchedText,
          style: isLink ? linkStyle : mentionStyle,
          recognizer: recognizer,
        ),
      );
      cursor = nextEnd;
    }

    return spans;
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasAnimatedEmoji && !widget.hasInteractiveText) {
      return Text(widget.content, style: widget.defaultStyle);
    }
    return Text.rich(TextSpan(children: _spans));
  }
}

String preferredMessageCopyText({
  required String fullText,
  required String? partialText,
}) {
  if (partialText != null && partialText.isNotEmpty) return partialText;
  return fullText;
}

/// 高亮消失后不再留给下一次复制。右键清掉高亮的同一下，菜单仍可读到刚选的字。
({
  String? messageId,
  String? text,
  String? menuMessageId,
  String? menuText,
  bool scheduleMenuExpiry,
}) rememberPartialMessageCopy({
  required String? messageId,
  required String? text,
  required String? menuMessageId,
  required String? menuText,
  required String nextMessageId,
  required String? nextText,
}) {
  if (nextText != null && nextText.isNotEmpty) {
    return (
      messageId: nextMessageId,
      text: nextText,
      menuMessageId: null,
      menuText: null,
      scheduleMenuExpiry: false,
    );
  }
  if (messageId == nextMessageId && text != null && text.isNotEmpty) {
    return (
      messageId: null,
      text: null,
      menuMessageId: nextMessageId,
      menuText: text,
      scheduleMenuExpiry: true,
    );
  }
  return (
    messageId: messageId,
    text: text,
    menuMessageId: menuMessageId,
    menuText: menuText,
    scheduleMenuExpiry: false,
  );
}

final ValueNotifier<Object?> _desktopTextSelectionOwner =
    ValueNotifier<Object?>(null);

Widget _desktopSelectableMessageText(
  Widget child, {
  required String messageId,
  ValueChanged<String?>? onSelected,
  void Function(TapDownDetails details)? onSecondaryTapDown,
}) {
  if (!PlatformUtils.isPhysicalDesktop) return child;
  return _DesktopSelectableMessageText(
    messageId: messageId,
    onSelected: onSelected,
    onSecondaryTapDown: onSecondaryTapDown,
    child: child,
  );
}

class _DesktopSelectableMessageText extends StatefulWidget {
  final String messageId;
  final Widget child;
  final ValueChanged<String?>? onSelected;
  final void Function(TapDownDetails details)? onSecondaryTapDown;

  const _DesktopSelectableMessageText({
    required this.messageId,
    required this.child,
    this.onSelected,
    this.onSecondaryTapDown,
  });

  @override
  State<_DesktopSelectableMessageText> createState() =>
      _DesktopSelectableMessageTextState();
}

class _DesktopSelectableMessageTextState
    extends State<_DesktopSelectableMessageText> {
  final GlobalKey<SelectionAreaState> _areaKey =
      GlobalKey<SelectionAreaState>();

  @override
  void initState() {
    super.initState();
    _desktopTextSelectionOwner.addListener(_onOwnerChanged);
  }

  @override
  void didUpdateWidget(covariant _DesktopSelectableMessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messageId != widget.messageId) {
      _areaKey.currentState?.selectableRegion.clearSelection();
    }
  }

  @override
  void dispose() {
    _desktopTextSelectionOwner.removeListener(_onOwnerChanged);
    if (_desktopTextSelectionOwner.value == this) {
      _desktopTextSelectionOwner.value = null;
    }
    super.dispose();
  }

  void _onOwnerChanged() {
    if (_desktopTextSelectionOwner.value == this) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _desktopTextSelectionOwner.value == this) return;
      _areaKey.currentState?.selectableRegion.clearSelection();
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultSelectionStyle(
      selectionColor: const Color(0x664A90D9),
      child: SelectionArea(
        key: _areaKey,
        onSelectionChanged: (content) {
          final text = content?.plainText;
          final selected = text == null || text.isEmpty ? null : text;
          if (selected != null) {
            _desktopTextSelectionOwner.value = this;
          } else if (_desktopTextSelectionOwner.value == this) {
            _desktopTextSelectionOwner.value = null;
          }
          widget.onSelected?.call(selected);
        },
        contextMenuBuilder: (context, state) {
          final position = state.contextMenuAnchors.primaryAnchor;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            widget.onSecondaryTapDown?.call(
              TapDownDetails(globalPosition: position),
            );
          });
          return const SizedBox.shrink();
        },
        child: widget.child,
      ),
    );
  }
}

class _EmojiInfo {
  final List<AnimatedEmoji> emojis;
  final int count;

  const _EmojiInfo({required this.emojis, required this.count});
}
