// lib/domain/entities/auction_entity.dart

import 'package:equatable/equatable.dart';

enum AuctionStatus { scheduled, live, ended, cancelled }
enum AuctionCondition { newItem, likeNew, used, forParts }

class AuctionEntity extends Equatable {
  final String auctionId;
  final String sellerId;
  final String sellerName;
  final String? sellerAvatarUrl;
  final String title;
  final String description;
  final String category;
  final AuctionCondition condition;
  final List<String> images;
  final double startingBid;
  final double? reservePrice;
  final double? buyItNowPrice;
  final double currentBid;
  final String? currentBidderId;
  final String? currentBidderName;
  final int bidCount;
  final DateTime startTime;
  final DateTime endTime;
  final AuctionStatus status;
  final String? location;
  final Map<String, String> specifications;
  final DateTime createdAt;

  const AuctionEntity({
    required this.auctionId,
    required this.sellerId,
    required this.sellerName,
    this.sellerAvatarUrl,
    required this.title,
    required this.description,
    required this.category,
    required this.condition,
    required this.images,
    required this.startingBid,
    this.reservePrice,
    this.buyItNowPrice,
    required this.currentBid,
    this.currentBidderId,
    this.currentBidderName,
    required this.bidCount,
    required this.startTime,
    required this.endTime,
    required this.status,
    this.location,
    this.specifications = const {},
    required this.createdAt,
  });

  bool get isLive => status == AuctionStatus.live;
  bool get hasEnded => status == AuctionStatus.ended;
  bool get isScheduled => status == AuctionStatus.scheduled;
  bool get reserveMet => reservePrice == null || currentBid >= reservePrice!;

  Duration get timeRemaining => endTime.difference(DateTime.now());
  bool get isEndingSoon => timeRemaining.inMinutes <= 30 && isLive;

  String get thumbnailUrl => images.isNotEmpty ? images.first : '';

  String get conditionLabel {
    switch (condition) {
      case AuctionCondition.newItem: return 'New';
      case AuctionCondition.likeNew: return 'Like New';
      case AuctionCondition.used: return 'Used';
      case AuctionCondition.forParts: return 'For Parts';
    }
  }

  @override
  List<Object?> get props => [auctionId, currentBid, bidCount, status];
}
