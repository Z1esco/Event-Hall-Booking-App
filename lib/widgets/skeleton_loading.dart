// ===========================================================================
// Skeleton / Shimmer loading widgets
// - Zero-dependency shimmer effect using Flutter's built-in AnimationController
// - Reusable building blocks for page-level loading states
// ===========================================================================

import 'package:flutter/material.dart';

// ─── Core shimmer wrapper ───────────────────────────────────────────────────

/// Custom Skeleton UI Engine
/// A custom shimmer loading engine using Flutter's built-in AnimationController
/// to avoid bulky third-party dependencies, improving app size and perceived performance.
class ShimmerLoading extends StatefulWidget {
  final Widget child;
  const ShimmerLoading({super.key, required this.child});

  @override
  State<ShimmerLoading> createState() => _ShimmerLoadingState();
}

class _ShimmerLoadingState extends State<ShimmerLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ShaderMask(
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Color(0xFFEBEBEB),
                Color(0xFFF5F5F5),
                Color(0xFFEBEBEB),
              ],
              stops: [
                _controller.value - 0.3,
                _controller.value,
                _controller.value + 0.3,
              ],
            ).createShader(bounds);
          },
          blendMode: BlendMode.srcATop,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

// ─── Primitive skeleton shapes ──────────────────────────────────────────────

/// Rounded rectangle placeholder (for text lines, images, chips, etc.).
class SkeletonBox extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;

  const SkeletonBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 8.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE0E0E0),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Circle placeholder (for avatars, icons, etc.).
class SkeletonCircle extends StatelessWidget {
  final double size;

  const SkeletonCircle({super.key, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0xFFE0E0E0),
        shape: BoxShape.circle,
      ),
    );
  }
}

// ─── Composite skeleton cards ───────────────────────────────────────────────

/// Skeleton for a single hall card as shown on the Home page.
/// Mimics: image (180h) → title + price row → location row.
class SkeletonHallCard extends StatelessWidget {
  const SkeletonHallCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20.0),
      child: Material(
        elevation: 2.0,
        borderRadius: BorderRadius.circular(12),
        color: Colors.white,
        child: Container(
          padding: const EdgeInsets.all(12.0),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image placeholder
              SkeletonBox(
                width: double.infinity,
                height: 180,
                borderRadius: 10,
              ),
              SizedBox(height: 10.0),
              // Title + price row
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SkeletonBox(width: 160, height: 22),
                    SkeletonBox(width: 80, height: 22),
                  ],
                ),
              ),
              SizedBox(height: 8.0),
              // Location row
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4.0),
                child: Row(
                  children: [
                    SkeletonCircle(size: 18),
                    SizedBox(width: 5.0),
                    SkeletonBox(width: 120, height: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Skeleton for the Home page's full loading state.
/// Shows: greeting line, search bar, categories row, hall cards.
class SkeletonHomePage extends StatelessWidget {
  const SkeletonHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Location row
          const Row(
            children: [
              SkeletonCircle(size: 22),
              SizedBox(width: 5),
              SkeletonBox(width: 100, height: 18),
            ],
          ),
          const SizedBox(height: 25),
          // Greeting
          const SkeletonBox(width: 200, height: 32),
          const SizedBox(height: 20),
          // Search bar
          const SkeletonBox(
            width: double.infinity,
            height: 48,
            borderRadius: 24,
          ),
          const SizedBox(height: 25),
          // "Categories" label
          const SkeletonBox(width: 100, height: 20),
          const SizedBox(height: 15),
          // Category cards row
          SizedBox(
            height: 100,
            child: Row(
              children: List.generate(
                4,
                (i) => Padding(
                  padding: EdgeInsets.only(right: i < 3 ? 12 : 0),
                  child: const SkeletonBox(
                      width: 82, height: 100, borderRadius: 18),
                ),
              ),
            ),
          ),
          const SizedBox(height: 25),
          // "Available Halls" label
          const SkeletonBox(width: 140, height: 20),
          const SizedBox(height: 10),
          // Hall cards
          const SkeletonHallCard(),
          const SkeletonHallCard(),
        ],
      ),
    );
  }
}

/// Skeleton for a hall list item used in the "All Halls" inline widget.
class SkeletonHallList extends StatelessWidget {
  final int count;
  const SkeletonHallList({super.key, this.count = 3});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: Column(
        children: List.generate(
          count,
          (_) => const SkeletonHallCard(),
        ),
      ),
    );
  }
}

