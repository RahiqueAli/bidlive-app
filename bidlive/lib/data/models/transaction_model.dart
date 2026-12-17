import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/transaction_entity.dart';

class TransactionModel extends TransactionEntity {
  const TransactionModel({
    required super.transactionId,
    required super.userId,
    required super.type,
    required super.amount,
    required super.date,
    required super.status,
  });

  factory TransactionModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final rawDate = (data['date'] ?? data['createdAt']) as Timestamp?;
    return TransactionModel(
      transactionId: doc.id,
      userId: data['userId'] ?? '',
      type: _normalizeType(data['type'] ?? ''),
      amount: (data['amount'] ?? 0).toDouble(),
      date: rawDate?.toDate() ?? DateTime.now(),
      status: data['status'] ?? 'Completed',
    );
  }

  static String _normalizeType(String raw) {
    switch (raw) {
      case 'top_up':
        return 'Top Up';
      case 'bid_hold':
        return 'Bid Hold';
      case 'bid_release':
        return 'Bid Release';
      case 'payment':
        return 'Won';
      default:
        return raw;
    }
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'type': type,
      'amount': amount,
      'date': Timestamp.fromDate(date),
      'status': status,
    };
  }
}
