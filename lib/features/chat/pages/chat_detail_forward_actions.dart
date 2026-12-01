// 文件用途：实现 _ChatDetailForwardActions 页面及其交互流程，属于聊天与消息。
// 核心逻辑：维护 _ChatDetailForwardActions 页面状态，响应用户操作并调用 Provider/Service；同时处理加载、成功、失败和返回导航。
part of 'chat_detail_page.dart';

// 关键声明：chat detail forward actions 是页面入口，负责组装局部状态、监听用户操作并把副作用交给 Provider/Service。
extension _ChatDetailForwardActions on _ChatDetailPageState {
  // 流程逻辑：`_canForwardMessage` 根据输入状态生成页面片段或触发回调，交互副作用由页面状态边界统一处理。
  bool _canForwardMessage(MessageItem message) {
    return _canForwardFromCurrentChat && message.isForwardableContent;
  }

  void _showForwardBlockedHint({bool redPacket = false}) {
    AppSnackBar.warning(
      context,
      redPacket
          ? _localizedText(
              zhCN: '红包不支持转发',
              zhTW: '紅包不支援轉發',
              en: 'Red packets cannot be forwarded',
            )
          : _localizedText(
              zhCN: '阅后即焚消息不支持转发',
              zhTW: '閱後即焚訊息不支援轉發',
              en: 'This message cannot be forwarded',
            ),
    );
  }

  /// 处理转发消息
  void _handleForward(MessageItem message) {
    if (!_canForwardMessage(message)) {
      _showForwardBlockedHint(
        redPacket: message.type == MessageItemType.redPacket,
      );
      return;
    }
    GlobalHaptics.selection();
    _showForwardDialog(message);
  }

