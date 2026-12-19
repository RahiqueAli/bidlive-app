// lib/presentation/providers/app_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/auction_repository_impl.dart';
import '../../data/repositories/user_repository_impl.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/entities/auction_entity.dart';

// ─── Firebase providers ───────────────────────────────────────────────────────

final firebaseAuthProvider = Provider<FirebaseAuth>((_) => FirebaseAuth.instance);
final firestoreProvider = Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);
final firebaseStorageProvider = Provider<FirebaseStorage>((_) => FirebaseStorage.instance);
final googleSignInProvider = Provider<GoogleSignIn>((_) => GoogleSignIn());

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError();
});

// ─── Repository providers ────────────────────────────────────────────────────

final authRepositoryProvider = Provider<AuthRepositoryImpl>((ref) {
  return AuthRepositoryImpl(
    auth: ref.watch(firebaseAuthProvider),
    firestore: ref.watch(firestoreProvider),
    googleSignIn: ref.watch(googleSignInProvider),
  );
});

final auctionRepositoryProvider = Provider<AuctionRepositoryImpl>((ref) {
  return AuctionRepositoryImpl(
    firestore: ref.watch(firestoreProvider),
    storage: ref.watch(firebaseStorageProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final userRepositoryProvider = Provider<UserRepositoryImpl>((ref) {
  return UserRepositoryImpl(
    firestore: ref.watch(firestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

// ─── Auth state ──────────────────────────────────────────────────────────────

final authStateProvider = StreamProvider<UserEntity?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

// This provider yields real-time updates for the current user's document (wallet balance, etc.)
final currentUserProvider = StreamProvider<UserEntity?>((ref) {
  final authUser = ref.watch(authStateProvider).value;
  if (authUser == null) return Stream.value(null);
  return ref.watch(userRepositoryProvider).getUserStream(authUser.uid);
});

// ─── User data streams ───────────────────────────────────────────────────────

final userNotificationsProvider = StreamProvider<List<dynamic>>((ref) {
  final user = ref.watch(currentUserProvider).value;
  if (user == null) return Stream.value([]);
  return ref.watch(userRepositoryProvider).getUserNotifications(user.uid);
});

final userTransactionsProvider = StreamProvider<List<dynamic>>((ref) {
  final user = ref.watch(currentUserProvider).value;
  if (user == null) return Stream.value([]);
  return ref.watch(userRepositoryProvider).getUserTransactions(user.uid);
});

// ─── Theme provider ──────────────────────────────────────────────────────────

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, bool>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return ThemeModeNotifier(prefs);
});

class ThemeModeNotifier extends StateNotifier<bool> {
  final SharedPreferences _prefs;
  static const _themeKey = 'isDarkMode';

  ThemeModeNotifier(this._prefs) : super(_prefs.getBool(_themeKey) ?? false);

  void toggle() {
    state = !state;
    _prefs.setBool(_themeKey, state);
  }
}

final notificationsEnabledProvider =
    StateNotifierProvider<NotificationsEnabledNotifier, bool>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return NotificationsEnabledNotifier(prefs);
});

class NotificationsEnabledNotifier extends StateNotifier<bool> {
  final SharedPreferences _prefs;
  static const _key = 'notificationsEnabled';

  NotificationsEnabledNotifier(this._prefs)
      : super(_prefs.getBool(_key) ?? true);

  void toggle(bool value) {
    state = value;
    _prefs.setBool(_key, value);
  }
}

final watchlistProvider = FutureProvider<List<AuctionEntity>>((ref) async {
  final user = ref.watch(currentUserProvider).value;
  if (user == null) return [];
  final result = await ref.watch(auctionRepositoryProvider).getWatchlist();
  return result.fold((_) => [], (auctions) => auctions);
});

// ─── Auction providers ───────────────────────────────────────────────────────

final selectedCategoryProvider = StateProvider<String>((ref) => 'All');

final liveAuctionsProvider = StreamProvider.family<List<AuctionEntity>, String?>((ref, category) {
  return ref.watch(auctionRepositoryProvider).getLiveAuctions(
      category: category == 'All' ? null : category);
});

final auctionDetailProvider = StreamProvider.family<AuctionEntity, String>((ref, auctionId) {
  return ref.watch(auctionRepositoryProvider).getAuctionById(auctionId);
});

final auctionBidsProvider = StreamProvider.family<List<dynamic>, String>((ref, auctionId) {
  return ref.watch(auctionRepositoryProvider).getAuctionBids(auctionId);
});

final auctionCommentsProvider =
    StreamProvider.family<List<Map<String, dynamic>>, String>((ref, auctionId) {
  return ref.watch(auctionRepositoryProvider).getAuctionComments(auctionId);
});

final auctionOffersProvider =
    StreamProvider.family<List<Map<String, dynamic>>, String>((ref, auctionId) {
  return ref.watch(auctionRepositoryProvider).getAuctionOffers(auctionId);
});

final userByIdProvider =
    FutureProvider.family<UserEntity?, String>((ref, uid) async {
  final res = await ref.watch(userRepositoryProvider).getUserById(uid);
  return res.fold((_) => null, (u) => u);
});

final homeSortProvider = StateProvider<String>((ref) => 'ending_soon');

final savedSearchesProvider =
    StateNotifierProvider<SavedSearchesNotifier, List<String>>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return SavedSearchesNotifier(prefs);
});

class SavedSearchesNotifier extends StateNotifier<List<String>> {
  final SharedPreferences _prefs;
  static const _key = 'saved_searches';

  SavedSearchesNotifier(this._prefs) : super(_prefs.getStringList(_key) ?? []);

  void save(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final next = [trimmed, ...state.where((q) => q != trimmed)].take(8).toList();
    state = next;
    _prefs.setStringList(_key, next);
  }

  void remove(String query) {
    final next = state.where((q) => q != query).toList();
    state = next;
    _prefs.setStringList(_key, next);
  }
}

final recentlyViewedIdsProvider =
    StateNotifierProvider<RecentlyViewedNotifier, List<String>>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return RecentlyViewedNotifier(prefs);
});