/// Skeleton for the categories event page list items.
class SkeletonCategoryCard extends StatelessWidget {
  const SkeletonCategoryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image placeholder
          ClipRRect(
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
            child: SkeletonBox(
              width: double.infinity,
              height: 200,
              borderRadius: 0,
            ),
          ),
          Padding(
            padding: EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 180, height: 22),
                SizedBox(height: 8),
                Row(
                  children: [
                    SkeletonCircle(size: 18),
                    SizedBox(width: 5),
                    SkeletonBox(width: 130, height: 16),
                  ],
                ),
                SizedBox(height: 8),
                SkeletonBox(width: 80, height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton for categories event listing page.
class SkeletonCategoryList extends StatelessWidget {
  final int count;
  const SkeletonCategoryList({super.key, this.count = 3});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: Column(
        children: List.generate(count, (_) => const SkeletonCategoryCard()),
      ),
    );
  }
}

/// Skeleton for the booking request card on MyRequests page.
class SkeletonBookingRequestCard extends StatelessWidget {
  const SkeletonBookingRequestCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            child: SkeletonBox(
              width: double.infinity,
              height: 150,
              borderRadius: 0,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SkeletonBox(width: 160, height: 18),
                    SkeletonBox(width: 70, height: 24, borderRadius: 999),
                  ],
                ),
                const SizedBox(height: 16),
                // Info rows
                ...List.generate(
                    3,
                    (_) => const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              SkeletonCircle(size: 18),
                              SizedBox(width: 8),
                              SkeletonBox(width: 60, height: 14),
                              SizedBox(width: 8),
                              SkeletonBox(width: 80, height: 14),
                            ],
                          ),
                        )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton for MyRequests page loading state.
class SkeletonBookingRequestsList extends StatelessWidget {
  final int count;
  const SkeletonBookingRequestsList({super.key, this.count = 3});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          children:
              List.generate(count, (_) => const SkeletonBookingRequestCard()),
        ),
      ),
    );
  }
}

/// Skeleton for the Host Dashboard loading state.
class SkeletonHostDashboard extends StatelessWidget {
  const SkeletonHostDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title
            const SkeletonBox(width: 60, height: 28),
            const SizedBox(height: 12),
            // "Overview" label
            const SkeletonBox(width: 100, height: 24),
            const SizedBox(height: 20),
            // Stat cards row
            const Row(
              children: [
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 120,
                    borderRadius: 15,
                  ),
                ),
                SizedBox(width: 15),
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 120,
                    borderRadius: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            const Row(
              children: [
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 120,
                    borderRadius: 15,
                  ),
                ),
                SizedBox(width: 15),
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 120,
                    borderRadius: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),
            // "Quick Actions" label
            const SkeletonBox(width: 130, height: 20),
            const SizedBox(height: 15),
            // Action buttons
            const SkeletonBox(
              width: double.infinity,
              height: 70,
              borderRadius: 12,
            ),
            const SizedBox(height: 10),
            const SkeletonBox(
              width: double.infinity,
              height: 70,
              borderRadius: 12,
            ),
            const SizedBox(height: 30),
            // "Recent Activity" label
            const SkeletonBox(width: 140, height: 20),
            const SizedBox(height: 15),
            // Activity items
            ...List.generate(
              3,
              (_) => const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: SkeletonBox(
                  width: double.infinity,
                  height: 60,
                  borderRadius: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton for the Profile page full-page loading state.
class SkeletonProfilePage extends StatelessWidget {
  const SkeletonProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 60, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // "Account" title
            const SkeletonBox(width: 100, height: 26),
            const SizedBox(height: 20),
            // Profile header card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: const Column(
                children: [
                  Row(
                    children: [
                      SkeletonCircle(size: 72),
                      SizedBox(width: 18),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(width: 140, height: 22),
                          SizedBox(height: 6),
                          SkeletonBox(width: 50, height: 14),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SkeletonBox(width: 60, height: 36),
                      SkeletonBox(width: 60, height: 36),
                      SkeletonBox(width: 80, height: 36),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Coming soon / menu cards
            const Row(
              children: [
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 80,
                    borderRadius: 18,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    height: 80,
                    borderRadius: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Become host card
            const SkeletonBox(
              width: double.infinity,
              height: 100,
              borderRadius: 24,
            ),
            const SizedBox(height: 12),
            // Menu items
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: List.generate(
                  4,
                  (_) => const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        SkeletonCircle(size: 22),
                        SizedBox(width: 14),
                        SkeletonBox(width: 140, height: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton for the inbox / messages loading state.
class SkeletonInboxList extends StatelessWidget {
  final int count;
  const SkeletonInboxList({super.key, this.count = 5});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: Column(
        children: List.generate(
          count,
          (_) => const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                SkeletonCircle(size: 48),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 140, height: 16),
                      SizedBox(height: 6),
                      SkeletonBox(width: 200, height: 14),
                    ],
                  ),
                ),
                SkeletonBox(width: 40, height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
