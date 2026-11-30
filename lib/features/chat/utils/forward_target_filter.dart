// 文件用途：转发目标选择框（群聊、会话）的关键字过滤。
// 核心逻辑：关键字去首尾空格并忽略大小写，匹配任一名称即保留；空关键字返回全部目标。

List<T> filterForwardTargets<T>(
  Iterable<T> targets,
  String keyword, {
  required Iterable<String> Function(T target) namesOf,
}) {
  final normalized = keyword.trim().toLowerCase();
  if (normalized.isEmpty) return targets.toList(growable: false);
  return targets.where((target) {
    return namesOf(target).any(
      (name) => name.trim().toLowerCase().contains(normalized),
    );
  }).toList(growable: false);
}
