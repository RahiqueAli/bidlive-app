// lib/presentation/widgets/auction_card.dart

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import '../../domain/entities/auction_entity.dart';
import '../../core/theme/app_theme.dart';
import 'countdown_timer.dart';

class AuctionCard extends StatelessWidget {
  final AuctionEntity auction;
  final int index;

  const AuctionCard({super.key, required this.auction, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);

    return GestureDetector(
      onTap: () => context.push('/auction/${auction.auctionId}'),
      child: Hero(
        tag: 'auction_${auction.auctionId}',
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 12, offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    child: CachedNetworkImage(
                      imageUrl: auction.thumbnailUrl,
                      height: 160,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        height: 160,
                        color: Colors.grey[200],
                        child: const Icon(Icons.image_outlined, color: Colors.grey),
                      ),
                      errorWidget: (_, __, ___) => Container(
                        height: 160,
                        color: Colors.grey[200],
                        child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
                      ),
                    ),
                  ),
                  // Status badge
                  Positioned(
                    top: 10, left: 10,
                    child: _StatusBadge(status: auction.status),
                  ),
                  // Bid count
                  Positioned(
                    top: 10, right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.gavel, color: Colors.white, size: 12),
                          const SizedBox(width: 4),
                          Text('${auction.bidCount}',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      auction.title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 14),
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Current bid',
                                style: Theme.of(context).textTheme.bodySmall),
                            Text(
                              currency.format(auction.currentBid),
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: AppTheme.primaryOrange, fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        if (auction.isLive)
                          CountdownTimer(endTime: auction.endTime, compact: true),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(delay: Duration(milliseconds: index * 80)).slideY(begin: 0.1);
  }
}

class _StatusBadge extends StatelessWidget {
  final AuctionStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    String label;
    switch (status) {
      case AuctionStatus.live:
        color = AppTheme.error; label = '● LIVE'; break;
      case AuctionStatus.scheduled:
        color = AppTheme.warning; label = '⏰ UPCOMING'; break;
      case AuctionStatus.ended:
        color = Colors.grey; label = 'ENDED'; break;
      case AuctionStatus.cancelled:
        color = Colors.grey; label = 'CANCELLED'; break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: const TextStyle(
              color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
    );
  }
}

