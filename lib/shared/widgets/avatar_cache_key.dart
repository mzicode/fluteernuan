/// 头像缓存只认路径。签名和查询参数变化时，不再把同一张图当成新文件。
String stableAvatarCacheKey(String resolvedUrl) {
  final uri = Uri.tryParse(resolvedUrl);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return resolvedUrl;
  }
  final withoutFragment = uri.removeFragment().toString();
  final queryStart = withoutFragment.indexOf('?');
  if (queryStart < 0) return withoutFragment;
  return withoutFragment.substring(0, queryStart);
}
