// lib/data/repositories/auction_repository_impl.dart

import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:dartz/dartz.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/auction_entity.dart';
import '../../domain/entities/bid_entity.dart';
import '../../domain/repositories/auction_repository.dart';
import '../../core/errors/failures.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/bid_rules.dart';
import '../models/auction_model.dart';
import '../models/bid_model.dart';

class AuctionRepositoryImpl implements AuctionRepository {
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;
  final FirebaseAuth _auth;
  final Uuid _uuid;

  AuctionRepositoryImpl({
    required FirebaseFirestore firestore,
    required FirebaseStorage storage,
    required FirebaseAuth auth,
  })  : _firestore = firestore,
        _storage = storage,
        _auth = auth,
        _uuid = const Uuid();

  CollectionReference get _auctions =>
      _firestore.collection(AppConstants.auctionsCollection);

  @override
  Stream<List<AuctionEntity>> getLiveAuctions({String? category}) {
    Query query = _auctions
        .where('status', isEqualTo: 'live')
        .orderBy('endTime');

    if (category != null && category != 'All') {
      query = query.where('category', isEqualTo: category);
    }

    return query.snapshots().map((snap) =>
        snap.docs.map((d) => AuctionModel.fromFirestore(d)).toList());
  }

  @override
  Stream<List<AuctionEntity>> getAuctionsByStatus(AuctionStatus status) {
    final statusStr = _statusToString(status);
    return _auctions
        .where('status', isEqualTo: statusStr)
        .orderBy('endTime')
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => AuctionModel.fromFirestore(d)).toList());
  }

  @override
  Stream<AuctionEntity> getAuctionById(String auctionId) {
    return _auctions.doc(auctionId).snapshots().map(
        (doc) => AuctionModel.fromFirestore(doc));
  }

  @override
  Stream<List<BidEntity>> getAuctionBids(String auctionId) {
    return _auctions
        .doc(auctionId)
        .collection(AppConstants.bidsSubcollection)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => BidModel.fromFirestore(d, auctionId))
            .toList());
  }

  @override
  Stream<List<Map<String, dynamic>>> getAuctionComments(String auctionId) {
    return _auctions
        .doc(auctionId)
        .collection('comments')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return {
                'id': d.id,
                'userId': data['userId'] ?? '',
                'userName': data['userName'] ?? 'Bidder',
                'isSeller': data['isSeller'] ?? false,
                'text': data['text'] ?? '',
                'timestamp':
                    (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
              };
            }).toList());
  }

  @override
  Future<Either<Failure, void>> addAuctionComment(
      String auctionId, String text) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));
      final trimmed = text.trim();
      if (trimmed.isEmpty) {
        return const Left(ServerFailure('Comment cannot be empty'));
      }

      final userDoc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .get();
      final userName = userDoc.data()?['name'] as String? ?? 'Bidder';

      final auctionDoc = await _auctions.doc(auctionId).get();
      final sellerId = (auctionDoc.data() as Map<String, dynamic>?)?['sellerId'];

      await _auctions.doc(auctionId).collection('comments').add({
        'userId': uid,
        'userName': userName,
        'isSeller': sellerId == uid,
        'text': trimmed,
        'timestamp': FieldValue.serverTimestamp(),
      });

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to post comment: $e'));
    }
  }

  @override
  Stream<List<Map<String, dynamic>>> getAuctionOffers(String auctionId) {
    return _auctions
        .doc(auctionId)
        .collection('offers')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              return {
                'id': d.id,
                'buyerId': data['buyerId'] ?? '',
                'buyerName': data['buyerName'] ?? 'Bidder',
                'amount': (data['amount'] ?? 0.0).toDouble(),
                'note': data['note'] ?? '',
                'status': data['status'] ?? 'pending',
                'createdAt':
                    (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
              };
            }).toList());
  }

  @override
  Future<Either<Failure, void>> makeOffer(
      String auctionId, double amount, {String? note}) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));
      if (amount <= 0) return const Left(BidFailure('Offer must be greater than \$0'));

      final userDoc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .get();
      final buyerName = _maskName(userDoc.data()?['name'] as String? ?? 'Bidder');
      final walletBalance = (userDoc.data()?['walletBalance'] ?? 0.0).toDouble();
      if (walletBalance < amount) {
        return const Left(BidFailure('Insufficient wallet balance for this offer'));
      }

      final auctionDoc = await _auctions.doc(auctionId).get();
      final auctionData = auctionDoc.data() as Map<String, dynamic>?;
      if (!auctionDoc.exists || auctionData == null) {
        return const Left(ServerFailure('Auction not found'));
      }
      if (auctionData['sellerId'] == uid) {
        return const Left(BidFailure('You cannot make an offer on your own listing'));
      }

      await _auctions.doc(auctionId).collection('offers').add({
        'buyerId': uid,
        'buyerName': buyerName,
        'amount': amount,
        'note': (note ?? '').trim(),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      final sellerId = auctionData['sellerId'] as String? ?? '';
      final title = auctionData['title'] as String? ?? 'Auction';
      if (sellerId.isNotEmpty) {
        await _firestore.collection('notifications').add({
          'userId': sellerId,
          'type': 'NotificationType.newAuction',
          'title': 'New Offer Received! 🤝',
          'subtitle': '$buyerName offered \$${amount.toStringAsFixed(0)} on "$title"',
          'timestamp': FieldValue.serverTimestamp(),
          'isRead': false,
          'relatedAuctionId': auctionId,
        });
      }

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to send offer: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> respondToOffer(
      String auctionId, String offerId, bool accept) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      final offerRef =
          _auctions.doc(auctionId).collection('offers').doc(offerId);

      if (!accept) {
        await offerRef.update({'status': 'declined'});
        return const Right(null);
      }

      await _firestore.runTransaction((transaction) async {
        final auctionRef = _auctions.doc(auctionId);
        final auctionSnap = await transaction.get(auctionRef);
        final offerSnap = await transaction.get(offerRef);
        final auctionData = auctionSnap.data() as Map<String, dynamic>?;
        final offerData = offerSnap.data();

        if (auctionData == null || offerData == null) {
          throw Exception('Offer or auction not found');
        }
        if (auctionData['sellerId'] != uid) {
          throw Exception('Only the seller can accept offers');
        }
        if (auctionData['status'] != 'live') {
          throw Exception('Auction is no longer live');
        }

        final buyerId = offerData['buyerId'] as String;
        final buyerName = offerData['buyerName'] as String? ?? 'Bidder';
        final amount = (offerData['amount'] as num).toDouble();

        final buyerRef =
            _firestore.collection(AppConstants.usersCollection).doc(buyerId);
        final buyerSnap = await transaction.get(buyerRef);
        final balance = (buyerSnap.data()?['walletBalance'] ?? 0.0).toDouble();
        if (balance < amount) {
          throw Exception('Buyer no longer has sufficient wallet balance');
        }

        transaction.update(buyerRef, {
          'walletBalance': FieldValue.increment(-amount),
        });
        transaction.update(offerRef, {'status': 'accepted'});
        transaction.update(auctionRef, {
          'status': 'ended',
          'endTime': Timestamp.now(),
          'currentBid': amount,
          'currentBidderId': buyerId,
          'currentBidderName': buyerName,
          'bidCount': FieldValue.increment(1),
          'bidderIds': FieldValue.arrayUnion([buyerId]),
        });
        transaction.set(
          _firestore.collection(AppConstants.transactionsCollection).doc(_uuid.v4()),
          {
            'userId': buyerId,
            'type': 'Won',
            'amount': -amount,
            'auctionId': auctionId,
            'date': Timestamp.now(),
            'status': 'Completed',
          },
        );
      });

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString().replaceAll('Exception: ', '')));
    }
  }

  @override
  Future<Either<Failure, List<AuctionEntity>>> searchAuctions({
    String? query,
    String? category,
    double? minPrice,
    double? maxPrice,
    String? sortBy,
  }) async {
    try {
      Query q = _auctions.where('status', whereIn: ['live', 'scheduled']);

      if (category != null && category != 'All') {
        q = q.where('category', isEqualTo: category);
      }
      if (minPrice != null) {
        q = q.where('currentBid', isGreaterThanOrEqualTo: minPrice);
      }
      if (maxPrice != null) {
        q = q.where('currentBid', isLessThanOrEqualTo: maxPrice);
      }

      // Sort
      switch (sortBy) {
        case 'ending_soon':
          q = q.orderBy('endTime');
          break;
        case 'price_low':
          q = q.orderBy('currentBid');
          break;
        case 'price_high':
          q = q.orderBy('currentBid', descending: true);
          break;
        default:
          q = q.orderBy('createdAt', descending: true);
      }

      final snap = await q.get();
      var results = snap.docs.map((d) => AuctionModel.fromFirestore(d)).toList();

      // Client-side text search (Firestore doesn't support full-text search natively)
      if (query != null && query.isNotEmpty) {
        final lower = query.toLowerCase();
        results = results.where((a) =>
            a.title.toLowerCase().contains(lower) ||
            a.description.toLowerCase().contains(lower) ||
            a.category.toLowerCase().contains(lower)).toList();
      }

      return Right(results);
    } catch (e) {
      return Left(ServerFailure('Search failed: $e'));
    }
  }

  @override
  Future<Either<Failure, String>> createAuction(
      AuctionEntity auction, List<File> images) async {
    try {
      final auctionId = _uuid.v4();

      // Upload images to Firebase Storage
      final imageUrls = <String>[];
      for (int i = 0; i < images.length; i++) {
        final ref = _storage
            .ref()
            .child('${AppConstants.auctionImagesPath}/$auctionId/image_$i.jpg');
        await ref.putFile(images[i]);
        final url = await ref.getDownloadURL();
        imageUrls.add(url);
      }

      final model = AuctionModel(
        auctionId: auctionId,
        sellerId: auction.sellerId,
        sellerName: auction.sellerName,
        sellerAvatarUrl: auction.sellerAvatarUrl,
        title: auction.title,
        description: auction.description,
        category: auction.category,
        condition: auction.condition,
        images: imageUrls,
        startingBid: auction.startingBid,
        reservePrice: auction.reservePrice,
        buyItNowPrice: auction.buyItNowPrice,
        currentBid: auction.startingBid,
        bidCount: 0,
        startTime: auction.startTime,
        endTime: auction.endTime,
        status: auction.status,
        location: auction.location,
        createdAt: DateTime.now(),
      );

      await _auctions.doc(auctionId).set(model.toFirestore());
      return Right(auctionId);
    } catch (e) {
      return Left(ServerFailure('Failed to create auction: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> updateAuction(AuctionEntity auction) async {
    try {
      final model = auction as AuctionModel;
      await _auctions.doc(auction.auctionId).update(model.toFirestore());
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to update auction'));
    }
  }

  @override
  Future<Either<Failure, void>> cancelAuction(String auctionId) async {
    try {
      await _auctions
          .doc(auctionId)
          .update({'status': 'cancelled'});
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to cancel auction'));
    }
  }

  @override
  Future<Either<Failure, void>> restartAuction(String auctionId, Duration newDuration) async {
    try {
      final now = DateTime.now();
      // First, get the original starting bid to reset the price
      final auctionDoc = await _auctions.doc(auctionId).get();
      final data = auctionDoc.data() as Map<String, dynamic>?;
      final startingBid = (data?['startingBid'] ?? 0.0).toDouble();

      await _auctions.doc(auctionId).update({
        'status': 'live',
        'startTime': Timestamp.fromDate(now),
        'endTime': Timestamp.fromDate(now.add(newDuration)),
        'currentBid': startingBid,
        'currentBidderId': null,
        'currentBidderName': null,
        'bidCount': 0,
      });

      // Delete old bids subcollection
      final bidsSnap = await _auctions
          .doc(auctionId)
          .collection(AppConstants.bidsSubcollection)
          .get();
      for (final doc in bidsSnap.docs) {
        await doc.reference.delete();
      }

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to restart auction'));
    }
  }

  @override
  Future<Either<Failure, void>> placeBid(
      String auctionId, double amount) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      // Get user display name and balance
      final userDoc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .get();
      final userName = userDoc.data()?['name'] as String? ?? 'Anonymous';
      final walletBalance = (userDoc.data()?['walletBalance'] ?? 0.0).toDouble();
      if (walletBalance < amount) {
        return const Left(BidFailure('Insufficient wallet balance'));
      }
      final maskedName = _maskName(userName);

      String auctionTitle = 'Auction';
      String? previousBidderId;

      // Use Firestore transaction for atomic bid placement
      await _firestore.runTransaction((transaction) async {
        final auctionDoc =
            await transaction.get(_auctions.doc(auctionId));
        final data = auctionDoc.data() as Map<String, dynamic>?;
        if (!auctionDoc.exists || data == null) {
          throw Exception('Auction not found');
        }
        if (data['status'] != 'live') {
          throw Exception('This auction is no longer live');
        }
        if (data['sellerId'] == uid) {
          throw Exception('You cannot bid on your own auction');
        }

        final currentBid =
            (data['currentBid'] as num?)?.toDouble() ?? 0.0;
        final minNextBid = BidRules.minimumNextBid(currentBid);
        previousBidderId = data['currentBidderId'] as String?;
        auctionTitle = data['title'] as String? ?? 'Auction';

        if (amount < minNextBid) {
          throw Exception(
              'Minimum IPL-tier bid is \$${minNextBid.toStringAsFixed(0)}');
        }

        final bidId = _uuid.v4();
        final bidRef = _auctions
            .doc(auctionId)
            .collection(AppConstants.bidsSubcollection)
            .doc(bidId);

        transaction.set(bidRef, {
          'bidderId': uid,
          'bidderName': maskedName,
          'amount': amount,
          'timestamp': FieldValue.serverTimestamp(),
          'isAutoBid': false,
          'processedByClient': true,
          'previousBid': currentBid,
          'previousBidderId': previousBidderId,
        });

        final existingEnd =
            (data['endTime'] as Timestamp?)?.toDate() ?? DateTime.now();
        final secondsLeft = existingEnd.difference(DateTime.now()).inSeconds;
        final updates = <String, dynamic>{
          'currentBid': amount,
          'currentBidderId': uid,
          'currentBidderName': maskedName,
          'bidCount': FieldValue.increment(1),
          'bidderIds': FieldValue.arrayUnion([uid]),
        };
        // Anti-sniping: extend by 30s if bid arrives in the final 30s
        if (secondsLeft > 0 && secondsLeft < 30) {
          updates['endTime'] =
              Timestamp.fromDate(existingEnd.add(const Duration(seconds: 30)));
        }

        transaction.update(_auctions.doc(auctionId), updates);
      });

      // Create confirmation notification for the bidder
      await _firestore.collection('notifications').add({
        'userId': uid,
        'type': 'NotificationType.newAuction',
        'title': 'Bid Placed Successfully! 🎉',
        'subtitle': 'You bid \$${amount.toStringAsFixed(0)} on $auctionTitle',
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
        'relatedAuctionId': auctionId,
      });

      // Notify previous highest bidder if outbid
      if (previousBidderId != null && previousBidderId != uid) {
        await _firestore.collection('notifications').add({
          'userId': previousBidderId,
          'type': 'NotificationType.outbid',
          'title': "You've been outbid! 😬",
          'subtitle':
              'Someone bid \$${amount.toStringAsFixed(0)} on $auctionTitle',
          'timestamp': FieldValue.serverTimestamp(),
          'isRead': false,
          'relatedAuctionId': auctionId,
        });
      }

      return const Right(null);
    } catch (e) {
      return Left(BidFailure(e.toString().replaceAll('Exception: ', '')));
    }
  }

  @override
  Future<Either<Failure, void>> buyNow(String auctionId) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      final userDoc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .get();
      final userName = userDoc.data()?['name'] as String? ?? 'Anonymous';
      final maskedName = _maskName(userName);

      String auctionTitle = 'Auction';
      String sellerId = '';
      double buyPrice = 0.0;

      await _firestore.runTransaction((transaction) async {
        final auctionRef = _auctions.doc(auctionId);
        final auctionSnap = await transaction.get(auctionRef);
        final data = auctionSnap.data() as Map<String, dynamic>?;
        if (!auctionSnap.exists || data == null) {
          throw Exception('Auction not found');
        }
        if (data['status'] != 'live') {
          throw Exception('This auction is no longer live');
        }
        final rawBuyPrice = (data['buyItNowPrice'] as num?)?.toDouble();
        if (rawBuyPrice == null || rawBuyPrice <= 0) {
          throw Exception('Buy It Now is not available for this auction');
        }
        if (data['sellerId'] == uid) {
          throw Exception('You cannot buy your own auction');
        }

        buyPrice = rawBuyPrice;
        auctionTitle = data['title'] as String? ?? 'Auction';
        sellerId = data['sellerId'] as String? ?? '';

        final buyerRef =
            _firestore.collection(AppConstants.usersCollection).doc(uid);
        final buyerSnap = await transaction.get(buyerRef);
        final walletBalance =
            (buyerSnap.data()?['walletBalance'] ?? 0.0).toDouble();

        if (walletBalance < buyPrice) {
          throw Exception('Insufficient wallet balance');
        }

        transaction.update(buyerRef, {
          'walletBalance': FieldValue.increment(-buyPrice),
        });

        transaction.update(auctionRef, {
          'status': 'ended',
          'endTime': Timestamp.now(),
          'currentBid': buyPrice,
          'currentBidderId': uid,
          'currentBidderName': maskedName,
          'bidCount': FieldValue.increment(1),
          'bidderIds': FieldValue.arrayUnion([uid]),
        });

        final transId = _uuid.v4();
        transaction.set(
          _firestore.collection(AppConstants.transactionsCollection).doc(transId),
          {
            'userId': uid,
            'type': 'Won',
            'amount': -buyPrice,
            'auctionId': auctionId,
            'date': Timestamp.now(),
            'status': 'Completed',
          },
        );
      });

      await _firestore.collection('notifications').add({
        'userId': uid,
        'type': 'NotificationType.auctionWon',
        'title': 'Purchased! 🎉',
        'subtitle':
            'You bought "$auctionTitle" for \$${buyPrice.toStringAsFixed(0)}',
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
        'relatedAuctionId': auctionId,
      });

      if (sellerId.isNotEmpty) {
        await _firestore.collection('notifications').add({
          'userId': sellerId,
          'type': 'NotificationType.newAuction',
          'title': 'Item Sold via Buy Now! 💰',
          'subtitle':
              '"$auctionTitle" was purchased for \$${buyPrice.toStringAsFixed(0)}',
          'timestamp': FieldValue.serverTimestamp(),
          'isRead': false,
          'relatedAuctionId': auctionId,
        });
      }

      return const Right(null);
    } catch (e) {
      return Left(BidFailure(e.toString().replaceAll('Exception: ', '')));
    }
  }

  @override
  Future<Either<Failure, void>> setAutoBid(
      String auctionId, double maxAmount) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      await _firestore
          .collection(AppConstants.autoBidsCollection)
          .doc('${uid}_$auctionId')
          .set({
        'userId': uid,
        'auctionId': auctionId,
        'maxAmount': maxAmount,
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to set auto-bid'));
    }
  }

  @override
  Future<Either<Failure, void>> addToWatchlist(String auctionId) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .collection('watchlist')
          .doc(auctionId)
          .set({'auctionId': auctionId, 'addedAt': FieldValue.serverTimestamp()});

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to add to watchlist'));
    }
  }

  @override
  Future<Either<Failure, void>> removeFromWatchlist(String auctionId) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .collection('watchlist')
          .doc(auctionId)
          .delete();

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to remove from watchlist'));
    }
  }

  @override
  Future<bool> isInWatchlist(String auctionId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return false;
    try {
      final doc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .collection('watchlist')
          .doc(auctionId)
          .get();
      return doc.exists;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Either<Failure, List<AuctionEntity>>> getWatchlist() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      final watchSnap = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .collection('watchlist')
          .orderBy('addedAt', descending: true)
          .get();

      final auctionIds =
          watchSnap.docs.map((d) => d.id).toList();

      final auctions = <AuctionEntity>[];
      for (final id in auctionIds) {
        final doc = await _auctions.doc(id).get();
        if (doc.exists) auctions.add(AuctionModel.fromFirestore(doc));
      }

      return Right(auctions);
    } catch (e) {
      return Left(ServerFailure('Failed to load watchlist'));
    }
  }

  @override
  Stream<List<AuctionEntity>> getUserBidAuctions(String userId) {
    final controller = StreamController<List<AuctionEntity>>();
    final leadingMap = <String, AuctionEntity>{};
    final historyMap = <String, AuctionEntity>{};

    void emitMerged() {
      if (controller.isClosed) return;
      final merged = <String, AuctionEntity>{...historyMap, ...leadingMap};
      final list = merged.values.toList()
        ..sort((a, b) => b.endTime.compareTo(a.endTime));
      controller.add(list);
    }

    final sub1 = _auctions
        .where('currentBidderId', isEqualTo: userId)
        .snapshots()
        .listen(
      (snap) {
        leadingMap
          ..clear()
          ..addEntries(snap.docs
              .map((d) => AuctionModel.fromFirestore(d))
              .map((a) => MapEntry(a.auctionId, a)));
        emitMerged();
      },
      onError: controller.addError,
    );

    final sub2 = _auctions
        .where('bidderIds', arrayContains: userId)
        .snapshots()
        .listen(
      (snap) {
        historyMap
          ..clear()
          ..addEntries(snap.docs
              .map((d) => AuctionModel.fromFirestore(d))
              .map((a) => MapEntry(a.auctionId, a)));
        emitMerged();
      },
      onError: controller.addError,
    );

    controller.onCancel = () async {
      await sub1.cancel();
      await sub2.cancel();
      await controller.close();
    };

    return controller.stream;
  }

  @override
  Stream<List<AuctionEntity>> getSellerAuctions(String sellerId) {
    return _auctions
        .where('sellerId', isEqualTo: sellerId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => AuctionModel.fromFirestore(d)).toList());
  }

  // Mask bidder name for privacy (e.g. "John Doe" -> "John D***")
  String _maskName(String name) {
    final parts = name.trim().split(' ');
    if (parts.isEmpty) return '***';
    if (parts.length == 1) {
      return parts[0].length > 2
          ? '${parts[0].substring(0, 2)}***'
          : '${parts[0][0]}***';
    }
    return '${parts[0]} ${parts[1][0]}***';
  }

  String _statusToString(AuctionStatus s) {
    switch (s) {
      case AuctionStatus.live: return 'live';
      case AuctionStatus.ended: return 'ended';
      case AuctionStatus.cancelled: return 'cancelled';
      case AuctionStatus.scheduled: return 'scheduled';
    }
  }

  @override
  Stream<List<AuctionEntity>> getAllAuctions() {
    return _auctions
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => AuctionModel.fromFirestore(d)).toList());
  }

  @override
  Future<Either<Failure, void>> deleteAuction(String auctionId) async {
    try {
      await _auctions.doc(auctionId).delete();
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to delete auction: $e'));
    }
  }
}
