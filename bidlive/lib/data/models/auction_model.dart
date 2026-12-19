// lib/data/models/auction_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/auction_entity.dart';

class AuctionModel extends AuctionEntity {
  const AuctionModel({
    required super.auctionId,
    required super.sellerId,
    required super.sellerName,
    super.sellerAvatarUrl,
    required super.title,
    required super.description,
    required super.category,
    required super.condition,
    required super.images,
    required super.startingBid,
    super.reservePrice,
    super.buyItNowPrice,
    required super.currentBid,
    super.currentBidderId,
    super.currentBidderName,
    required super.bidCount,
    required super.startTime,
    required super.endTime,
    required super.status,
    super.location,
    super.specifications = const {},
    required super.createdAt,
  });

  factory AuctionModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    final rawSpecs = d['specifications'];
    final specs = rawSpecs is Map
        ? rawSpecs.map((k, v) => MapEntry(k.toString(), v.toString()))
        : <String, String>{};
    return AuctionModel(
      auctionId: doc.id,
      sellerId: d['sellerId'] ?? '',
      sellerName: d['sellerName'] ?? '',
      sellerAvatarUrl: d['sellerAvatarUrl'],
      title: d['title'] ?? '',
      description: d['description'] ?? '',
      category: d['category'] ?? 'Other',
      condition: _conditionFromString(d['condition'] ?? 'used'),
      images: List<String>.from(d['images'] ?? []),
      startingBid: (d['startingBid'] ?? 0.0).toDouble(),
      reservePrice: d['reservePrice']?.toDouble(),
      buyItNowPrice: d['buyItNowPrice']?.toDouble(),
      currentBid: (d['currentBid'] ?? d['startingBid'] ?? 0.0).toDouble(),
      currentBidderId: d['currentBidderId'],
      currentBidderName: d['currentBidderName'],
      bidCount: d['bidCount'] ?? 0,
      startTime: (d['startTime'] as Timestamp).toDate(),
      endTime: (d['endTime'] as Timestamp).toDate(),
      status: _statusFromString(d['status'] ?? 'scheduled'),
      location: d['location'],
      specifications: specs,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() => {
    'sellerId': sellerId,
    'sellerName': sellerName,
    'sellerAvatarUrl': sellerAvatarUrl,
    'title': title,
    'description': description,
    'category': category,
    'condition': _conditionToString(condition),
    'images': images,
    'startingBid': startingBid,
    'reservePrice': reservePrice,
    'buyItNowPrice': buyItNowPrice,
    'currentBid': currentBid,
    'currentBidderId': currentBidderId,
    'currentBidderName': currentBidderName,
    'bidCount': bidCount,
    'startTime': Timestamp.fromDate(startTime),
    'endTime': Timestamp.fromDate(endTime),
    'status': _statusToString(status),
    'location': location,
    if (specifications.isNotEmpty) 'specifications': specifications,
    'createdAt': Timestamp.fromDate(createdAt),
  };

  static AuctionStatus _statusFromString(String s) {
    switch (s) {
      case 'live': return AuctionStatus.live;
      case 'ended': return AuctionStatus.ended;
      case 'cancelled': return AuctionStatus.cancelled;
      default: return AuctionStatus.scheduled;
    }
  }

  static String _statusToString(AuctionStatus s) {
    switch (s) {
      case AuctionStatus.live: return 'live';
      case AuctionStatus.ended: return 'ended';
      case AuctionStatus.cancelled: return 'cancelled';
      case AuctionStatus.scheduled: return 'scheduled';
    }
  }

  static AuctionCondition _conditionFromString(String s) {
    switch (s) {
      case 'new': return AuctionCondition.newItem;
      case 'like_new': return AuctionCondition.likeNew;
      case 'for_parts': return AuctionCondition.forParts;
      default: return AuctionCondition.used;
    }
  }

  static String _conditionToString(AuctionCondition c) {
    switch (c) {
      case AuctionCondition.newItem: return 'new';
      case AuctionCondition.likeNew: return 'like_new';
      case AuctionCondition.forParts: return 'for_parts';
      case AuctionCondition.used: return 'used';
    }
  }
}

