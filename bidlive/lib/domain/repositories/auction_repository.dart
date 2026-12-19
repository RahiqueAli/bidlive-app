import 'dart:io';
import 'package:dartz/dartz.dart';
import '../entities/auction_entity.dart';
import '../entities/bid_entity.dart';
import '../../core/errors/failures.dart';

abstract class AuctionRepository {
  Stream<List<AuctionEntity>> getLiveAuctions({String? category});
  Stream<List<AuctionEntity>> getAuctionsByStatus(AuctionStatus status);
  Stream<AuctionEntity> getAuctionById(String auctionId);
  Stream<List<BidEntity>> getAuctionBids(String auctionId);
  Stream<List<Map<String, dynamic>>> getAuctionComments(String auctionId);
  Future<Either<Failure, void>> addAuctionComment(String auctionId, String text);
  Stream<List<Map<String, dynamic>>> getAuctionOffers(String auctionId);
  Future<Either<Failure, void>> makeOffer(String auctionId, double amount, {String? note});
  Future<Either<Failure, void>> respondToOffer(String auctionId, String offerId, bool accept);
  Future<Either<Failure, List<AuctionEntity>>> searchAuctions({
    String? query,
    String? category,
    double? minPrice,
    double? maxPrice,
    String? sortBy,
  });
  Future<Either<Failure, String>> createAuction(AuctionEntity auction, List<File> images);
  Future<Either<Failure, void>> updateAuction(AuctionEntity auction);
  Future<Either<Failure, void>> cancelAuction(String auctionId);
  Future<Either<Failure, void>> restartAuction(String auctionId, Duration newDuration);
  Future<Either<Failure, void>> placeBid(String auctionId, double amount);
  Future<Either<Failure, void>> buyNow(String auctionId);
  Future<Either<Failure, void>> setAutoBid(String auctionId, double maxAmount);
  Future<Either<Failure, void>> addToWatchlist(String auctionId);
  Future<Either<Failure, void>> removeFromWatchlist(String auctionId);
  Future<bool> isInWatchlist(String auctionId);
  Future<Either<Failure, List<AuctionEntity>>> getWatchlist();
  Stream<List<AuctionEntity>> getUserBidAuctions(String userId);
  Stream<List<AuctionEntity>> getSellerAuctions(String sellerId);
  Stream<List<AuctionEntity>> getAllAuctions();
  Future<Either<Failure, void>> deleteAuction(String auctionId);
}
