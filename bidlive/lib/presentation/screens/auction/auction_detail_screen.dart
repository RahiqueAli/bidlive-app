// lib/presentation/screens/auction/auction_detail_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/auction_entity.dart';
import '../../providers/app_providers.dart';
import '../../../core/services/notification_service.dart';
import '../../widgets/countdown_timer.dart';
import '../../widgets/primary_button.dart';

class AuctionDetailScreen extends ConsumerStatefulWidget {
  final String auctionId;
  const AuctionDetailScreen({super.key, required this.auctionId});

  @override
  ConsumerState<AuctionDetailScreen> createState() => _AuctionDetailScreenState();
}

class _AuctionDetailScreenState extends ConsumerState<AuctionDetailScreen> {
  int _currentImageIndex = 0;
  bool _isInWatchlist = false;

  @override
  void initState() {
    super.initState();
    _loadWatchlistState();
  }

  Future<void> _loadWatchlistState() async {
    final saved = await ref
        .read(auctionRepositoryProvider)
        .isInWatchlist(widget.auctionId);
    if (mounted) {
      setState(() => _isInWatchlist = saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auctionAsync = ref.watch(auctionDetailProvider(widget.auctionId));
    final bidsAsync = ref.watch(auctionBidsProvider(widget.auctionId));
    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);

    return Scaffold(
      body: auctionAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (auction) => CustomScrollView(
          slivers: [
            // Image gallery app bar
            SliverAppBar(
              expandedHeight: 320,
              pinned: true,
              actions: [
                IconButton(
                  icon: Icon(
                    _isInWatchlist ? Icons.favorite : Icons.favorite_outline,
                    color: _isInWatchlist ? AppTheme.error : null,
                  ),
                  onPressed: _toggleWatchlist,
                ),
                IconButton(
                  icon: const Icon(Icons.share_outlined),
                  onPressed: _shareAuction,
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: Stack(
                  children: [
                    PageView.builder(
                      itemCount: auction.images.length,
                      onPageChanged: (i) =>
                          setState(() => _currentImageIndex = i),
                      itemBuilder: (_, i) => CachedNetworkImage(
                        imageUrl: auction.images[i],
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(color: Colors.grey[200]),
                        errorWidget: (_, __, ___) =>
                            Container(color: Colors.grey[200],
                                child: const Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                    // Image indicator dots
                    if (auction.images.length > 1)
                      Positioned(
                        bottom: 16, left: 0, right: 0,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(auction.images.length, (i) =>
                            Container(
                              width: _currentImageIndex == i ? 20 : 8,
                              height: 8,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: _currentImageIndex == i
                                    ? Colors.white
                                    : Colors.white54,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Auction content
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Category + condition chips
                    Wrap(
                      spacing: 8,
                      children: [
                        _Chip(label: auction.category, color: AppTheme.primaryOrange),
                        _Chip(label: auction.conditionLabel, color: Colors.blue),
                      ],
                    ).animate().fadeIn(duration: 300.ms),

                    const SizedBox(height: 12),
                    Hero(
                      tag: 'auction_title_${auction.auctionId}',
                      child: Text(auction.title,
                          style: Theme.of(context).textTheme.headlineLarge),
                    ).animate().fadeIn(delay: 50.ms),

                    const SizedBox(height: 20),

                    // Bid info card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.primaryOrange.withOpacity(0.1),
                            AppTheme.primaryOrange.withOpacity(0.05),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: AppTheme.primaryOrange.withOpacity(0.2)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Current bid',
                                    style: Theme.of(context).textTheme.bodySmall),
                                Text(
                                  currency.format(auction.currentBid),
                                  style: Theme.of(context).textTheme.displayMedium?.copyWith(
                                    color: AppTheme.primaryOrange,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (auction.currentBidderName != null)
                                  Text('by ${auction.currentBidderName}',
                                      style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('${auction.bidCount} bids',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 8),
                              if (auction.isLive)
                                CountdownTimer(endTime: auction.endTime),
                            ],
                          ),
                        ],
                      ),
                    ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.1),

                    const SizedBox(height: 20),

                    // Description
                    Text('Description',
                        style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 8),
                    Text(auction.description,
                        style: Theme.of(context).textTheme.bodyLarge),

                    const SizedBox(height: 20),

                    // Auction details
                    _DetailRow(
                      icon: Icons.person_outline,
                      label: 'Seller',
                      value: auction.sellerName,
                    ),
                    if (auction.location != null)
                      _DetailRow(
                        icon: Icons.location_on_outlined,
                        label: 'Location',
                        value: auction.location!,
                      ),
                    _DetailRow(
                      icon: Icons.schedule_outlined,
                      label: 'Ends',
                      value: DateFormat('MMM d, y • h:mm a').format(auction.endTime),
                    ),
                    if (auction.buyItNowPrice != null)
                      _DetailRow(
                        icon: Icons.bolt_outlined,
                        label: 'Buy It Now',
                        value: currency.format(auction.buyItNowPrice),
                        valueColor: AppTheme.success,
                      ),

                    const SizedBox(height: 24),

                    // Bid history
                    Text('Bid History',
                        style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 12),
                    bidsAsync.when(
                      loading: () => const Center(
                          child: CircularProgressIndicator()),
                      error: (_, __) =>
                          const Text('Failed to load bids'),
                      data: (bids) => bids.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text('No bids yet. Be the first!'),
                            )
                          : Column(
                              children: bids.take(10).toList().asMap().entries
                                  .map((e) => _BidRow(bid: e.value, index: e.key))
                                  .toList(),
                            ),
                    ),

                    const SizedBox(height: 100), // Bottom padding for the fixed button
                  ],
                ),
              ),
            ),
          ],
        ),
      ),

      // Fixed place bid / restart button
      bottomNavigationBar: auctionAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        data: (auction) {
          final currentUser = ref.watch(currentUserProvider).value;
          final isSeller = currentUser?.uid == auction.sellerId;

          if (auction.isLive && !isSeller) {
            return Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 16, offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: 'Place Bid — min ${NumberFormat.currency(symbol: '\$', decimalDigits: 0).format(auction.currentBid + 1)}',
                      onPressed: () => _showBidSheet(context, auction),
                      isFullWidth: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Set Auto-Bid',
                    onPressed: () => _showAutoBidSheet(context, auction),
                    icon: const Icon(Icons.smart_toy_outlined),
                    style: IconButton.styleFrom(
                      side: const BorderSide(color: AppTheme.primaryOrange),
                      foregroundColor: AppTheme.primaryOrange,
                      padding: const EdgeInsets.all(14),
                    ),
                  ),
                  if (auction.buyItNowPrice != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => _confirmBuyNow(
                        context,
                        auction,
                        currentUser?.walletBalance ?? 0.0,
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppTheme.success),
                        foregroundColor: AppTheme.success,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 14),
                      ),
                      child: const Text('Buy Now'),
                    ),
                  ],
                ],
              ),
            );
          } else if (auction.hasEnded && isSeller) {
            return Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 16, offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: PrimaryButton(
                label: 'Restart Auction',
                onPressed: () => _showRestartSheet(context, auction),
                isFullWidth: true,
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  void _toggleWatchlist() async {
    final repo = ref.read(auctionRepositoryProvider);
    setState(() => _isInWatchlist = !_isInWatchlist);
    if (_isInWatchlist) {
      await repo.addToWatchlist(widget.auctionId);
    } else {
      await repo.removeFromWatchlist(widget.auctionId);
    }
    ref.invalidate(watchlistProvider);
  }

  void _shareAuction() async {
    await Clipboard.setData(
      ClipboardData(text: 'bidlive://auction/${widget.auctionId}'),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Auction link copied to clipboard!')),
      );
    }
  }

  Future<void> _confirmBuyNow(
      BuildContext context, AuctionEntity auction, double walletBalance) async {
    final buyPrice = auction.buyItNowPrice ?? 0.0;
    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);

    if (buyPrice > walletBalance) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Insufficient wallet balance to buy now. Redirecting...'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
        ),
      );
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (context.mounted) {
          context.push('/wallet');
        }
      });
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Purchase'),
        content: Text(
          'Buy "${auction.title}" immediately for ${currency.format(buyPrice)}? '
          'This amount will be deducted from your wallet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Buy Now'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final result =
        await ref.read(auctionRepositoryProvider).buyNow(auction.auctionId);
    if (!mounted) return;

    result.fold(
      (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(f.message), backgroundColor: AppTheme.error),
      ),
      (_) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Purchased "${auction.title}" for ${currency.format(buyPrice)}! 🎉'),
          backgroundColor: AppTheme.success,
        ),
      ),
    );
  }

  void _showAutoBidSheet(BuildContext context, AuctionEntity auction) {
    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);
    final minMax = auction.currentBid + 5;
    final controller = TextEditingController(text: minMax.toStringAsFixed(0));
    bool isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Set Auto-Bid Limit',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'We will automatically counter-bid in \$1 increments up to your maximum limit.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: controller,
                keyboardType: TextInputType.number,
                autofocus: true,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: AppTheme.primaryOrange),
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  helperText:
                      'Must be above current bid (${currency.format(auction.currentBid)})',
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          final maxAmount =
                              double.tryParse(controller.text) ?? 0;
                          if (maxAmount <= auction.currentBid) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Max auto-bid must exceed ${currency.format(auction.currentBid)}'),
                                backgroundColor: AppTheme.error,
                              ),
                            );
                            return;
                          }
                          setModalState(() => isLoading = true);
                          final result = await ref
                              .read(auctionRepositoryProvider)
                              .setAutoBid(auction.auctionId, maxAmount);
                          setModalState(() => isLoading = false);
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          result.fold(
                            (f) => ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(f.message),
                                  backgroundColor: AppTheme.error),
                            ),
                            (_) => ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Auto-bid active up to ${currency.format(maxAmount)}!'),
                                backgroundColor: AppTheme.success,
                              ),
                            ),
                          );
                        },
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text('Activate Auto-Bid'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBidSheet(BuildContext context, AuctionEntity auction) {
    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);
    final minBid = auction.currentBid + 1;
    final controller = TextEditingController(text: minBid.toStringAsFixed(0));
    bool isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Place Your Bid',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text('Current bid: ${currency.format(auction.currentBid)}',
                  style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 20),
              TextFormField(
                controller: controller,
                keyboardType: TextInputType.number,
                autofocus: true,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: AppTheme.primaryOrange),
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  prefixStyle: Theme.of(context).textTheme.headlineLarge
                      ?.copyWith(color: AppTheme.primaryOrange),
                  hintText: minBid.toStringAsFixed(0),
                  helperText: 'Minimum bid: ${currency.format(minBid)}',
                ),
              ),
              const SizedBox(height: 20),

              // Quick bid increments
              Wrap(
                spacing: 8,
                children: [minBid, minBid + 5, minBid + 10, minBid + 25]
                    .map((amount) => ActionChip(
                          label: Text(currency.format(amount)),
                          onPressed: () =>
                              controller.text = amount.toStringAsFixed(0),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          final amount =
                              double.tryParse(controller.text) ?? 0;
                          if (amount < minBid) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Minimum bid is ${currency.format(minBid)}'),
                                backgroundColor: AppTheme.error,
                              ),
                            );
                            return;
                          }
                          if (amount > 1000000000) { // $1B cap
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Bid amount is too high.'),
                                backgroundColor: AppTheme.error,
                              ),
                            );
                            return;
                          }

                          // Check user's wallet balance
                          final currentUser = ref.read(currentUserProvider).value;
                          final walletBalance = currentUser?.walletBalance ?? 0.0;
                          if (amount > walletBalance) {
                            Navigator.pop(ctx); // Close the bottom sheet
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Insufficient wallet balance. Redirecting to wallet & payments...'),
                                backgroundColor: AppTheme.warning,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                            Future.delayed(const Duration(milliseconds: 1200), () {
                              if (context.mounted) {
                                context.push('/wallet');
                              }
                            });
                            return;
                          }

                          setModalState(() => isLoading = true);
                          final result = await ref
                              .read(auctionRepositoryProvider)
                              .placeBid(auction.auctionId, amount);
                          setModalState(() => isLoading = false);

                          result.fold(
                            (f) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(f.message),
                                  backgroundColor: AppTheme.error,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            (_) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Bid of ${currency.format(amount)} placed! 🎉'),
                                  backgroundColor: AppTheme.success,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              
                              // Trigger Local Notification
                              NotificationService().showBidNotification(
                                amount: amount,
                                auctionTitle: auction.title,
                              );
                            },
                          );
                        },
                  child: isLoading
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text('Confirm Bid'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  void _showRestartSheet(BuildContext context, AuctionEntity auction) {
    bool isLoading = false;
    int selectedDays = 3;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Restart Auction',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 12),
              Text('How long should the auction run?',
                  style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 16),
              
              Wrap(
                spacing: 8,
                children: [1, 3, 5, 7].map((days) => ChoiceChip(
                  label: Text('$days Days'),
                  selected: selectedDays == days,
                  onSelected: (selected) {
                    if (selected) setModalState(() => selectedDays = days);
                  },
                )).toList(),
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          setModalState(() => isLoading = true);
                          final result = await ref
                              .read(auctionRepositoryProvider)
                              .restartAuction(auction.auctionId, Duration(days: selectedDays));
                          setModalState(() => isLoading = false);

                          result.fold(
                            (f) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(f.message),
                                  backgroundColor: AppTheme.error,
                                ),
                              );
                            },
                            (_) {
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Auction restarted successfully!'),
                                  backgroundColor: AppTheme.success,
                                ),
                              );
                            },
                          );
                        },
                  child: isLoading
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Confirm Restart'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;
  const _Chip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailRow({
    required this.icon, required this.label, required this.value, this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey),
          const SizedBox(width: 10),
          Text('$label: ', style: Theme.of(context).textTheme.bodyMedium),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _BidRow extends StatelessWidget {
  final dynamic bid;
  final int index;
  const _BidRow({required this.bid, required this.index});

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);
    final isTopBid = index == 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isTopBid
            ? AppTheme.primaryOrange.withOpacity(0.08)
            : Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(10),
        border: isTopBid
            ? Border.all(color: AppTheme.primaryOrange.withOpacity(0.3))
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(
              color: isTopBid
                  ? AppTheme.primaryOrange
                  : Colors.grey.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  color: isTopBid ? Colors.white : Colors.grey,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(bid.bidderName,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                Text(
                  DateFormat('MMM d • h:mm a').format(bid.timestamp),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Flexible(
            child: Text(
              currency.format(bid.amount),
              style: TextStyle(
                color: isTopBid ? AppTheme.primaryOrange : null,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: Duration(milliseconds: index * 50)).slideX(begin: 0.1);
  }
}
