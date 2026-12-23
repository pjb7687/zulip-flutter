import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../api/http_client.dart';

/// Like [NetworkImage], but loads through [sharedHttpClient]
/// so images share the app's one HTTP/2 connection
/// instead of opening their own.
@immutable
class SharedNetworkImage extends ImageProvider<SharedNetworkImage> {
  const SharedNetworkImage(this.url, {this.headers});

  final String url;
  final Map<String, String>? headers;

  @override
  Future<SharedNetworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<SharedNetworkImage>(this);

  @override
  ImageStreamCompleter loadImage(SharedNetworkImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: _load(key, decode),
        scale: 1.0,
        debugLabel: key.url,
        informationCollector: () => [DiagnosticsProperty<ImageProvider>('Image provider', this)],
      );

  Future<ui.Codec> _load(SharedNetworkImage key, ImageDecoderCallback decode) async {
    try {
      final uri = Uri.parse(key.url);
      final response = await sharedHttpClient.get(uri, headers: key.headers);
      if (response.statusCode != 200) {
        throw NetworkImageLoadException(statusCode: response.statusCode, uri: uri);
      }
      if (response.bodyBytes.isEmpty) throw StateError('Empty image: $uri');
      return await decode(await ui.ImmutableBuffer.fromUint8List(response.bodyBytes));
    } catch (_) {
      // Let a later build try again, as NetworkImage does.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is SharedNetworkImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  String toString() => 'SharedNetworkImage("$url")';
}

/// A drop-in for [Image.network] that loads through [SharedNetworkImage].
Widget networkImage(
  String src, {
  Map<String, String>? headers,
  double? width,
  double? height,
  BoxFit? fit,
  ImageFrameBuilder? frameBuilder,
  ImageErrorWidgetBuilder? errorBuilder,
}) =>
    Image(
      image: SharedNetworkImage(src, headers: headers),
      width: width,
      height: height,
      fit: fit,
      frameBuilder: frameBuilder,
      errorBuilder: errorBuilder,
    );