  /// 显示好友群发对话框
  void _showForwardDialog(MessageItem message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedContactKeys = <String>{};
    var searchQuery = '';
    var isSubmitting = false;

    unawaited(
      ref.read(contactListProvider.notifier).loadFromServer(force: true),
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(
        builder: (context, sheetRef, _) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final contacts = sheetRef
              .watch(contactListProvider)
              .where((contact) =>
                  (contact.uuid?.trim().isNotEmpty ?? false) ||
                  contact.id.trim().isNotEmpty)
              .toList(growable: false);
          final visibleContacts = contacts
              .where((contact) => contact.matchesQuery(searchQuery))
              .toList(growable: false);
          final allSelected = visibleContacts.isNotEmpty &&
              visibleContacts.every((contact) =>
                  selectedContactKeys.contains(_forwardContactKey(contact)));
          final isSearching = searchQuery.trim().isNotEmpty;

          Future<void> submit() async {
            if (isSubmitting || selectedContactKeys.isEmpty) return;
            setSheetState(() => isSubmitting = true);

            final selectedContacts = contacts
                .where((contact) =>
                    selectedContactKeys.contains(_forwardContactKey(contact)))
                .toList(growable: false);
            final chatNotifier = ref.read(chatListProvider.notifier);
            final targetChatIds = <String>[];
            var failedCount = 0;

            // 人数不设上限后逐个创建私聊可能很久：先关弹窗并提示，再在后台继续
            if (sheetContext.mounted) Navigator.pop(sheetContext);
            if (mounted)
              _showTopToast(_localizedText(
                zhCN: '正在发送给 ${selectedContacts.length} 位好友',
                zhTW: '正在傳送給 ${selectedContacts.length} 位好友',
                en: 'Sending to ${selectedContacts.length} friends',
              ));

            for (final contact in selectedContacts) {
              final targetUserId = (contact.uuid?.trim().isNotEmpty ?? false)
                  ? contact.uuid!.trim()
                  : contact.id.trim();
              final targetChat = await chatNotifier.createPrivateChatFromServer(
                targetUserId: targetUserId,
                targetUserName: contact.name,
                avatar: contact.avatar,
              );
              if (targetChat == null) {
                failedCount++;
              } else {
                targetChatIds.add(targetChat.id);
              }
            }

            final notifier = ref.read(
              messageListProvider(widget.chatId).notifier,
            );
            final results = await forwardMessagesToTargetsReliably(
              [message],
              targetChatIds,
              (targetId, sourceMessage, clientMsgId) => notifier.forwardMessage(
                sourceMessage.id,
                targetId,
                clientMsgId: clientMsgId,
                sourceMessage: sourceMessage,
              ),
            );
            final successCount =
                results.where((result) => result.isComplete).length;
            failedCount += results.where((result) => !result.isComplete).length;

            if (mounted) {
              _showTopToast(_localizedText(
                zhCN: '群发完成：成功 $successCount 人，失败 $failedCount 人',
                zhTW: '群發完成：成功 $successCount 人，失敗 $failedCount 人',
                en: 'Broadcast complete: $successCount succeeded, $failedCount failed',
              ));
            }
          }

          return DraggableScrollableSheet(
            initialChildSize: 0.72,
            minChildSize: 0.5,
            maxChildSize: 0.92,
            builder: (context, scrollController) => Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _localizedText(
                              zhCN: '群发给好友',
                              zhTW: '群發給好友',
                              en: 'Send to friends',
                            ),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: isSubmitting
                              ? null
                              : () {
                                  Navigator.pop(sheetContext);
                                  _showLegacyForwardDialog(message);
                                },
                          child: const Text('单个转发'),
                        ),
                        TextButton(
                          onPressed: isSubmitting
                              ? null
                              : () {
                                  Navigator.pop(sheetContext);
                                  _showGroupForwardDialog(message);
                                },
                          child: Text(
                            _localizedText(
                              zhCN: '群聊',
                              zhTW: '群聊',
                              en: 'Groups',
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: isSubmitting || visibleContacts.isEmpty
                              ? null
                              : () => setSheetState(() {
                                    if (allSelected) {
                                      selectedContactKeys.clear();
                                    } else {
                                      // 数量不设上限；全选只作用于当前搜索结果
                                      selectedContactKeys.addAll(
                                        visibleContacts.map(_forwardContactKey),
                                      );
                                    }
                                  }),
                          child: Text(allSelected ? '取消全选' : '全选'),
                        ),
                      ],
                    ),
                  ),
                  _ForwardSearchField(
                    isEnabled: !isSubmitting,
                    hint: _localizedText(
                      zhCN: '搜索好友',
                      zhTW: '搜尋好友',
                      en: 'Search friends',
                    ),
                    onChanged: (value) =>
                        setSheetState(() => searchQuery = value),
                  ),
                  _ForwardTargetCount(
                    isDark: isDark,
                    count: visibleContacts.length,
                    isSearching: isSearching,
                    zhCNUnit: '位好友',
                    zhTWUnit: '位好友',
                    enUnit: 'friends',
                  ),
                  Expanded(
                    child: contacts.isEmpty
                        ? Center(
                            child: Text(
                              _localizedText(
                                zhCN: '暂无好友',
                                zhTW: '暫無好友',
                                en: 'No friends yet',
                              ),
                              style: TextStyle(
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          )
                        : visibleContacts.isEmpty
                            ? Center(
                                child: Text(
                                  _localizedText(
                                    zhCN: '没有匹配的好友',
                                    zhTW: '沒有符合的好友',
                                    en: 'No matching friends',
                                  ),
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                controller: scrollController,
                                itemCount: visibleContacts.length,
                                itemBuilder: (context, index) {
                                  final contact = visibleContacts[index];
                                  final key = _forwardContactKey(contact);
                                  final selected =
                                      selectedContactKeys.contains(key);
                                  void toggle() {
                                    if (isSubmitting) return;
                                    setSheetState(() {
                                      if (selected) {
                                        selectedContactKeys.remove(key);
                                      } else {
                                        selectedContactKeys.add(key);
                                      }
                                    });
                                  }

                                  return ListTile(
                                    leading: AvatarWidget(
                                      avatar: contact.avatar,
                                      name: contact.name,
                                      size: 44,
                                    ),
                                    title: Text(contact.name),
                                    trailing: Checkbox(
                                      value: selected,
                                      onChanged:
                                          isSubmitting ? null : (_) => toggle(),
                                    ),
                                    onTap: isSubmitting ? null : toggle,
                                  );
                                },
                              ),
                  ),
                  SafeArea(
                    top: false,
                    // 键盘弹出时把发送按钮顶到键盘上方
                    minimum: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      12 + MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: isSubmitting || selectedContactKeys.isEmpty
                            ? null
                            : submit,
                        child: Text(
                          isSubmitting
                              ? '发送中...'
                              : '发送给 ${selectedContactKeys.length} 位好友',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        ),
      ),
    );
  }

  /// 显示独立的群聊转发列表。
  void _showGroupForwardDialog(MessageItem message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedChatIds = <String>{};
    var searchQuery = '';
    var isSubmitting = false;

    unawaited(
      ref.read(chatListProvider.notifier).silentRefresh(bypassDebounce: true),
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(
        builder: (context, sheetRef, _) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final chatState = sheetRef.watch(chatListProvider);
          final groups = [
            ...chatState.pinnedChats,
            ...chatState.regularChats,
          ].where((chat) {
            return chat.type == ChatItemType.group && chat.id != widget.chatId;
          }).toList(growable: false);
          final visibleGroups = filterForwardTargets(
            groups,
            searchQuery,
            namesOf: (chat) => [chat.name],
          );
          final allSelected = visibleGroups.isNotEmpty &&
              visibleGroups.every((chat) => selectedChatIds.contains(chat.id));
          final isSearching = searchQuery.trim().isNotEmpty;

          Future<void> submit() async {
            if (isSubmitting || selectedChatIds.isEmpty) return;
            setSheetState(() => isSubmitting = true);
            final targetChatIds = selectedChatIds.toList(growable: false);
            if (sheetContext.mounted) Navigator.pop(sheetContext);
            if (mounted) {
              _showTopToast(_localizedText(
                zhCN: '正在转发到 ${targetChatIds.length} 个群聊',
                zhTW: '正在轉發到 ${targetChatIds.length} 個群聊',
                en: 'Forwarding to ${targetChatIds.length} groups',
              ));
            }

            final notifier = ref.read(
              messageListProvider(widget.chatId).notifier,
            );
            final results = await forwardMessagesToTargetsReliably(
              [message],
              targetChatIds,
              (targetId, sourceMessage, clientMsgId) => notifier.forwardMessage(
                sourceMessage.id,
                targetId,
                clientMsgId: clientMsgId,
                sourceMessage: sourceMessage,
              ),
            );
            if (mounted) {
              final successCount =
                  results.where((result) => result.isComplete).length;
              final failedCount =
                  results.where((result) => !result.isComplete).length;
              _showTopToast(_localizedText(
                zhCN: '群聊转发完成：成功 $successCount 个，失败 $failedCount 个',
                zhTW: '群聊轉發完成：成功 $successCount 個，失敗 $failedCount 個',
                en: 'Group forwarding complete: $successCount succeeded, $failedCount failed',
              ));
            }
          }

          return DraggableScrollableSheet(
            initialChildSize: 0.72,
            minChildSize: 0.5,
            maxChildSize: 0.92,
            builder: (context, scrollController) => Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _localizedText(
                              zhCN: '转发到群聊',
                              zhTW: '轉發到群聊',
                              en: 'Forward to groups',
                            ),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: isSubmitting || visibleGroups.isEmpty
                              ? null
                              : () => setSheetState(() {
                                    if (allSelected) {
                                      selectedChatIds.clear();
                                    } else {
                                      // 数量不设上限；全选只作用于当前搜索结果
                                      selectedChatIds.addAll(
                                        visibleGroups.map((group) => group.id),
                                      );
                                    }
                                  }),
                          child: Text(allSelected ? '取消全选' : '全选'),
                        ),
                      ],
                    ),
                  ),
                  _ForwardSearchField(
                    isEnabled: !isSubmitting,
                    hint: _localizedText(
                      zhCN: '搜索群聊',
                      zhTW: '搜尋群聊',
                      en: 'Search groups',
                    ),
                    onChanged: (value) =>
                        setSheetState(() => searchQuery = value),
                  ),
                  _ForwardTargetCount(
                    isDark: isDark,
                    count: visibleGroups.length,
                    isSearching: isSearching,
                    zhCNUnit: '个群聊',
                    zhTWUnit: '個群聊',
                    enUnit: 'groups',
                  ),
                  Expanded(
                    child: groups.isEmpty
                        ? Center(
                            child: Text(
                              _localizedText(
                                zhCN: '暂无可转发的群聊',
                                zhTW: '暫無可轉發的群聊',
                                en: 'No groups available',
                              ),
                              style: TextStyle(
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          )
                        : visibleGroups.isEmpty
                            ? Center(
                                child: Text(
                                  _localizedText(
                                    zhCN: '没有匹配的群聊',
                                    zhTW: '沒有符合的群聊',
                                    en: 'No matching groups',
                                  ),
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                controller: scrollController,
                                itemCount: visibleGroups.length,
                                itemBuilder: (context, index) {
                                  final chat = visibleGroups[index];
                                  final selected =
                                      selectedChatIds.contains(chat.id);
                                  void toggle() {
                                    if (isSubmitting) return;
                                    setSheetState(() {
                                      if (selected) {
                                        selectedChatIds.remove(chat.id);
                                      } else {
                                        selectedChatIds.add(chat.id);
                                      }
                                    });
                                  }

                                  return ListTile(
                                    leading: AvatarWidget(
                                      avatar: chat.avatar,
                                      name: chat.name,
                                      size: 44,
                                    ),
                                    title: Text(
                                      chat.name,
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black,
                                      ),
                                    ),
                                    trailing: Checkbox(
                                      value: selected,
                                      onChanged:
                                          isSubmitting ? null : (_) => toggle(),
                                    ),
                                    onTap: isSubmitting ? null : toggle,
                                  );
                                },
                              ),
                  ),
                  SafeArea(
                    top: false,
                    // 键盘弹出时把转发按钮顶到键盘上方
                    minimum: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      12 + MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: selectedChatIds.isEmpty || isSubmitting
                            ? null
                            : submit,
                        child: Text(
                          isSubmitting
                              ? '转发中...'
                              : '转发到 ${selectedChatIds.length} 个群聊',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        ),
      ),
    );
  }

  String _forwardContactKey(ContactItem contact) {
    final uuid = contact.uuid?.trim() ?? '';
    return uuid.isNotEmpty ? uuid : contact.id.trim();
  }

  /// 旧的会话转发对话框（保留代码，避免影响多选消息转发流程）
  void _showLegacyForwardDialog(MessageItem message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _translate(context, 'forward_to', 'Forward to...'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                ),
              ),
              Expanded(
                child: Consumer(
                  builder: (context, ref, _) {
                    final chatState = ref.watch(chatListProvider);
                    final chats = [
                      ...chatState.pinnedChats,
                      ...chatState.regularChats,
                    ];
                    return ListView.builder(
                      controller: scrollController,
                      itemCount: chats.length,
                      itemBuilder: (context, index) {
                        final chat = chats[index];
                        if (chat.id == widget.chatId)
                          return const SizedBox.shrink();

                        return ListTile(
                          leading: AvatarWidget(
                            avatar: chat.avatar,
                            name: chat.name,
                            size: 48,
                          ),
                          title: Text(
                            chat.name,
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                          onTap: () async {
                            if (chat.type == ChatItemType.group ||
                                chat.type == ChatItemType.channel) {
                              final chatDetail = await ref.read(
                                chatDetailProvider(chat.id).future,
                              );
                              if (chatDetail != null) {
                                if (chat.type == ChatItemType.channel &&
                                    chatDetail.myRole < 2) {
                                  if (context.mounted) {
                                    Navigator.pop(context);
                                    _showTopToast(
                                      _translate(
                                        context,
                                        'only_admin_can_post_forward',
                                        _localizedText(
                                          zhCN: '仅管理员可发布内容，无法转发',
                                          zhTW: '僅管理員可發布內容，無法轉發',
                                          en: 'Only admins can post here, so this message cannot be forwarded',
                                        ),
                                      ),
                                    );
                                  }
                                  return;
                                }
                                if (chat.type == ChatItemType.group &&
                                    !chatDetail.canSendMessage &&
                                    chatDetail.myRole < 2) {
                                  if (context.mounted) {
                                    Navigator.pop(context);
                                    _showTopToast(
                                      _translate(
                                        context,
                                        'group_muted_cannot_forward',
                                        _localizedText(
                                          zhCN: '该群组已禁言，无法转发',
                                          zhTW: '該群組已禁言，無法轉發',
                                          en: 'This group is muted, so the message cannot be forwarded',
                                        ),
                                      ),
                                    );
                                  }
                                  return;
                                }
                              }
                            }
                            if (context.mounted) {
                              Navigator.pop(context);
                              _forwardMessageTo(message, chat.id, chat.name);
                            }
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 转发消息到指定聊天
  void _forwardMessageTo(
    MessageItem message,
    String targetChatId,
    String chatTitle,
  ) async {
    if (!_canForwardMessage(message)) {
      _showForwardBlockedHint(
        redPacket: message.type == MessageItemType.redPacket,
      );
      return;
    }
    if (_isForwardingMessages) return;
    _isForwardingMessages = true;
    GlobalHaptics.medium();

    bool success;
    try {
      success = await ref
          .read(messageListProvider(widget.chatId).notifier)
          .forwardMessage(message.id, targetChatId);
    } finally {
      _isForwardingMessages = false;
    }

    if (!mounted) return;

    if (success) {
      _showTopToast(
        _translate(
          context,
          'forwarded_to',
          _localizedText(
            zhCN: '已转发到 {name}',
            zhTW: '已轉發到 {name}',
            en: 'Forwarded to {name}',
          ),
          {'name': chatTitle},
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _translate(
              context,
              'forward_failed',
              _localizedText(
                zhCN: '转发失败',
                zhTW: '轉發失敗',
                en: 'Forward failed',
              ),
            ),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  /// 显示顶部浮动提示 (Telegram 风格)
  void _showTopToast(String message) {
    if (!mounted) return;
    final overlay = Overlay.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _TopToastWidget(
        message: message,
        isDark: isDark,
        onDismiss: () {
          entry.remove();
          _activeOverlays.remove(entry);
        },
      ),
    );

    _activeOverlays.add(entry);
    overlay.insert(entry);
  }
}

/// 转发目标选择框顶部的搜索框。不持有外部 controller，文本随弹窗一起销毁。
class _ForwardSearchField extends StatelessWidget {
  const _ForwardSearchField({
    required this.hint,
    required this.onChanged,
    required this.isEnabled,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.darkControlBackground
              : AppColors.lightBackground,
          borderRadius: BorderRadius.circular(10),
        ),
        child: TextField(
          enabled: isEnabled,
          onChanged: onChanged,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black,
            fontSize: 15,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 15),
            prefixIcon: const Icon(Icons.search, color: Colors.grey),
            isDense: true,
            border: InputBorder.none,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
      ),
    );
  }
}

/// 转发目标人数：未搜索时显示总数，搜索时显示匹配到的数量。
class _ForwardTargetCount extends StatelessWidget {
  const _ForwardTargetCount({
    required this.isDark,
    required this.count,
    required this.isSearching,
    required this.zhCNUnit,
    required this.zhTWUnit,
    required this.enUnit,
  });

  final bool isDark;
  final int count;
  final bool isSearching;
  final String zhCNUnit;
  final String zhTWUnit;
  final String enUnit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        _chatDetailText(
          context,
          zhCN: isSearching ? '找到 $count $zhCNUnit' : '共 $count $zhCNUnit',
          zhTW: isSearching ? '找到 $count $zhTWUnit' : '共 $count $zhTWUnit',
          en: isSearching ? '$count $enUnit found' : '$count $enUnit in total',
        ),
        style: TextStyle(
          fontSize: 12,
          color: isDark ? Colors.white38 : Colors.black38,
        ),
      ),
    );
  }
}
