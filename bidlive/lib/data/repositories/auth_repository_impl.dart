// lib/data/repositories/auth_repository_impl.dart

import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../core/errors/failures.dart';
import '../../core/constants/app_constants.dart';
import '../models/user_model.dart';

class AuthRepositoryImpl implements AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleSignIn _googleSignIn;

  AuthRepositoryImpl({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required GoogleSignIn googleSignIn,
  })  : _auth = auth,
        _firestore = firestore,
        _googleSignIn = googleSignIn;

  @override
  Stream<UserEntity?> get authStateChanges {
    return _auth.authStateChanges().asyncMap((user) async {
      if (user == null) return null;
      final fallbackUser = UserModel(
        uid: user.uid,
        name: user.displayName ?? user.email?.split('@').first ?? 'User',
        email: user.email ?? '',
        avatarUrl: user.photoURL,
        role: UserRole.bidder,
        walletBalance: 0.0,
        rating: 0.0,
        reviewCount: 0,
        createdAt: DateTime.now(),
      );
      try {
        final docRef =
            _firestore.collection(AppConstants.usersCollection).doc(user.uid);
        final doc = await docRef.get();
        if (doc.exists) return UserModel.fromFirestore(doc);
        await docRef.set(fallbackUser.toFirestore());
        return fallbackUser;
      } catch (_) {
        return fallbackUser;
      }
    });
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithEmail(
      String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
          email: email, password: password);
      final doc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(cred.user!.uid)
          .get();
      return Right(UserModel.fromFirestore(doc));
    } on FirebaseAuthException catch (e) {
      return Left(AuthFailure(_mapAuthError(e.code)));
    } catch (e) {
      return Left(AuthFailure('An unexpected error occurred'));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> registerWithEmail(
      String email, String password, String name) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
          email: email, password: password);
      await cred.user!.updateDisplayName(name);

      final user = UserModel(
        uid: cred.user!.uid,
        name: name,
        email: email,
        role: UserRole.bidder,
        walletBalance: 0.0,
        rating: 0.0,
        reviewCount: 0,
        createdAt: DateTime.now(),
      );

      await _firestore
          .collection(AppConstants.usersCollection)
          .doc(user.uid)
          .set(user.toFirestore());

      return Right(user);
    } on FirebaseAuthException catch (e) {
      return Left(AuthFailure(_mapAuthError(e.code)));
    } catch (e) {
      return Left(AuthFailure('Registration failed'));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> signInWithGoogle() async {
    try {
      final UserCredential cred;
      String? fallbackName;

      if (kIsWeb) {
        final provider = GoogleAuthProvider();
        cred = await _auth.signInWithPopup(provider);
      } else {
        final googleUser = await _googleSignIn.signIn();
        if (googleUser == null) {
          return const Left(AuthFailure('Google sign-in cancelled'));
        }
        fallbackName = googleUser.displayName;
        final googleAuth = await googleUser.authentication;
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );
        cred = await _auth.signInWithCredential(credential);
      }

      final uid = cred.user!.uid;

      // Create user doc if new
      final doc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .get();

      if (!doc.exists) {
        final user = UserModel(
          uid: uid,
          name: cred.user!.displayName ?? fallbackName ?? 'User',
          email: cred.user!.email ?? '',
          avatarUrl: cred.user!.photoURL,
          role: UserRole.bidder,
          walletBalance: 0.0,
          rating: 0.0,
          reviewCount: 0,
          createdAt: DateTime.now(),
        );
        await _firestore
            .collection(AppConstants.usersCollection)
            .doc(uid)
            .set(user.toFirestore());
        return Right(user);
      }

      return Right(UserModel.fromFirestore(doc));
    } on FirebaseAuthException catch (e) {
      return Left(AuthFailure(_mapAuthError(e.code)));
    } catch (e) {
      return Left(AuthFailure('Google sign-in failed: $e'));
    }
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    try {
      if (kIsWeb) {
        await _auth.signOut();
      } else {
        await Future.wait([_auth.signOut(), _googleSignIn.signOut()]);
      }
      return const Right(null);
    } catch (e) {
      return const Left(AuthFailure('Sign out failed'));
    }
  }

  @override
  Future<Either<Failure, void>> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      return const Right(null);
    } on FirebaseAuthException catch (e) {
      return Left(AuthFailure(_mapAuthError(e.code)));
    }
  }

  @override
  Future<Either<Failure, UserEntity>> updateProfile({
    String? name,
    String? phone,
    String? avatarUrl,
  }) async {
    try {
      final uid = _auth.currentUser!.uid;
      final updates = <String, dynamic>{};
      if (name != null) updates['name'] = name;
      if (phone != null) updates['phone'] = phone;
      if (avatarUrl != null) updates['avatarUrl'] = avatarUrl;

      await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .update(updates);

      final doc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .get();
      return Right(UserModel.fromFirestore(doc));
    } catch (e) {
      return Left(AuthFailure('Profile update failed'));
    }
  }

  @override
  Future<UserEntity?> getCurrentUser() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      final doc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(user.uid)
          .get();
      if (doc.exists) return UserModel.fromFirestore(doc);
    } catch (_) {}
    return null;
  }

  String _mapAuthError(String code) {
    switch (code) {
      case 'user-not-found': return 'No account found with this email';
      case 'wrong-password': return 'Incorrect password';
      case 'email-already-in-use': return 'An account already exists with this email';
      case 'invalid-email': return 'Please enter a valid email address';
      case 'weak-password': return 'Password must be at least 6 characters';
      case 'too-many-requests': return 'Too many attempts. Please try again later';
      case 'network-request-failed': return 'No internet connection';
      default: return 'Authentication failed. Please try again';
    }
  }
}
