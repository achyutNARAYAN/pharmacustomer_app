import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

/// Value object representing a single product image slide.
class ProductImage {
  final String url;
  final String? alt;

  const ProductImage({
    required this.url,
    this.alt,
  });

  bool get isAsset => url.startsWith('assets/');
}

/// Builds a capped list (max 8) of [ProductImage] entries from API arrays.
List<ProductImage> imagesFromApi(
  List<String> urls, [
  List<String?>? alts,
]) {
  final result = <ProductImage>[];
  for (var i = 0; i < urls.length && result.length < 8; i++) {
    final trimmed = urls[i].trim();
    if (trimmed.isEmpty) continue;
    final alt = (alts != null && i < alts.length) ? alts[i]?.trim() : null;
    result.add(
      ProductImage(
        url: trimmed,
        alt: (alt != null && alt.isNotEmpty) ? alt : null,
      ),
    );
  }
  return result;
}

/// Shared accessible label format for carousel slides and zoom viewer pages.
String productImageSemanticsLabel(
  ProductImage img,
  int index,
  int total,
  String productName,
) =>
    '${img.alt ?? productName}, image ${index + 1} of $total';

/// Fullscreen black-background image zoom viewer (C2).
///
/// Built purely on Flutter's [PageView] and [InteractiveViewer] with zero extra
/// dependencies:
/// - Pinch zoom clamped between 1x and 4x
/// - Double-tap zooms to 2.5x centered on the tap point (second tap resets)
/// - Pan while zoomed disables horizontal paging
/// - Vertical swipe-down at 1x dismisses with fading background & chrome
/// - Light status-bar icons while open; pops returning the active index
class FullscreenImageViewer extends StatefulWidget {
  final List<ProductImage> images;
  final String productName;
  final int initialIndex;
  final String Function(int index) heroTagFor;
  final ValueChanged<int>? onPageChanged;

  const FullscreenImageViewer({
    super.key,
    required this.images,
    required this.productName,
    required this.initialIndex,
    required this.heroTagFor,
    this.onPageChanged,
  });

