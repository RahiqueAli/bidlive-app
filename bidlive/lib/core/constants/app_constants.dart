// lib/core/constants/app_constants.dart

class AppConstants {
  // App info
  static const String appName = 'BidLive';
  static const String appVersion = '1.0.0';

  // Firestore collections
  static const String usersCollection = 'users';
  static const String auctionsCollection = 'auctions';
  static const String bidsSubcollection = 'bids';
  static const String notificationsCollection = 'notifications';
  static const String transactionsCollection = 'transactions';
  static const String reviewsCollection = 'reviews';
  static const String autoBidsCollection = 'auto_bids';

  // Bid settings
  static const double minimumBidIncrement = 1.0;
  static const int maxImagesPerAuction = 10;

  // UPI Payment settings (replace merchantUpiId with your live UPI ID)
  static const String merchantUpiId = 'bidlive@upi';
  static const String merchantName = 'BidLive';
  static const double usdToInrRate = 84.0;

  // Pagination
  static const int auctionsPerPage = 20;
  static const int bidsPerPage = 30;

  // Storage paths
  static const String auctionImagesPath = 'auction_images';
  static const String userAvatarsPath = 'user_avatars';

  // Shared prefs keys
  static const String userIdKey = 'user_id';
  static const String themeKey = 'theme_mode';
  static const String onboardingKey = 'onboarding_done';

  // Categories
  static const List<String> categories = [
    'All',
    'Electronics',
    'Art',
    'Jewellery',
    'Vehicles',
    'Collectibles',
    'Fashion',
    'Furniture',
    'Sports',
    'Books',
    'Other',
  ];

  // Auction conditions
  static const List<String> conditions = [
    'New',
    'Like New',
    'Used',
    'For Parts',
  ];
}
