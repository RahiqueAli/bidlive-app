// lib/presentation/screens/home/explore_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../widgets/auction_card.dart';
import '../../widgets/skeleton_card.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedCategory = 'All';
  String _sortBy = 'newest';
  double? _minPrice, _maxPrice;

  @override
  Widget build(BuildContext context) {
    final searchParams = {
      'query': _query,
      'category': _selectedCategory,
      'sortBy': _sortBy,
      if (_minPrice != null) 'minPrice': _minPrice,
      if (_maxPrice != null) 'maxPrice': _maxPrice,
    };

    final resultsAsync = ref.watch(searchResultsProvider(searchParams));
    final savedSearches = ref.watch(savedSearchesProvider);

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _searchCtrl,
          decoration: InputDecoration(
            hintText: 'Search auctions...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        actions: [
          if (_query.trim().isNotEmpty)
            IconButton(
              icon: Icon(
                savedSearches.contains(_query.trim())
                    ? Icons.bookmark
                    : Icons.bookmark_add_outlined,
                color: AppTheme.primaryOrange,
              ),
              tooltip: 'Save search',
              onPressed: () {
                ref.read(savedSearchesProvider.notifier).save(_query);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Saved search "${_query.trim()}"')),
                );
              },
            ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilters,
          ),
        ],
      ),
      body: Column(
        children: [
          if (savedSearches.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                itemCount: savedSearches.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final saved = savedSearches[i];
                  return InputChip(
                    avatar: const Icon(Icons.bookmark, size: 14, color: AppTheme.primaryOrange),
                    label: Text(saved, style: const TextStyle(fontSize: 12)),
                    onPressed: () {
                      _searchCtrl.text = saved;
                      setState(() => _query = saved);
                    },
                    onDeleted: () =>
                        ref.read(savedSearchesProvider.notifier).remove(saved),
                  );
                },
              ),
            ),
          // Category chips
          SizedBox(
            height: 50,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: AppConstants.categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = AppConstants.categories[i];
                final isSelected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  onSelected: (_) =>
                      setState(() => _selectedCategory = cat),
                  selectedColor: AppTheme.primaryOrange,
                  labelStyle: TextStyle(
                      color: isSelected ? Colors.white : null),
                );
              },
            ),
          ),

          Expanded(
            child: resultsAsync.when(
              loading: () => GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, crossAxisSpacing: 12,
                  mainAxisSpacing: 12, mainAxisExtent: 280,
                ),
                itemCount: 6,
                itemBuilder: (_, __) => const SkeletonCard(),
              ),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (auctions) => auctions.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.search_off, size: 64, color: Colors.grey),
                          const SizedBox(height: 16),
                          Text('No auctions found',
                              style: Theme.of(context).textTheme.bodyLarge),
                          const SizedBox(height: 8),
                          Text('Try different search terms or filters',
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2, crossAxisSpacing: 12,
                        mainAxisSpacing: 12, mainAxisExtent: 280,
                      ),
                      itemCount: auctions.length,
                      itemBuilder: (_, i) =>
                          AuctionCard(auction: auctions[i], index: i),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFilters() {
    final minCtrl = TextEditingController(
        text: _minPrice != null ? _minPrice!.toStringAsFixed(0) : '');
    final maxCtrl = TextEditingController(
        text: _maxPrice != null ? _maxPrice!.toStringAsFixed(0) : '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sort & Price Filter',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                {'value': 'newest', 'label': 'Newest'},
                {'value': 'ending_soon', 'label': 'Ending Soon'},
                {'value': 'price_low', 'label': 'Price: Low to High'},
                {'value': 'price_high', 'label': 'Price: High to Low'},
              ].map((s) => ChoiceChip(
                label: Text(s['label']!),
                selected: _sortBy == s['value'],
                onSelected: (_) {
                  setState(() => _sortBy = s['value']!);
                  Navigator.pop(ctx);
                },
                selectedColor: AppTheme.primaryOrange,
                labelStyle: TextStyle(
                    color: _sortBy == s['value'] ? Colors.white : null),
              )).toList(),
            ),
            const SizedBox(height: 16),
            Text('Price Range (\$)',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: minCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Min \$',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: maxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Max \$',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _minPrice = null;
                        _maxPrice = null;
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Clear Price'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _minPrice = double.tryParse(minCtrl.text.trim());
                        _maxPrice = double.tryParse(maxCtrl.text.trim());
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