  @override
  State<FullscreenImageViewer> createState() => _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends State<FullscreenImageViewer>
    with SingleTickerProviderStateMixin {
  static const double _maxScale = 4.0;
  static const double _doubleTapScale = 2.5;
  static const double _dismissDistance = 120;
  static const double _dismissVelocity = 800;

  late final PageController _pages =
      PageController(initialPage: widget.initialIndex);
  late final List<TransformationController> _tx =
      List.generate(widget.images.length, (_) => TransformationController());
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<Matrix4>? _zoom;

  late int _index = widget.initialIndex;
  bool _zoomed = false;
  double _dragDy = 0;
  Offset _tapPos = Offset.zero;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (_zoom != null) _tx[_index].value = _zoom!.value;
    });
    for (final t in _tx) {
      t.addListener(_onTransform);
    }
  }

  void _onTransform() {
    final z = _tx[_index].value.getMaxScaleOnAxis() > 1.01;
    if (z != _zoomed) setState(() => _zoomed = z);
  }

  void _animateTo(Matrix4 target) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _tx[_index].value = target;
      return;
    }
    _zoom = Matrix4Tween(begin: _tx[_index].value, end: target)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOut));
    _anim.forward(from: 0);
  }

  void _zoomToCenter() {
    final size = MediaQuery.sizeOf(context);
    final center = Offset(size.width / 2, size.height / 2);
    const s = _doubleTapScale;
    _animateTo(
      Matrix4.diagonal3Values(s, s, 1)
        ..setTranslationRaw(-center.dx * (s - 1), -center.dy * (s - 1), 0),
    );
  }

  void _resetZoom() => _animateTo(Matrix4.identity());

  void _onDoubleTap() {
    if (_zoomed) {
      _resetZoom();
      return;
    }
    const s = _doubleTapScale;
    _animateTo(
      Matrix4.diagonal3Values(s, s, 1)
        ..setTranslationRaw(-_tapPos.dx * (s - 1), -_tapPos.dy * (s - 1), 0),
    );
  }

  void _precacheAround(int i) {
    for (final j in [i - 1, i + 1]) {
      if (j >= 0 && j < widget.images.length) {
        final img = widget.images[j];
        final ImageProvider provider = img.isAsset
            ? AssetImage(img.url)
            : CachedNetworkImageProvider(img.url);
        precacheImage(provider, context);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.images.isNotEmpty) {
      _precacheAround(_index.clamp(0, widget.images.length - 1));
    }
  }

  void _onPageChanged(int i) {
    _tx[_index].value = Matrix4.identity();
    setState(() {
      _index = i;
      _zoomed = false;
    });
    _precacheAround(i);
    widget.onPageChanged?.call(i);
    SemanticsService.sendAnnouncement(
      View.of(context),
      productImageSemanticsLabel(
        widget.images[i],
        i,
        widget.images.length,
        widget.productName,
      ),
      Directionality.of(context),
    );
  }

  void _close() => Navigator.of(context).pop(_index);

  @override
  void dispose() {
    _anim.dispose();
    _pages.dispose();
    for (final t in _tx) {
      t.removeListener(_onTransform);
      t.dispose();
    }
    super.dispose();
  }

  Widget _buildImage(ProductImage img) {
    if (img.isAsset) {
      return Image.asset(
        img.url,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Icon(
          Icons.broken_image_outlined,
          size: 48,
          color: Colors.white54,
        ),
      );
    }
    return CachedNetworkImage(
      imageUrl: img.url,
      fit: BoxFit.contain,
      placeholder: (_, _) => const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white70,
          ),
        ),
      ),
      errorWidget: (_, _, _) => const Icon(
        Icons.broken_image_outlined,
        size: 48,
        color: Colors.white54,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.images.length;
    final bgOpacity = (1 - _dragDy.abs() / 400).clamp(0.0, 1.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Color.fromRGBO(0, 0, 0, bgOpacity),
        body: Stack(
          children: [
            GestureDetector(
              onVerticalDragUpdate: _zoomed
                  ? null
                  : (d) => setState(
                        () => _dragDy = (_dragDy + d.delta.dy).clamp(0.0, 400.0),
                      ),
              onVerticalDragEnd: _zoomed
                  ? null
                  : (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (_dragDy > _dismissDistance || v > _dismissVelocity) {
                        _close();
                      } else {
                        setState(() => _dragDy = 0);
                      }
                    },
              child: Transform.translate(
                offset: Offset(0, _dragDy),
                child: PageView.builder(
                  controller: _pages,
                  itemCount: n,
                  physics: _zoomed
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, i) {
                    final img = widget.images[i];
                    return Semantics(
                      image: true,
                      label: productImageSemanticsLabel(
                        img,
                        i,
                        n,
                        widget.productName,
                      ),
                      customSemanticsActions: {
                        const CustomSemanticsAction(label: 'Zoom in'):
                            _zoomToCenter,
                        const CustomSemanticsAction(label: 'Reset zoom'):
                            _resetZoom,
                      },
                      child: GestureDetector(
                        onDoubleTapDown: (d) => _tapPos = d.localPosition,
                        onDoubleTap: _onDoubleTap,
                        child: InteractiveViewer(
                          transformationController: _tx[i],
                          minScale: 1,
                          maxScale: _maxScale,
                          panEnabled: _zoomed,
                          child: Center(
                            child: Hero(
                              tag: widget.heroTagFor(i),
                              child: _buildImage(img),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SafeArea(
              child: Opacity(
                opacity: bgOpacity,
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: 'Close image viewer',
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: _close,
                    ),
                    const Spacer(),
                    if (n > 1)
                      Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: ExcludeSemantics(
                          child: Text(
                            '${_index + 1}/$n',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
