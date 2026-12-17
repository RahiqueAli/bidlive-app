import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:dartz/dartz.dart';
import '../../core/constants/app_constants.dart';
import '../../core/errors/failures.dart';
import '../../domain/entities/bid_entity.dart';
import '../../domain/entities/transaction_entity.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/user_repository.dart';
import '../models/transaction_model.dart';
import '../models/user_model.dart';
import 'package:uuid/uuid.dart';

class UserRepositoryImpl implements UserRepository {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final _uuid = const Uuid();

  UserRepositoryImpl({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
  })  : _firestore = firestore,
        _auth = auth;

  @override
  Future<Either<Failure, UserEntity>> getUserById(String uid) async {
    try {
      final doc = await _firestore.collection(AppConstants.usersCollection).doc(uid).get();
      if (!doc.exists) return const Left(ServerFailure('User not found'));
      return Right(UserModel.fromFirestore(doc));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Stream<UserEntity?> getUserStream(String userId) {
    return _firestore
        .collection(AppConstants.usersCollection)
        .doc(userId)
        .snapshots()
        .map((doc) => doc.exists ? UserModel.fromFirestore(doc) : null);
  }

  @override
  Stream<List<NotificationEntity>> getUserNotifications(String userId) {
    return _firestore
        .collection('notifications')
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        final data = doc.data();
        final rawTimestamp = (data['timestamp'] ?? data['createdAt']) as Timestamp?;
        return NotificationEntity(
          notificationId: doc.id,
          userId: data['userId'] ?? '',
          type: _parseNotificationType(data['type'] as String?),
          title: data['title'] ?? _fallbackTitle(data['type'] as String?),
          subtitle: data['subtitle'] ?? data['message'] ?? '',
          timestamp: rawTimestamp?.toDate() ?? DateTime.now(),
          isRead: data['isRead'] ?? false,
          relatedAuctionId: (data['relatedAuctionId'] ?? data['auctionId']) as String?,
        );
      }).toList();
      // Sort client-side to avoid needing composite index
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  @override
  Future<Either<Failure, void>> markNotificationRead(String notificationId) async {
    try {
      await _firestore.collection('notifications').doc(notificationId).update({'isRead': true});
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> markAllNotificationsRead(String userId) async {
    try {
      final batch = _firestore.batch();
      final docs = await _firestore
          .collection('notifications')
          .where('userId', isEqualTo: userId)
          .where('isRead', isEqualTo: false)
          .get();
      
      for (var doc in docs.docs) {
        batch.update(doc.reference, {'isRead': true});
      }
      await batch.commit();
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Stream<List<TransactionEntity>> getUserTransactions(String userId) {
    return _firestore
        .collection('transactions')
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) => TransactionModel.fromFirestore(doc)).toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  @override
  Future<Either<Failure, void>> topUpWallet(double amount) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));

      await _firestore.runTransaction((transaction) async {
        final userRef = _firestore.collection(AppConstants.usersCollection).doc(uid);
        
        transaction.update(userRef, {
          'walletBalance': FieldValue.increment(amount),
        });

        final transId = _uuid.v4();
        final transRef = _firestore.collection('transactions').doc(transId);
        
        final transData = TransactionModel(
          transactionId: transId,
          userId: uid,
          type: 'Top Up',
          amount: amount,
          date: DateTime.now(),
          status: 'Completed',
        ).toFirestore();

        transaction.set(transRef, transData);
      });

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to top up wallet'));
    }
  }

  @override
  Future<Either<Failure, void>> withdrawFromWallet(double amount) async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return const Left(AuthFailure('Not authenticated'));
      if (amount <= 0) return const Left(ServerFailure('Enter a valid withdrawal amount'));

      await _firestore.runTransaction((transaction) async {
        final userRef = _firestore.collection(AppConstants.usersCollection).doc(uid);
        final userSnap = await transaction.get(userRef);
        final currentBalance = (userSnap.data()?['walletBalance'] ?? 0.0).toDouble();

        if (currentBalance < amount) {
          throw Exception('Insufficient wallet balance');
        }

        transaction.update(userRef, {
          'walletBalance': FieldValue.increment(-amount),
        });

        final transId = _uuid.v4();
        final transRef = _firestore.collection('transactions').doc(transId);

        final transData = TransactionModel(
          transactionId: transId,
          userId: uid,
          type: 'Withdrawal',
          amount: -amount,
          date: DateTime.now(),
          status: 'Completed',
        ).toFirestore();

        transaction.set(transRef, transData);
      });

      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString().replaceAll('Exception: ', '')));
    }
  }

  NotificationType _parseNotificationType(String? raw) {
    switch (raw) {
      case 'auction_won':
      case 'NotificationType.auctionWon':
        return NotificationType.auctionWon;
      case 'ending_soon':
      case 'NotificationType.endingSoon':
        return NotificationType.endingSoon;
      case 'new_auction':
      case 'auction_ended':
      case 'payment_received':
      case 'NotificationType.newAuction':
        return NotificationType.newAuction;
      case 'shipped':
      case 'NotificationType.shipped':
        return NotificationType.shipped;
      case 'outbid':
      case 'NotificationType.outbid':
      default:
        return NotificationType.outbid;
    }
  }

  String _fallbackTitle(String? rawType) {
    switch (rawType) {
      case 'auction_won':
        return 'You won!';
      case 'ending_soon':
        return 'Ending soon';
      case 'outbid':
        return "You've been outbid!";
      case 'payment_received':
        return 'Payment received';
      default:
        return 'Auction Update';
    }
  }

  @override
  Future<Either<Failure, void>> updateFcmToken(String userId, String token) async {
    try {
      await _firestore.collection(AppConstants.usersCollection).doc(userId).update({
        'fcmToken': token,
      });
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Stream<List<UserEntity>> getAllUsers() {
    return _firestore
        .collection(AppConstants.usersCollection)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((doc) => UserModel.fromFirestore(doc)).toList());
  }

  @override
  Future<Either<Failure, void>> updateUserRole(String uid, UserRole role) async {
    try {
      await _firestore.collection(AppConstants.usersCollection).doc(uid).update({
        'role': role.name,
      });
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to update user role: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> adjustUserBalance(
      String uid, double newBalance, double amountChange, String type) async {
    try {
      await _firestore.runTransaction((transaction) async {
        final userRef = _firestore.collection(AppConstants.usersCollection).doc(uid);
        
        transaction.update(userRef, {
          'walletBalance': newBalance,
        });

        final transId = _uuid.v4();
        final transRef = _firestore.collection('transactions').doc(transId);
        
        final transData = TransactionModel(
          transactionId: transId,
          userId: uid,
          type: type,
          amount: amountChange,
          date: DateTime.now(),
          status: 'Completed',
        ).toFirestore();

        transaction.set(transRef, transData);
      });
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure('Failed to adjust wallet balance: $e'));
    }
  }
}
