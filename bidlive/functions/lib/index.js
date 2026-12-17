"use strict";
// functions/src/index.ts
Object.defineProperty(exports, "__esModule", { value: true });
exports.onUserCreated = exports.sendEndingSoonReminders = exports.autoBid = exports.topUpWallet = exports.processPayment = exports.onAuctionStart = exports.onAuctionEnd = exports.onBidPlaced = void 0;
const functions = require("firebase-functions");
const admin = require("firebase-admin");
const stripe_1 = require("stripe");
admin.initializeApp();
const db = admin.firestore();
const messaging = admin.messaging();
const stripe = new stripe_1.default(process.env.STRIPE_SECRET_KEY, {
    apiVersion: '2023-08-16',
});
const MIN_BID_INCREMENT = 1.0;
// ─── HELPER: Send FCM notification ───────────────────────────────────────────
async function sendNotification(userId, title, body, data = {}) {
    var _a;
    // Always save to notifications collection for in-app alerts
    try {
        await db.collection('notifications').add({
            userId,
            type: data.type || 'general',
            title,
            subtitle: body,
            message: body,
            relatedAuctionId: data.auctionId || '',
            auctionId: data.auctionId || '',
            isRead: false,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
    }
    catch (err) {
        console.error('Firestore notification save error:', err);
    }
    const userDoc = await db.collection('users').doc(userId).get();
    const fcmToken = (_a = userDoc.data()) === null || _a === void 0 ? void 0 : _a.fcmToken;
    if (!fcmToken)
        return;
    try {
        await messaging.send({
            token: fcmToken,
            notification: { title, body },
            data,
            android: { priority: 'high' },
            apns: { payload: { aps: { sound: 'default', badge: 1 } } },
        });
    }
    catch (err) {
        console.error('FCM send error:', err);
    }
}
// ─── 1. onBidPlaced ──────────────────────────────────────────────────────────
// Triggered when a new bid document is created in bids subcollection
exports.onBidPlaced = functions.firestore
    .document('auctions/{auctionId}/bids/{bidId}')
    .onCreate(async (snap, context) => {
    const { auctionId } = context.params;
    const bid = snap.data();
    const auctionRef = db.collection('auctions').doc(auctionId);
    let outbidTargetId = null;
    let outbidAuctionTitle = 'Auction';
    const newAmount = Number(bid.amount) || 0;
    await db.runTransaction(async (transaction) => {
        var _a;
        const auctionDoc = await transaction.get(auctionRef);
        if (!auctionDoc.exists)
            throw new Error('Auction not found');
        const auction = auctionDoc.data();
        outbidAuctionTitle = auction.title || 'Auction';
        // When the Flutter client already updated currentBid/bidCount atomically,
        // avoid re-validating against the already-updated currentBid or double-incrementing bidCount.
        const processedByClient = Boolean(bid.processedByClient);
        const previousBid = processedByClient
            ? Number(bid.previousBid) || 0
            : Number(auction.currentBid) || 0;
        const previousBidderId = processedByClient
            ? (bid.previousBidderId || null)
            : (auction.currentBidderId || null);
        if (!processedByClient) {
            if (newAmount <= previousBid) {
                transaction.delete(snap.ref);
                throw new Error(`Bid must be greater than current bid of $${previousBid}`);
            }
            if (newAmount < previousBid + MIN_BID_INCREMENT) {
                transaction.delete(snap.ref);
                throw new Error(`Minimum bid increment is $${MIN_BID_INCREMENT}`);
            }
        }
        // Check new bidder's wallet balance
        const newBidderRef = db.collection('users').doc(bid.bidderId);
        const newBidderDoc = await transaction.get(newBidderRef);
        const walletBalance = ((_a = newBidderDoc.data()) === null || _a === void 0 ? void 0 : _a.walletBalance) || 0;
        if (walletBalance < newAmount) {
            if (!processedByClient) {
                transaction.delete(snap.ref);
            }
            throw new Error('Insufficient wallet balance');
        }
        // Release hold on previous highest bidder wallet
        if (previousBidderId && previousBidderId !== bid.bidderId && previousBid > 0) {
            const prevUserRef = db.collection('users').doc(previousBidderId);
            transaction.update(prevUserRef, {
                walletBalance: admin.firestore.FieldValue.increment(previousBid),
            });
            const releaseRef = db.collection('transactions').doc();
            transaction.set(releaseRef, {
                userId: previousBidderId,
                type: 'Bid Release',
                amount: previousBid,
                auctionId,
                status: 'Completed',
                date: admin.firestore.FieldValue.serverTimestamp(),
                createdAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            outbidTargetId = previousBidderId;
        }
        // Place hold on new bidder's wallet
        transaction.update(newBidderRef, {
            walletBalance: admin.firestore.FieldValue.increment(-newAmount),
        });
        const holdRef = db.collection('transactions').doc();
        transaction.set(holdRef, {
            userId: bid.bidderId,
            type: 'Bid Hold',
            amount: -newAmount,
            auctionId,
            status: 'Completed',
            date: admin.firestore.FieldValue.serverTimestamp(),
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        if (!processedByClient) {
            transaction.update(auctionRef, {
                currentBid: newAmount,
                currentBidderId: bid.bidderId,
                currentBidderName: bid.bidderName,
                bidCount: admin.firestore.FieldValue.increment(1),
                bidderIds: admin.firestore.FieldValue.arrayUnion(bid.bidderId),
            });
        }
    });
    if (outbidTargetId) {
        await sendNotification(outbidTargetId, "You've been outbid! 😬", `Current bid is now $${newAmount} on "${outbidAuctionTitle}"`, { type: 'outbid', auctionId });
    }
});
// ─── 2. onAuctionEnd ─────────────────────────────────────────────────────────
// Runs every minute to close expired live auctions
exports.onAuctionEnd = functions.pubsub
    .schedule('every 1 minutes')
    .onRun(async () => {
    const now = admin.firestore.Timestamp.now();
    const expiredSnap = await db
        .collection('auctions')
        .where('status', '==', 'live')
        .where('endTime', '<=', now)
        .get();
    const batch = db.batch();
    const pendingNotifications = [];
    for (const doc of expiredSnap.docs) {
        const auction = doc.data();
        batch.update(doc.ref, { status: 'ended' });
        const hasWinner = auction.currentBidderId &&
            (!auction.reservePrice || auction.currentBid >= auction.reservePrice);
        if (hasWinner) {
            const txnRef = db.collection('transactions').doc();
            batch.set(txnRef, {
                userId: auction.currentBidderId,
                type: 'Won',
                amount: -auction.currentBid,
                auctionId: doc.id,
                status: 'Completed',
                date: admin.firestore.FieldValue.serverTimestamp(),
                createdAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            pendingNotifications.push(() => sendNotification(auction.currentBidderId, 'You won! 🎉', `You won "${auction.title}" for $${auction.currentBid}`, { type: 'auction_won', auctionId: doc.id }));
            pendingNotifications.push(() => sendNotification(auction.sellerId, 'Your auction ended 🏁', `"${auction.title}" sold for $${auction.currentBid}`, { type: 'auction_ended', auctionId: doc.id }));
        }
        else if (auction.currentBidderId) {
            // Reserve not met — release hold
            const userRef = db.collection('users').doc(auction.currentBidderId);
            batch.update(userRef, {
                walletBalance: admin.firestore.FieldValue.increment(auction.currentBid),
            });
        }
    }
    await batch.commit();
    await Promise.all(pendingNotifications.map((notify) => notify()));
    console.log(`Closed ${expiredSnap.size} auctions`);
});
// ─── 3. onAuctionStart ───────────────────────────────────────────────────────
// Runs every minute to activate scheduled auctions
exports.onAuctionStart = functions.pubsub
    .schedule('every 1 minutes')
    .onRun(async () => {
    const now = admin.firestore.Timestamp.now();
    const scheduledSnap = await db
        .collection('auctions')
        .where('status', '==', 'scheduled')
        .where('startTime', '<=', now)
        .get();
    const batch = db.batch();
    for (const doc of scheduledSnap.docs) {
        batch.update(doc.ref, { status: 'live' });
        const auction = doc.data();
        console.log(`Auction started: ${auction.title}`);
    }
    await batch.commit();
    console.log(`Started ${scheduledSnap.size} auctions`);
});
// ─── 4. processPayment ───────────────────────────────────────────────────────
// HTTPS callable — charge winner via Stripe after auction ends
exports.processPayment = functions.https.onCall(async (data, context) => {
    if (!context.auth)
        throw new functions.https.HttpsError('unauthenticated', 'Login required');
    const { auctionId, paymentMethodId } = data;
    const uid = context.auth.uid;
    const auctionDoc = await db.collection('auctions').doc(auctionId).get();
    if (!auctionDoc.exists)
        throw new functions.https.HttpsError('not-found', 'Auction not found');
    const auction = auctionDoc.data();
    if (auction.currentBidderId !== uid) {
        throw new functions.https.HttpsError('permission-denied', 'Not the auction winner');
    }
    const userDoc = await db.collection('users').doc(uid).get();
    const userData = userDoc.data();
    let stripeCustomerId = userData.stripeCustomerId;
    try {
        // Create or get Stripe customer
        if (!stripeCustomerId) {
            const customer = await stripe.customers.create({
                email: userData.email,
                name: userData.name,
                metadata: { uid },
            });
            stripeCustomerId = customer.id;
            await db.collection('users').doc(uid).update({ stripeCustomerId });
        }
        // Create payment intent
        const paymentIntent = await stripe.paymentIntents.create({
            amount: Math.round(auction.currentBid * 100), // cents
            currency: 'usd',
            customer: stripeCustomerId,
            payment_method: paymentMethodId,
            confirm: true,
            metadata: { auctionId, uid },
            return_url: 'bidlive://payment-return',
        });
        if (paymentIntent.status === 'succeeded') {
            // Update transaction to completed
            await db.collection('transactions')
                .where('auctionId', '==', auctionId)
                .where('userId', '==', uid)
                .where('type', '==', 'payment')
                .get()
                .then((snap) => {
                snap.docs.forEach((d) => d.ref.update({ status: 'completed' }));
            });
            // Notify seller
            await sendNotification(auction.sellerId, 'Payment received 💰', `Payment of $${auction.currentBid} received for "${auction.title}"`, { type: 'payment_received', auctionId });
            return { success: true, paymentIntentId: paymentIntent.id };
        }
        throw new functions.https.HttpsError('internal', 'Payment not completed');
    }
    catch (err) {
        // Notify buyer of failure
        await sendNotification(uid, 'Payment failed', `Payment for "${auction.title}" failed. Please try again.`, { type: 'payment_failed', auctionId });
        throw new functions.https.HttpsError('internal', err.message);
    }
});
// ─── 5. topUpWallet ──────────────────────────────────────────────────────────
exports.topUpWallet = functions.https.onCall(async (data, context) => {
    if (!context.auth)
        throw new functions.https.HttpsError('unauthenticated', 'Login required');
    const { amount, paymentMethodId } = data;
    const uid = context.auth.uid;
    if (!amount || amount < 1) {
        throw new functions.https.HttpsError('invalid-argument', 'Minimum top-up is $1');
    }
    const userDoc = await db.collection('users').doc(uid).get();
    const userData = userDoc.data();
    let stripeCustomerId = userData.stripeCustomerId;
    try {
        if (!stripeCustomerId) {
            const customer = await stripe.customers.create({
                email: userData.email, name: userData.name, metadata: { uid },
            });
            stripeCustomerId = customer.id;
            await db.collection('users').doc(uid).update({ stripeCustomerId });
        }
        const paymentIntent = await stripe.paymentIntents.create({
            amount: Math.round(amount * 100),
            currency: 'usd',
            customer: stripeCustomerId,
            payment_method: paymentMethodId,
            confirm: true,
            return_url: 'bidlive://wallet-return',
        });
        if (paymentIntent.status === 'succeeded') {
            await db.runTransaction(async (transaction) => {
                const userRef = db.collection('users').doc(uid);
                transaction.update(userRef, {
                    walletBalance: admin.firestore.FieldValue.increment(amount),
                });
                const txnRef = db.collection('transactions').doc();
                transaction.set(txnRef, {
                    userId: uid,
                    type: 'Top Up',
                    amount,
                    status: 'Completed',
                    date: admin.firestore.FieldValue.serverTimestamp(),
                    createdAt: admin.firestore.FieldValue.serverTimestamp(),
                });
            });
            return { success: true, newBalance: userData.walletBalance + amount };
        }
        throw new functions.https.HttpsError('internal', 'Payment not completed');
    }
    catch (err) {
        throw new functions.https.HttpsError('internal', err.message);
    }
});
// ─── 6. autoBid ──────────────────────────────────────────────────────────────
// When outbid, check for auto-bid rules and place counter-bid
exports.autoBid = functions.firestore
    .document('auctions/{auctionId}/bids/{bidId}')
    .onCreate(async (snap, context) => {
    var _a;
    const { auctionId } = context.params;
    const newBid = snap.data();
    // Get all active auto-bids for this auction
    const autoBidsSnap = await db
        .collection('auto_bids')
        .where('auctionId', '==', auctionId)
        .where('isActive', '==', true)
        .get();
    for (const autoBidDoc of autoBidsSnap.docs) {
        const autoBid = autoBidDoc.data();
        // Skip if this is the user's own bid
        if (autoBid.userId === newBid.bidderId)
            continue;
        const counterAmount = newBid.amount + MIN_BID_INCREMENT;
        const auctionDoc = await db.collection('auctions').doc(auctionId).get();
        const auctionData = auctionDoc.data();
        if (counterAmount <= autoBid.maxAmount) {
            // Place auto counter-bid
            const userDoc = await db.collection('users').doc(autoBid.userId).get();
            const userName = ((_a = userDoc.data()) === null || _a === void 0 ? void 0 : _a.name) || 'Anonymous';
            const maskedName = maskName(userName);
            await db
                .collection('auctions')
                .doc(auctionId)
                .collection('bids')
                .add({
                bidderId: autoBid.userId,
                bidderName: maskedName,
                amount: counterAmount,
                timestamp: admin.firestore.FieldValue.serverTimestamp(),
                isAutoBid: true,
            });
            console.log(`Auto-bid placed: $${counterAmount} for ${autoBid.userId} on ${auctionId}`);
        }
        else {
            // Max amount reached — deactivate auto-bid
            await autoBidDoc.ref.update({ isActive: false });
            await sendNotification(autoBid.userId, 'Auto-bid limit reached', `Your maximum auto-bid of $${autoBid.maxAmount} was reached on "${auctionData === null || auctionData === void 0 ? void 0 : auctionData.title}"`, { type: 'auto_bid_ended', auctionId });
        }
    }
});
// ─── 7. sendEndingSoonReminders ──────────────────────────────────────────────
exports.sendEndingSoonReminders = functions.pubsub
    .schedule('every 15 minutes')
    .onRun(async () => {
    var _a;
    const now = admin.firestore.Timestamp.now();
    const in30min = admin.firestore.Timestamp.fromMillis(now.toMillis() + 30 * 60 * 1000);
    const endingSoonSnap = await db
        .collection('auctions')
        .where('status', '==', 'live')
        .where('endTime', '>', now)
        .where('endTime', '<=', in30min)
        .get();
    for (const doc of endingSoonSnap.docs) {
        const auction = doc.data();
        // Notify current highest bidder to stay vigilant
        if (auction.currentBidderId) {
            await sendNotification(auction.currentBidderId, 'You\'re winning! ⏰', `"${auction.title}" ends in 30 minutes. Stay on top!`, { type: 'ending_soon', auctionId: doc.id });
        }
        // Notify watchers
        const watchersSnap = await db
            .collectionGroup('watchlist')
            .where('auctionId', '==', doc.id)
            .get();
        for (const watcherDoc of watchersSnap.docs) {
            const watcherUserId = (_a = watcherDoc.ref.parent.parent) === null || _a === void 0 ? void 0 : _a.id;
            if (watcherUserId && watcherUserId !== auction.currentBidderId) {
                await sendNotification(watcherUserId, 'Ending soon ⏰', `"${auction.title}" ends in 30 minutes! Current bid: $${auction.currentBid}`, { type: 'ending_soon', auctionId: doc.id });
            }
        }
    }
    console.log(`Sent reminders for ${endingSoonSnap.size} auctions`);
});
// ─── 8. onUserCreated ────────────────────────────────────────────────────────
exports.onUserCreated = functions.auth.user().onCreate(async (user) => {
    const userDoc = {
        uid: user.uid,
        name: user.displayName || 'New User',
        email: user.email || '',
        avatarUrl: user.photoURL || null,
        role: 'bidder',
        walletBalance: 0,
        rating: 0,
        reviewCount: 0,
        fcmToken: null,
        stripeCustomerId: null,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    await db.collection('users').doc(user.uid).set(userDoc, { merge: true });
    console.log(`User doc created for: ${user.uid}`);
});
// ─── HELPER: Mask name for privacy ───────────────────────────────────────────
function maskName(name) {
    const parts = name.trim().split(' ');
    if (parts.length === 0)
        return '***';
    if (parts.length === 1) {
        return parts[0].length > 2
            ? `${parts[0].substring(0, 2)}***`
            : `${parts[0][0]}***`;
    }
    return `${parts[0]} ${parts[1][0]}***`;
}
//# sourceMappingURL=index.js.map