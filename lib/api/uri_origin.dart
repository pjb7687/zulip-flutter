/// [Uri.origin] for any link: Dart's throws for one that isn't http or
/// https with a host, like a mailto: link or a relative #narrow/ link in a
/// message.
extension UriOrigin on Uri {
  /// The origin, like https://chat.example.com; null for a link without one.
  String? get originOrNull =>
      (scheme == 'http' || scheme == 'https') && host.isNotEmpty
      ? origin
      : null;
}
