import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:shimmer/shimmer.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import '../../../core/theme.dart';
import 'fullscreen_image_viewer.dart';

export 'fullscreen_image_viewer.dart'
    show ProductImage, imagesFromApi, productImageSemanticsLabel;

/// Swipeable 1:1 product image carousel for Medicine Details (C1).
///
/// Supports 0, 1, or 2–8 images (caps longer lists at 8), caches network
/// images with shimmer placeholders, precaches adjacent slides, and opens
/// [FullscreenImageViewer] with a synchronized [Hero] transition.
class ProductImageCarousel extends StatefulWidget {
  final String productId;
  final String productName;
  final List<ProductImage> images;
  final double viewportFraction;
  final BorderRadius borderRadius;

  const ProductImageCarousel({
    super.key,
    required this.productId,
    required this.productName,
    required this.images,
    this.viewportFraction = 1.0,
    this.borderRadius = const BorderRadius.vertical(top: Radius.circular(16)),
  });

  @override
  State<ProductImageCarousel> createState() => _ProductImageCarouselState();
}

class _ProductImageCarouselState extends State<ProductImageCarousel> {
  late final PageController _page =
      PageController(viewportFraction: widget.viewportFraction);
  int _index = 0;

  List<ProductImage> get _cappedImages => widget.images.length > 8
      ? widget.images.sublist(0, 8)
      : widget.images;

  String _heroTag(int i) => 'product-${widget.productId}-image-$i';

  int _cacheWidth(BuildContext context) =>
      (MediaQuery.sizeOf(context).width *
              widget.viewportFraction *
              MediaQuery.devicePixelRatioOf(context))
          .round()
          .clamp(1, 2048);

  ImageProvider _provider(BuildContext context, ProductImage img) {
    if (img.isAsset) {
      return AssetImage(img.url);
    }
    return ResizeImage.resizeIfNeeded(
      _cacheWidth(context),
      null,
      CachedNetworkImageProvider(img.url),
    );
  }

  void _precacheAround(int i) {
    final imgs = _cappedImages;
    for (final j in [i - 1, i + 1]) {
      if (j >= 0 && j < imgs.length) {
        precacheImage(_provider(context, imgs[j]), context);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cappedImages.isNotEmpty) {
      _precacheAround(_index.clamp(0, _cappedImages.length - 1));
    }
  }

  void _onPageChanged(int i) {
    setState(() => _index = i);
    _precacheAround(i);
    final imgs = _cappedImages;
    SemanticsService.sendAnnouncement(
      View.of(context),
      productImageSemanticsLabel(
        imgs[i],
        i,
        imgs.length,
        widget.productName,
      ),
      Directionality.of(context),
    );
  }

  void _openViewer(int i) {
    final imgs = _cappedImages;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    Navigator.of(context).push<int>(
      PageRouteBuilder<int>(
        opaque: false,
        transitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 250),
        reverseTransitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => FullscreenImageViewer(
          images: imgs,
          productName: widget.productName,
          initialIndex: i,
          heroTagFor: _heroTag,
          onPageChanged: (j) {
            if (_page.hasClients) _page.jumpToPage(j);
          },
        ),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Widget _buildSlideImage(BuildContext context, ProductImage img) {
    if (img.isAsset) {
      return Image.asset(
        img.url,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const _ImageError(),
      );
    }
    return CachedNetworkImage(
      imageUrl: img.url,
      fit: BoxFit.contain,
      memCacheWidth: _cacheWidth(context),
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => const _ImageShimmer(),
      errorWidget: (_, _, _) => const _ImageError(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imgs = _cappedImages;
    final n = imgs.length;

    if (n == 0) {
      return ClipRRect(
        borderRadius: widget.borderRadius,
        child: const _NoImagePlaceholder(),
      );
    }

    final safeIndex = _index.clamp(0, n - 1);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: widget.borderRadius,
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              children: [
                PageView.builder(
                  controller: _page,
                  itemCount: n,
                  physics: n > 1
                      ? const PageScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, i) {
                    final img = imgs[i];
                    return Semantics(
                      button: true,
                      image: true,
                      label: productImageSemanticsLabel(
                        img,
                        i,
                        n,
                        widget.productName,
                      ),
                      onTapHint: 'open zoom view',
                      child: GestureDetector(
                        onTap: () => _openViewer(i),
                        child: Container(
                          color: Colors.white,
                          padding: const EdgeInsets.all(16),
                          child: Hero(
                            tag: _heroTag(i),
                            child: _buildSlideImage(context, img),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (n > 1)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: ExcludeSemantics(
                      child: _CounterChip(text: '${safeIndex + 1}/$n'),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (n > 1) ...[
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: SmoothPageIndicator(
              controller: _page,
              count: n,
              effect: const WormEffect(
                dotWidth: 8,
                dotHeight: 8,
                spacing: 6,
                activeDotColor: AppTheme.primary,
                dotColor: Color(0xFFCBD5DA),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CounterChip extends StatelessWidget {
  final String text;
  const _CounterChip({required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x99000000),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _ImageShimmer extends StatelessWidget {
  const _ImageShimmer();

  @override
  Widget build(BuildContext context) => Shimmer.fromColors(
        baseColor: const Color(0xFFE9EEF1),
        highlightColor: const Color(0xFFF7F9FA),
        child: Container(color: Colors.white),
      );
}

class _ImageError extends StatelessWidget {
  const _ImageError();

  @override
  Widget build(BuildContext context) => const Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: 48,
          color: Color(0xFF8A97A0),
          semanticLabel: 'Image could not be loaded',
        ),
      );
}

class _NoImagePlaceholder extends StatelessWidget {
  const _NoImagePlaceholder();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'No product image available',
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            color: Colors.white,
            alignment: Alignment.center,
            child: const ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.medication_outlined,
                    size: 56,
                    color: Color(0xFF8A97A0),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Image not available',
                    style: TextStyle(
                      fontSize: 13,
                      color: Color(0xFF5B6770),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
