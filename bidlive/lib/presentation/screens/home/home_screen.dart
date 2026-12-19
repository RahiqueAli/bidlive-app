// lib/presentation/screens/home/home_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/bid_rules.dart';
import '../../../domain/entities/auction_entity.dart';
import '../../providers/app_providers.dart';
import '../../widgets/auction_card.dart';
import '../../widgets/countdown_timer.dart';
import '../../widgets/skeleton_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    final selectedCategory = ref.watch(selectedCategoryProvider);
    final selectedSort = ref.watch(homeSortProvider);
    final auctionsAsync = ref.watch(liveAuctionsProvider(selectedCategory));

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async =>
              ref.invalidate(liveAuctionsProvider(selectedCategory)),
          child: CustomScrollView(
            slivers: [
              // App bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/images/app_logo.png',
                        width: 40,
                        height: 40,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Hello, ${user?.name.split(' ').first ?? 'Bidder'} 👋',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            Text(
                              'Find your next win',
                              style: Theme.of(context).textTheme.headlineLarge,
                            ),
                          ],
                        ),
                      ),
                      // Search button
                      IconButton(
                        icon: const Icon(Icons.search),
                        tooltip: 'Search auctions',
                        onPressed: () => context.push('/explore'),
                      ),
                      const SizedBox(width: 4),
                      // Wallet button
                      GestureDetector(
                        onTap: () => context.push('/wallet'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryOrange.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.account_balance_wallet_outlined,
                                  color: AppTheme.primaryOrange, size: 18),
                              const SizedBox(width: 6),
                              Text('\$${(user?.walletBalance ?? 0).toStringAsFixed(0)}',
                                  style: const TextStyle(
                                      color: AppTheme.primaryOrange,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ).animate().fadeIn(duration: 400.ms),
                ),
              ),

              // Hero spotlight banner + "On The Block" featured lot
              SliverToBoxAdapter(
                child: auctionsAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                  data: (auctions) => _DashboardSpotlight(
                    auctions: auctions,
                    walletBalance: user?.walletBalance ?? 0.0,
                    currentUserId: user?.uid,
                  ),
                ),
              ),

              // Dashboard Quick-Explore Options
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _QuickActionPill(
                          icon: Icons.explore_outlined,
                          label: 'Explore & Filter',
                          onTap: () => context.push('/explore'),
                        ),
                        _QuickActionPill(
                          icon: Icons.gavel_outlined,
                          label: 'My Bids',
                          onTap: () => context.go('/my-bids'),
                        ),
                        _QuickActionPill(
                          icon: Icons.favorite_outline,
                          label: 'Watchlist',
                          onTap: () => context.push('/watchlist'),
                        ),
                        _QuickActionPill(
                          icon: Icons.account_balance_wallet_outlined,
                          label: 'Top Up Purse',
                          onTap: () => context.push('/wallet'),
                        ),
                        _QuickActionPill(
                          icon: Icons.trending_up,
                          label: 'IPL Bid Ladder',
                          onTap: () => _showIplRulesSheet(context),
                        ),
                        _QuickActionPill(
                          icon: Icons.add_circle_outline,
                          label: 'Sell Item',
                          onTap: () => context.push('/create-auction'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Dashboard KPI Summary Strip
              SliverToBoxAdapter(
                child: auctionsAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                  data: (auctions) {
                    final totalBids = auctions.fold<int>(0, (s, a) => s + a.bidCount);
                    final highestBid = auctions.isEmpty
                        ? 0.0
                        : auctions.map((a) => a.currentBid).reduce((a, b) => a > b ? a : b);
                    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: _KpiTile(
                              label: 'Live Lots',
                              value: '${auctions.length}',
                              icon: Icons.gavel,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _KpiTile(
                              label: 'Total Bids',
                              value: '$totalBids',
                              icon: Icons.bolt,
                              color: AppTheme.warning,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _KpiTile(
                              label: 'Top Lot',
                              value: currency.format(highestBid),
                              icon: Icons.emoji_events_outlined,
                              color: AppTheme.success,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              // Recently Viewed strip (eBay-style)
              SliverToBoxAdapter(
                child: auctionsAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                  data: (auctions) {
                    final recentIds = ref.watch(recentlyViewedIdsProvider);
                    final byId = {for (final a in auctions) a.auctionId: a};
                    final recent = recentIds
                        .map((id) => byId[id])
                        .whereType<AuctionEntity>()
                        .toList();
                    if (recent.isEmpty) return const SizedBox.shrink();
                    final currency =
                        NumberFormat.currency(symbol: '\$', decimalDigits: 0);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                          child: Text(
                            'Recently Viewed',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        SizedBox(
                          height: 82,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            itemCount: recent.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 10),
                            itemBuilder: (_, i) {
                              final item = recent[i];
                              return GestureDetector(
                                onTap: () =>
                                    context.push('/auction/${item.auctionId}'),
                                child: Container(
                                  width: 210,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).cardTheme.color,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Theme.of(context)
                                          .dividerColor
                                          .withOpacity(0.14),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.network(
                                          item.thumbnailUrl,
                                          width: 60,
                                          height: 60,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Container(
                                            width: 60,
                                            height: 60,
                                            color: Colors.grey[200],
                                            child: const Icon(Icons.gavel,
                                                size: 18),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              currency.format(item.currentBid),
                                              style: const TextStyle(
                                                color: AppTheme.primaryOrange,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              // Category chips
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 54,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    itemCount: AppConstants.categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final cat = AppConstants.categories[i];
                      final isSelected = selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: isSelected,
                        onSelected: (_) => ref
                            .read(selectedCategoryProvider.notifier)
                            .state = cat,
                        selectedColor: AppTheme.primaryOrange,
                        labelStyle: TextStyle(
                          color: isSelected 
                              ? Colors.white 
                              : Theme.of(context).textTheme.bodyMedium?.color,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                        ),
                      );
                    },
                  ),
                ).animate().fadeIn(delay: 150.ms),
              ),

              // Sort pills (Ending Soon, Most Bids, High -> Low, Low -> High)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final opt in const [
                          {'id': 'ending_soon', 'label': '⏱ Ending Soon'},
                          {'id': 'most_bids', 'label': '🔥 Most Bids'},
                          {'id': 'price_high', 'label': '💎 Price: High → Low'},
                          {'id': 'price_low', 'label': '🏷 Price: Low → High'},
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(opt['label']!, style: const TextStyle(fontSize: 12)),
                              selected: selectedSort == opt['id'],
                              onSelected: (_) => ref
                                  .read(homeSortProvider.notifier)
                                  .state = opt['id']!,
                              selectedColor: const Color(0xFF1A1210),
                              labelStyle: TextStyle(
                                color: selectedSort == opt['id']
                                    ? Colors.white
                                    : Theme.of(context).textTheme.bodyMedium?.color,
                                fontWeight: selectedSort == opt['id']
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              // Section header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Live Auctions',
                          style: Theme.of(context).textTheme.headlineMedium),
                      auctionsAsync.when(
                        data: (list) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.error.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(children: [
                            const Icon(Icons.circle, color: AppTheme.error, size: 8),
                            const SizedBox(width: 4),
                            Text('${list.length} live',
                                style: const TextStyle(
                                    color: AppTheme.error, fontWeight: FontWeight.w600, fontSize: 12)),
                          ]),
                        ),
                        loading: () => const SizedBox(),
                        error: (_, __) => const SizedBox(),
                      ),
                    ],
                  ),
                ),
              ),

              // Auction grid
              auctionsAsync.when(
                loading: () => SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (_, __) => const SkeletonCard(),
                      childCount: 6,
                    ),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 260,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      mainAxisExtent: 312,
                    ),
                  ),
                ),
                error: (e, _) => SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.grey),
                        const SizedBox(height: 12),
                        Text('Failed to load auctions',
                            style: Theme.of(context).textTheme.bodyMedium),
                      ],
                    ),
                  ),
                ),
                data: (auctions) => auctions.isEmpty
                    ? SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Column(
                            children: [
                              const Icon(Icons.gavel, size: 64, color: Colors.grey),
                              const SizedBox(height: 16),
                              Text('No live auctions in this category',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                  textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      )
                    : SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        sliver: Builder(
                          builder: (context) {
                            final sorted = [...auctions];
                            switch (selectedSort) {
                              case 'most_bids':
                                sorted.sort((a, b) => b.bidCount.compareTo(a.bidCount));
                                break;
                              case 'price_high':
                                sorted.sort((a, b) => b.currentBid.compareTo(a.currentBid));
                                break;
                              case 'price_low':
                                sorted.sort((a, b) => a.currentBid.compareTo(b.currentBid));
                                break;
                              default:
                                sorted.sort((a, b) => a.endTime.compareTo(b.endTime));
                            }
                            return SliverGrid(
                              delegate: SliverChildBuilderDelegate(
                                (_, i) => AuctionCard(auction: sorted[i], index: i),
                                childCount: sorted.length,
                              ),
                              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 260,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                mainAxisExtent: 312,
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),

      // FAB for sellers to create auction
      floatingActionButton: user != null && user.isSeller
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/create-auction'),
              icon: const Icon(Icons.add),
              label: const Text('Create Auction'),
              backgroundColor: AppTheme.primaryOrange,
            ).animate().scale(delay: 500.ms, curve: Curves.elasticOut)
          : null,
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: ActionChip(
        avatar: Icon(icon, size: 16, color: AppTheme.primaryOrange),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
        onPressed: onTap,
        backgroundColor: Theme.of(context).cardTheme.color,
        side: BorderSide(color: Theme.of(context).dividerColor.withOpacity(0.18)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _DashboardSpotlight extends ConsumerWidget {
  final List<AuctionEntity> auctions;
  final double walletBalance;
  final String? currentUserId;

  const _DashboardSpotlight({
    required this.auctions,
    required this.walletBalance,
    required this.currentUserId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = NumberFormat.currency(symbol: '\$', decimalDigits: 0);
    final liveList = auctions.where((a) => a.isLive).toList();
    if (liveList.isEmpty) return const SizedBox.shrink();

    liveList.sort((a, b) => b.bidCount.compareTo(a.bidCount));
    final featured = liveList.first;
    final nextBid = BidRules.minimumNextBid(featured.currentBid);
    final step = BidRules.nextIncrement(featured.currentBid);
    final isSeller = currentUserId != null && currentUserId == featured.sellerId;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: GestureDetector(
        onTap: () => context.push('/auction/${featured.auctionId}'),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1A1210), Color(0xFF331D15), Color(0xFFFF5500)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryOrange.withOpacity(0.28),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '🔥 ON THE BLOCK • ${liveList.length} LIVE LOTS',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Purse: ${currency.format(walletBalance)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      featured.thumbnailUrl,
                      width: 92,
                      height: 92,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 92,
                        height: 92,
                        color: Colors.black26,
                        child: const Icon(Icons.gavel, color: Colors.white70),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          featured.title,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _SpecTag(featured.category),
                            _SpecTag(featured.conditionLabel),
                            _SpecTag('${featured.bidCount} bids'),
                            _SpecTag(featured.reserveMet ? 'Reserve Met' : 'Reserve Active'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Current Bid',
                                  style: TextStyle(color: Colors.white70, fontSize: 11),
                                ),
                                Text(
                                  currency.format(featured.currentBid),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            CountdownTimer(
                              endTime: featured.endTime,
                              compact: true,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (!isSeller)
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          if (walletBalance < nextBid) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Purse too low — top up your wallet to raise paddle!'),
                                backgroundColor: AppTheme.warning,
                              ),
                            );
                            context.push('/wallet');
                            return;
                          }
                          final res = await ref
                              .read(auctionRepositoryProvider)
                              .placeBid(featured.auctionId, nextBid);
                          if (!context.mounted) return;
                          res.fold(
                            (f) => ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(f.message), backgroundColor: AppTheme.error),
                            ),
                            (_) => ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Paddle raised! Bid ${currency.format(nextBid)} placed! 🔨'),
                                backgroundColor: AppTheme.success,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.gavel, size: 16),
                        label: Text(
                          'Raise Paddle • ${currency.format(nextBid)} (+${currency.format(step)})',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1A1210),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          textStyle: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  if (!isSeller) const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () => context.push('/auction/${featured.auctionId}'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.white60),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    child: const Text('Specs & Bids', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.08);
  }
}

class _SpecTag extends StatelessWidget {
  final String text;
  const _SpecTag(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _KpiTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).dividerColor.withOpacity(0.14),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontSize: 14, fontWeight: FontWeight.w800),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _showIplRulesSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('IPL-Style Bidding Ladder 🔨',
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(
            'Bids rise in fixed steps based on the current lot price, with a 30-second anti-sniping extension:',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          const _TierRow('Under \$100', '+\$5 per paddle raise'),
          const _TierRow('\$100 – \$499', '+\$25 per paddle raise'),
          const _TierRow('\$500 – \$1,999', '+\$50 per paddle raise'),
          const _TierRow('\$2,000 – \$9,999', '+\$100 per paddle raise'),
          const _TierRow('\$10,000+', '+\$250 per paddle raise'),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Got It'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _TierRow extends StatelessWidget {
  final String range;
  final String step;
  const _TierRow(this.range, this.step);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(range, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(step,
              style: const TextStyle(
                  color: AppTheme.primaryOrange, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
