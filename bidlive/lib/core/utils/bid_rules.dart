// lib/core/utils/bid_rules.dart

/// IPL-inspired tiered fixed bid increment ladder.
class BidRules {
  static double nextIncrement(double currentBid) {
    if (currentBid < 100) return 5;
    if (currentBid < 500) return 25;
    if (currentBid < 2000) return 50;
    if (currentBid < 10000) return 100;
    return 250;
  }

  static double minimumNextBid(double currentBid) {
    return currentBid + nextIncrement(currentBid);
  }

  static String tierLabel(double currentBid) {
    if (currentBid < 100) return 'Starter Tier (+\$5)';
    if (currentBid < 500) return 'Mid Tier (+\$25)';
    if (currentBid < 2000) return 'Pro Tier (+\$50)';
    if (currentBid < 10000) return 'Marquee Tier (+\$100)';
    return 'Elite Tier (+\$250)';
  }

  static List<double> quickBidOptions(double currentBid) {
    final step = nextIncrement(currentBid);
    final minBid = currentBid + step;
    return [
      minBid,
      minBid + step,
      minBid + (step * 2),
      minBid + (step * 4),
    ];
  }
}
