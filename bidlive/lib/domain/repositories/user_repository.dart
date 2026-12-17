import 'package:dartz/dartz.dart';
import '../entities/user_entity.dart';
import '../entities/bid_entity.dart';
import '../entities/transaction_entity.dart';
import '../../core/errors/failures.dart';

abstract class UserRepository {
  Future<Either<Failure, UserEntity>> getUserById(String uid);
  Stream<List<NotificationEntity>> getUserNotifications(String userId);
  Future<Either<Failure, void>> markNotificationRead(String notificationId);
  Future<Either<Failure, void>> markAllNotificationsRead(String userId);
  Stream<List<TransactionEntity>> getUserTransactions(String userId);
  Future<Either<Failure, void>> topUpWallet(double amount);
  Future<Either<Failure, void>> withdrawFromWallet(double amount);
  Future<Either<Failure, void>> updateFcmToken(String userId, String token);
  Stream<UserEntity?> getUserStream(String userId);
  Stream<List<UserEntity>> getAllUsers();
  Future<Either<Failure, void>> updateUserRole(String uid, UserRole role);
  Future<Either<Failure, void>> adjustUserBalance(String uid, double newBalance, double amountChange, String type);
}
