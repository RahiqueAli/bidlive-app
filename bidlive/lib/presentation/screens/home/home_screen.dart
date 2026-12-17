// lib/presentation/screens/home/home_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../widgets/auction_card.dart';
import '../../widgets/skeleton_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    final selectedCategory = ref.watch(selectedCategoryProvider);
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Hello, ${user?.name.split(' ').first ?? 'Bidder'} 👋',
                                style: Theme.of(context).textTheme.bodyMedium),
                            Text('Find your next win',
                                style: Theme.of(context).textTheme.headlineLarge),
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

              // Removed search bar since explore page is removed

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
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 280,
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
                        sliver: SliverGrid(
                          delegate: SliverChildBuilderDelegate(
                            (_, i) => AuctionCard(auction: auctions[i], index: i),
                            childCount: auctions.length,
                          ),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            mainAxisExtent: 280,
                          ),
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
