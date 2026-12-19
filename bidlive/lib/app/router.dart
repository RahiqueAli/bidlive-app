// lib/app/router.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../presentation/providers/app_providers.dart';
import '../presentation/screens/auth/login_screen.dart';
import '../presentation/screens/auth/register_screen.dart';

import '../presentation/screens/home/home_screen.dart';
import '../presentation/screens/home/explore_screen.dart';
import '../presentation/screens/auction/auction_detail_screen.dart';
import '../presentation/screens/auction/create_auction_screen.dart';
import '../presentation/screens/home/shell_screen.dart';
import '../presentation/screens/bids/my_bids_screen.dart';

import '../presentation/screens/auth/splash_screen.dart';
import '../presentation/screens/wallet/payment_method_screen.dart';
final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: '/splash',
    redirect: (context, state) {
      final isLoggedIn = authState.value != null;
      final isLoading = authState.isLoading;
      final hasError = authState.hasError;
      final path = state.uri.path;

      // While Firebase Auth is restoring the saved session, stay on /splash
      // instead of prematurely redirecting a signed-in user to /login.
      if (isLoading) {
        return path == '/splash' ? null : '/splash';
      }

      // If loading finished or errored, redirect away from splash
      if (path == '/splash') {
        return (isLoggedIn && !hasError) ? '/' : '/login';
      }

      final authRoutes = ['/login', '/register', '/forgot-password', '/splash'];
      final isOnAuthRoute = authRoutes.contains(path);

      if (!isLoggedIn && !isOnAuthRoute) return '/login';
      if (isLoggedIn && isOnAuthRoute) return '/';

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, __) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, __) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (_, __) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, __) => const ForgotPasswordScreen(),
      ),

      // Main shell with bottom nav
      ShellRoute(
        builder: (context, state, child) => ShellScreen(child: child),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (_, __) => const NoTransitionPage(child: HomeScreen()),
          ),
          GoRoute(
            path: '/my-bids',
            pageBuilder: (_, __) =>
                const NoTransitionPage(child: MyBidsScreen()),
          ),
          GoRoute(
            path: '/notifications',
            pageBuilder: (_, __) =>
                const NoTransitionPage(child: NotificationsScreen()),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (_, __) =>
                const NoTransitionPage(child: ProfileScreen()),
          ),
        ],
      ),

      // Standalone screens
      GoRoute(
        path: '/auction/:id',
        builder: (_, state) => AuctionDetailScreen(
          auctionId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/create-auction',
        builder: (_, __) => const CreateAuctionScreen(),
      ),
      GoRoute(
        path: '/my-auctions',
        builder: (_, __) => const MyAuctionsScreen(),
      ),
      GoRoute(
        path: '/edit-profile',
        builder: (_, __) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/wallet',
        builder: (_, __) => const WalletScreen(),
      ),
      GoRoute(
        path: '/explore',
        builder: (_, __) => const ExploreScreen(),
      ),
      GoRoute(
        path: '/watchlist',
        builder: (_, __) => const WatchlistScreen(),
      ),
      GoRoute(
        path: '/payment-method',
        builder: (context, state) {
          final amount = state.extra as double? ?? 0.0;
          return PaymentMethodScreen(amount: amount);
        },
      ),
    ],
  );
});