class RecentlyViewedNotifier extends StateNotifier<List<String>> {
  final SharedPreferences _prefs;
  static const _key = 'recently_viewed_ids';

  RecentlyViewedNotifier(this._prefs) : super(_prefs.getStringList(_key) ?? []);

  void record(String auctionId) {
    final next = [auctionId, ...state.where((id) => id != auctionId)].take(10).toList();
    state = next;
    _prefs.setStringList(_key, next);
  }
}

final sellerAuctionsProvider = StreamProvider.family<List<AuctionEntity>, String>((ref, sellerId) {
  return ref.watch(auctionRepositoryProvider).getSellerAuctions(sellerId);
});

final userBidAuctionsProvider = StreamProvider.family<List<AuctionEntity>, String>((ref, userId) {
  return ref.watch(auctionRepositoryProvider).getUserBidAuctions(userId);
});

// Admin Providers
final allAuctionsProvider = StreamProvider<List<AuctionEntity>>((ref) {
  return ref.watch(auctionRepositoryProvider).getAllAuctions();
});

final allUsersProvider = StreamProvider<List<UserEntity>>((ref) {
  return ref.watch(userRepositoryProvider).getAllUsers();
});

// Search
final searchQueryProvider = StateProvider<String>((ref) => '');
final searchResultsProvider = FutureProvider.family<List<AuctionEntity>, Map<String, dynamic>>((ref, params) async {
  final result = await ref.watch(auctionRepositoryProvider).searchAuctions(
    query: params['query'],
    category: params['category'],
    minPrice: params['minPrice'],
    maxPrice: params['maxPrice'],
    sortBy: params['sortBy'],
  );
  return result.fold((_) => [], (auctions) => auctions);
});

// Bid placing state
final placeBidLoadingProvider = StateProvider<bool>((ref) => false);
