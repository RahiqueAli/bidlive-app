import http from 'http';
import crypto from 'crypto';
import express from 'express';
import cors from 'cors';
import dotenv from 'dotenv';
import bcrypt from 'bcryptjs';
import { WebSocketServer, WebSocket } from 'ws';
import { pool } from './db';
import { AuthRequest, requireAdmin, requireAuth, signToken } from './auth';

dotenv.config();

const app = express();
app.use(cors());
app.use(express.json());

const server = http.createServer(app);
const wss = new WebSocketServer({ server });

function broadcast(event: string, payload: unknown) {
  const message = JSON.stringify({ event, payload });
  for (const client of wss.clients) {
    if (client.readyState === WebSocket.OPEN) {
      client.send(message);
    }
  }
}

wss.on('connection', (socket) => {
  socket.send(JSON.stringify({ event: 'connected', payload: { ok: true } }));
});

const PUBLIC_USER_COLS =
  'id, name, email, role, wallet_balance, fcm_token, avatar_url, created_at';

// ─── Health ──────────────────────────────────────────────────────────────────

app.get('/health', async (_req, res) => {
  try {
    await pool.query('SELECT 1');
    res.json({ ok: true, db: 'connected' });
  } catch (err) {
    console.error('Health check failed:', err);
    res.status(500).json({ ok: false, error: 'Database connection failed' });
  }
});

// ─── Auth ────────────────────────────────────────────────────────────────────

app.post('/auth/register', async (req, res) => {
  const { name, email, password } = req.body;
  if (!name || !email || !password || String(password).length < 6) {
    res.status(400).json({ error: 'Name, email, and password (6+ chars) are required' });
    return;
  }

  const normalizedEmail = String(email).trim().toLowerCase();
  try {
    const existing = await pool.query('SELECT id FROM users WHERE email = $1', [
      normalizedEmail,
    ]);
    if ((existing.rowCount ?? 0) > 0) {
      res.status(409).json({ error: 'Email is already registered' });
      return;
    }

    const id = crypto.randomUUID();
    const passwordHash = await bcrypt.hash(String(password), 10);
    const result = await pool.query(
      `INSERT INTO users (id, name, email, password_hash, role, wallet_balance)
       VALUES ($1, $2, $3, $4, 'user', 0.00)
       RETURNING ${PUBLIC_USER_COLS}`,
      [id, String(name).trim(), normalizedEmail, passwordHash]
    );

    const user = result.rows[0];
    const token = signToken({
      userId: user.id,
      email: user.email,
      name: user.name,
      role: user.role,
    });
    res.status(201).json({ token, user });
  } catch (err) {
    console.error('POST /auth/register error:', err);
    res.status(500).json({ error: 'Registration failed' });
  }
});

app.post('/auth/login', async (req, res) => {
  const { email, password } = req.body;
  if (!email || !password) {
    res.status(400).json({ error: 'Email and password are required' });
    return;
  }

  const normalizedEmail = String(email).trim().toLowerCase();
  try {
    const result = await pool.query(
      `SELECT ${PUBLIC_USER_COLS}, password_hash FROM users WHERE email = $1`,
      [normalizedEmail]
    );
    if ((result.rowCount ?? 0) === 0) {
      res.status(401).json({ error: 'Invalid email or password' });
      return;
    }

    const row = result.rows[0];
    if (!row.password_hash) {
      res.status(401).json({ error: 'Password login not available for this account' });
      return;
    }

    const valid = await bcrypt.compare(String(password), row.password_hash);
    if (!valid) {
      res.status(401).json({ error: 'Invalid email or password' });
      return;
    }

    const { password_hash: _hash, ...user } = row;
    const token = signToken({
      userId: user.id,
      email: user.email,
      name: user.name,
      role: user.role,
    });
    res.json({ token, user });
  } catch (err) {
    console.error('POST /auth/login error:', err);
    res.status(500).json({ error: 'Login failed' });
  }
});

app.get('/auth/me', requireAuth, async (req: AuthRequest, res) => {
  try {
    const result = await pool.query(
      `SELECT ${PUBLIC_USER_COLS} FROM users WHERE id = $1`,
      [req.user!.userId]
    );
    if ((result.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'User not found' });
      return;
    }
    res.json(result.rows[0]);
  } catch (err) {
    console.error('GET /auth/me error:', err);
    res.status(500).json({ error: 'Failed to load profile' });
  }
});

app.patch('/auth/me', requireAuth, async (req: AuthRequest, res) => {
  const { name, avatar_url, fcm_token } = req.body;
  try {
    const result = await pool.query(
      `UPDATE users
       SET name = COALESCE($1, name),
           avatar_url = COALESCE($2, avatar_url),
           fcm_token = COALESCE($3, fcm_token)
       WHERE id = $4
       RETURNING ${PUBLIC_USER_COLS}`,
      [name ?? null, avatar_url ?? null, fcm_token ?? null, req.user!.userId]
    );
    res.json(result.rows[0]);
  } catch (err) {
    console.error('PATCH /auth/me error:', err);
    res.status(500).json({ error: 'Failed to update profile' });
  }
});

// ─── Auctions ────────────────────────────────────────────────────────────────

app.get('/auctions', async (req, res) => {
  const { status, category, q, seller_id } = req.query;
  const conditions: string[] = [];
  const params: unknown[] = [];

  if (status && typeof status === 'string') {
    params.push(status);
    conditions.push(`status = $${params.length}`);
  }
  if (category && typeof category === 'string' && category !== 'All') {
    params.push(category);
    conditions.push(`category = $${params.length}`);
  }
  if (seller_id && typeof seller_id === 'string') {
    params.push(seller_id);
    conditions.push(`seller_id = $${params.length}`);
  }
  if (q && typeof q === 'string' && q.trim().length > 0) {
    params.push(`%${q.trim()}%`);
    conditions.push(`(title ILIKE $${params.length} OR description ILIKE $${params.length})`);
  }

  const where = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
  try {
    const result = await pool.query(
      `SELECT * FROM auctions ${where} ORDER BY created_at DESC`,
      params
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /auctions error:', err);
    res.status(500).json({ error: 'Failed to fetch auctions' });
  }
});

app.get('/auctions/:id', async (req, res) => {
  try {
    const result = await pool.query('SELECT * FROM auctions WHERE id = $1', [
      req.params.id,
    ]);
    if ((result.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'Auction not found' });
      return;
    }
    res.json(result.rows[0]);
  } catch (err) {
    console.error('GET /auctions/:id error:', err);
    res.status(500).json({ error: 'Failed to fetch auction' });
  }
});

app.post('/auctions', requireAuth, async (req: AuthRequest, res) => {
  const {
    title,
    description,
    category,
    image_urls,
    starting_price,
    buy_it_now_price,
    end_time,
    start_time,
  } = req.body;

  if (!title || starting_price == null || !end_time) {
    res.status(400).json({ error: 'Missing required auction fields' });
    return;
  }

  try {
    const result = await pool.query(
      `INSERT INTO auctions (
        seller_id, title, description, category, image_urls,
        starting_price, current_bid, buy_it_now_price, start_time, end_time, status
      ) VALUES ($1,$2,$3,$4,$5,$6,$6,$7,COALESCE($8, NOW()),$9,'live')
      RETURNING *`,
      [
        req.user!.userId,
        title,
        description ?? '',
        category ?? null,
        image_urls ?? [],
        Number(starting_price),
        buy_it_now_price != null ? Number(buy_it_now_price) : null,
        start_time ?? null,
        end_time,
      ]
    );
    const auction = result.rows[0];
    broadcast('auction_created', auction);
    res.status(201).json(auction);
  } catch (err) {
    console.error('POST /auctions error:', err);
    res.status(500).json({ error: 'Failed to create auction' });
  }
});

app.patch('/auctions/:id', requireAuth, async (req: AuthRequest, res) => {
  const { title, description, category, image_urls, buy_it_now_price, status } = req.body;
  try {
    const existing = await pool.query('SELECT seller_id FROM auctions WHERE id = $1', [
      req.params.id,
    ]);
    if ((existing.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'Auction not found' });
      return;
    }
    if (
      existing.rows[0].seller_id !== req.user!.userId &&
      req.user!.role !== 'admin'
    ) {
      res.status(403).json({ error: 'Not authorized to update this auction' });
      return;
    }

    const result = await pool.query(
      `UPDATE auctions
       SET title = COALESCE($1, title),
           description = COALESCE($2, description),
           category = COALESCE($3, category),
           image_urls = COALESCE($4, image_urls),
           buy_it_now_price = COALESCE($5, buy_it_now_price),
           status = COALESCE($6, status)
       WHERE id = $7
       RETURNING *`,
      [
        title ?? null,
        description ?? null,
        category ?? null,
        image_urls ?? null,
        buy_it_now_price != null ? Number(buy_it_now_price) : null,
        status ?? null,
        req.params.id,
      ]
    );
    broadcast('auction_updated', result.rows[0]);
    res.json(result.rows[0]);
  } catch (err) {
    console.error('PATCH /auctions/:id error:', err);
    res.status(500).json({ error: 'Failed to update auction' });
  }
});

app.delete('/auctions/:id', requireAuth, async (req: AuthRequest, res) => {
  try {
    const existing = await pool.query('SELECT seller_id FROM auctions WHERE id = $1', [
      req.params.id,
    ]);
    if ((existing.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'Auction not found' });
      return;
    }
    if (
      existing.rows[0].seller_id !== req.user!.userId &&
      req.user!.role !== 'admin'
    ) {
      res.status(403).json({ error: 'Not authorized to delete this auction' });
      return;
    }

    await pool.query('DELETE FROM auctions WHERE id = $1', [req.params.id]);
    broadcast('auction_deleted', { id: req.params.id });
    res.json({ ok: true });
  } catch (err) {
    console.error('DELETE /auctions/:id error:', err);
    res.status(500).json({ error: 'Failed to delete auction' });
  }
});

app.post('/auctions/:id/cancel', requireAuth, async (req: AuthRequest, res) => {
  try {
    const existing = await pool.query('SELECT seller_id FROM auctions WHERE id = $1', [
      req.params.id,
    ]);
    if ((existing.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'Auction not found' });
      return;
    }
    if (
      existing.rows[0].seller_id !== req.user!.userId &&
      req.user!.role !== 'admin'
    ) {
      res.status(403).json({ error: 'Not authorized to cancel this auction' });
      return;
    }

    const result = await pool.query(
      `UPDATE auctions SET status = 'cancelled' WHERE id = $1 RETURNING *`,
      [req.params.id]
    );
    broadcast('auction_updated', result.rows[0]);
    res.json(result.rows[0]);
  } catch (err) {
    console.error('POST /auctions/:id/cancel error:', err);
    res.status(500).json({ error: 'Failed to cancel auction' });
  }
});

app.post('/auctions/:id/restart', requireAuth, async (req: AuthRequest, res) => {
  const { duration_hours = 24 } = req.body;
  try {
    const existing = await pool.query('SELECT seller_id FROM auctions WHERE id = $1', [
      req.params.id,
    ]);
    if ((existing.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'Auction not found' });
      return;
    }
    if (
      existing.rows[0].seller_id !== req.user!.userId &&
      req.user!.role !== 'admin'
    ) {
      res.status(403).json({ error: 'Not authorized to restart this auction' });
      return;
    }

    const hours = Math.max(1, Number(duration_hours) || 24);
    const result = await pool.query(
      `UPDATE auctions
       SET status = 'live',
           start_time = NOW(),
           end_time = NOW() + ($1 || ' hours')::INTERVAL
       WHERE id = $2
       RETURNING *`,
      [hours, req.params.id]
    );
    broadcast('auction_updated', result.rows[0]);
    res.json(result.rows[0]);
  } catch (err) {
    console.error('POST /auctions/:id/restart error:', err);
    res.status(500).json({ error: 'Failed to restart auction' });
  }
});

// ─── Bids & Buy Now ──────────────────────────────────────────────────────────

app.get('/auctions/:id/bids', async (req, res) => {
  try {
    const result = await pool.query(
      `SELECT * FROM bids WHERE auction_id = $1 ORDER BY amount DESC, created_at DESC`,
      [req.params.id]
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /auctions/:id/bids error:', err);
    res.status(500).json({ error: 'Failed to fetch bids' });
  }
});

app.post('/auctions/:id/bids', requireAuth, async (req: AuthRequest, res) => {
  const auctionId = req.params.id;
  const amount = Number(req.body.amount);

  if (!Number.isFinite(amount) || amount <= 0) {
    res.status(400).json({ error: 'Valid positive bid amount is required' });
    return;
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const auctionRes = await client.query(
      'SELECT * FROM auctions WHERE id = $1 FOR UPDATE',
      [auctionId]
    );
    if ((auctionRes.rowCount ?? 0) === 0) {
      await client.query('ROLLBACK');
      res.status(404).json({ error: 'Auction not found' });
      return;
    }

    const auction = auctionRes.rows[0];
    if (auction.status !== 'live' || new Date(auction.end_time) <= new Date()) {
      await client.query('ROLLBACK');
      res.status(400).json({ error: 'Auction is not live' });
      return;
    }
    if (auction.seller_id === req.user!.userId) {
      await client.query('ROLLBACK');
      res.status(400).json({ error: 'You cannot bid on your own auction' });
      return;
    }

    const currentBid = Number(auction.current_bid);
    if (amount <= currentBid) {
      await client.query('ROLLBACK');
      res.status(400).json({ error: `Bid must be greater than ${currentBid}` });
      return;
    }

    const bidRes = await client.query(
      `INSERT INTO bids (auction_id, bidder_id, bidder_name, amount)
       VALUES ($1, $2, $3, $4)
       RETURNING *`,
      [auctionId, req.user!.userId, req.user!.name, amount]
    );

    const updatedRes = await client.query(
      `UPDATE auctions
       SET current_bid = $1,
           current_bidder_id = $2,
           current_bidder_name = $3,
           bid_count = bid_count + 1
       WHERE id = $4
       RETURNING *`,
      [amount, req.user!.userId, req.user!.name, auctionId]
    );

    // Notify previous highest bidder
    if (auction.current_bidder_id && auction.current_bidder_id !== req.user!.userId) {
      await client.query(
        `INSERT INTO notifications (user_id, type, title, message, auction_id)
         VALUES ($1, 'outbid', 'You were outbid!', $2, $3)`,
        [
          auction.current_bidder_id,
          `${req.user!.name} placed a higher bid of ${amount} on "${auction.title}".`,
          auctionId,
        ]
      );
    }

    await client.query('COMMIT');

    const payload = { auction: updatedRes.rows[0], bid: bidRes.rows[0] };
    broadcast('bid_placed', payload);
    res.status(201).json(payload);
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('POST /auctions/:id/bids error:', err);
    res.status(500).json({ error: 'Failed to place bid' });
  } finally {
    client.release();
  }
});

app.post('/auctions/:id/buy-now', requireAuth, async (req: AuthRequest, res) => {
  const auctionId = req.params.id;
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const auctionRes = await client.query(
      'SELECT * FROM auctions WHERE id = $1 FOR UPDATE',
      [auctionId]
    );
    if ((auctionRes.rowCount ?? 0) === 0) {
      await client.query('ROLLBACK');
      res.status(404).json({ error: 'Auction not found' });
      return;
    }

    const auction = auctionRes.rows[0];
    if (auction.status !== 'live') {
      await client.query('ROLLBACK');
      res.status(400).json({ error: 'Auction is not live' });
      return;
    }
    if (auction.buy_it_now_price == null) {
      await client.query('ROLLBACK');
      res.status(400).json({ error: 'Buy It Now is not available for this auction' });
      return;
    }
    if (auction.seller_id === req.user!.userId) {
      await client.query('ROLLBACK');
      res.status(400).json({ error: 'You cannot buy your own auction' });
      return;
    }

    const price = Number(auction.buy_it_now_price);
    const updatedRes = await client.query(
      `UPDATE auctions
       SET status = 'ended',
           end_time = NOW(),
           current_bid = $1,
           current_bidder_id = $2,
           current_bidder_name = $3,
           bid_count = bid_count + 1
       WHERE id = $4
       RETURNING *`,
      [price, req.user!.userId, req.user!.name, auctionId]
    );

    await client.query(
      `INSERT INTO transactions (user_id, auction_id, type, amount, description)
       VALUES ($1, $2, 'buy_now', $3, $4)`,
      [req.user!.userId, auctionId, price, `Buy It Now: ${auction.title}`]
    );

    await client.query('COMMIT');
    broadcast('auction_ended', updatedRes.rows[0]);
    res.json(updatedRes.rows[0]);
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('POST /auctions/:id/buy-now error:', err);
    res.status(500).json({ error: 'Buy It Now failed' });
  } finally {
    client.release();
  }
});

// ─── Comments ────────────────────────────────────────────────────────────────

app.get('/auctions/:id/comments', async (req, res) => {
  try {
    const result = await pool.query(
      `SELECT * FROM comments WHERE auction_id = $1 ORDER BY created_at DESC`,
      [req.params.id]
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /auctions/:id/comments error:', err);
    res.status(500).json({ error: 'Failed to fetch comments' });
  }
});

app.post('/auctions/:id/comments', requireAuth, async (req: AuthRequest, res) => {
  const { text } = req.body;
  if (!text || !String(text).trim()) {
    res.status(400).json({ error: 'Comment text is required' });
    return;
  }
  try {
    const result = await pool.query(
      `INSERT INTO comments (auction_id, user_id, user_name, text)
       VALUES ($1, $2, $3, $4)
       RETURNING *`,
      [req.params.id, req.user!.userId, req.user!.name, String(text).trim()]
    );
    broadcast('comment_added', result.rows[0]);
    res.status(201).json(result.rows[0]);
  } catch (err) {
    console.error('POST /auctions/:id/comments error:', err);
    res.status(500).json({ error: 'Failed to add comment' });
  }
});

// ─── Offers ──────────────────────────────────────────────────────────────────

app.get('/auctions/:id/offers', requireAuth, async (req, res) => {
  try {
    const result = await pool.query(
      `SELECT * FROM offers WHERE auction_id = $1 ORDER BY created_at DESC`,
      [req.params.id]
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /auctions/:id/offers error:', err);
    res.status(500).json({ error: 'Failed to fetch offers' });
  }
});

app.post('/auctions/:id/offers', requireAuth, async (req: AuthRequest, res) => {
  const amount = Number(req.body.amount);
  const note = req.body.note ?? null;
  if (!Number.isFinite(amount) || amount <= 0) {
    res.status(400).json({ error: 'Valid positive offer amount is required' });
    return;
  }
  try {
    const result = await pool.query(
      `INSERT INTO offers (auction_id, buyer_id, buyer_name, amount, note)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING *`,
      [req.params.id, req.user!.userId, req.user!.name, amount, note]
    );
    broadcast('offer_created', result.rows[0]);
    res.status(201).json(result.rows[0]);
  } catch (err) {
    console.error('POST /auctions/:id/offers error:', err);
    res.status(500).json({ error: 'Failed to create offer' });
  }
});

app.patch('/auctions/:id/offers/:offerId', requireAuth, async (req: AuthRequest, res) => {
  const { status } = req.body;
  if (!['accepted', 'rejected'].includes(status)) {
    res.status(400).json({ error: 'Status must be accepted or rejected' });
    return;
  }
  try {
    const auctionRes = await pool.query('SELECT seller_id FROM auctions WHERE id = $1', [
      req.params.id,
    ]);
    if ((auctionRes.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'Auction not found' });
      return;
    }
    if (
      auctionRes.rows[0].seller_id !== req.user!.userId &&
      req.user!.role !== 'admin'
    ) {
      res.status(403).json({ error: 'Only the seller or admin can respond to offers' });
      return;
    }

    const result = await pool.query(
      `UPDATE offers SET status = $1 WHERE id = $2 AND auction_id = $3 RETURNING *`,
      [status, req.params.offerId, req.params.id]
    );
    if ((result.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'Offer not found' });
      return;
    }
    broadcast('offer_updated', result.rows[0]);
    res.json(result.rows[0]);
  } catch (err) {
    console.error('PATCH /auctions/:id/offers/:offerId error:', err);
    res.status(500).json({ error: 'Failed to update offer' });
  }
});

// ─── Watchlist ───────────────────────────────────────────────────────────────

app.get('/watchlist', requireAuth, async (req: AuthRequest, res) => {
  try {
    const result = await pool.query(
      `SELECT a.* FROM watchlist w
       JOIN auctions a ON a.id = w.auction_id
       WHERE w.user_id = $1
       ORDER BY w.created_at DESC`,
      [req.user!.userId]
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /watchlist error:', err);
    res.status(500).json({ error: 'Failed to fetch watchlist' });
  }
});

app.post('/watchlist/:auctionId', requireAuth, async (req: AuthRequest, res) => {
  try {
    await pool.query(
      `INSERT INTO watchlist (user_id, auction_id)
       VALUES ($1, $2)
       ON CONFLICT (user_id, auction_id) DO NOTHING`,
      [req.user!.userId, req.params.auctionId]
    );
    res.status(201).json({ ok: true });
  } catch (err) {
    console.error('POST /watchlist/:auctionId error:', err);
    res.status(500).json({ error: 'Failed to add to watchlist' });
  }
});

app.delete('/watchlist/:auctionId', requireAuth, async (req: AuthRequest, res) => {
  try {
    await pool.query(
      `DELETE FROM watchlist WHERE user_id = $1 AND auction_id = $2`,
      [req.user!.userId, req.params.auctionId]
    );
    res.json({ ok: true });
  } catch (err) {
    console.error('DELETE /watchlist/:auctionId error:', err);
    res.status(500).json({ error: 'Failed to remove from watchlist' });
  }
});

// ─── Transactions & Notifications ────────────────────────────────────────────

app.get('/transactions', requireAuth, async (req: AuthRequest, res) => {
  try {
    const result = await pool.query(
      `SELECT * FROM transactions WHERE user_id = $1 ORDER BY created_at DESC`,
      [req.user!.userId]
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /transactions error:', err);
    res.status(500).json({ error: 'Failed to fetch transactions' });
  }
});

app.get('/notifications', requireAuth, async (req: AuthRequest, res) => {
  try {
    const result = await pool.query(
      `SELECT * FROM notifications WHERE user_id = $1 ORDER BY created_at DESC LIMIT 50`,
      [req.user!.userId]
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /notifications error:', err);
    res.status(500).json({ error: 'Failed to fetch notifications' });
  }
});

app.patch('/notifications/:id/read', requireAuth, async (req: AuthRequest, res) => {
  try {
    const result = await pool.query(
      `UPDATE notifications SET is_read = TRUE
       WHERE id = $1 AND user_id = $2
       RETURNING *`,
      [req.params.id, req.user!.userId]
    );
    res.json(result.rows[0] ?? null);
  } catch (err) {
    console.error('PATCH /notifications/:id/read error:', err);
    res.status(500).json({ error: 'Failed to update notification' });
  }
});

// ─── Admin ───────────────────────────────────────────────────────────────────

app.get('/admin/users', requireAdmin, async (_req, res) => {
  try {
    const result = await pool.query(
      `SELECT ${PUBLIC_USER_COLS} FROM users ORDER BY created_at DESC`
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /admin/users error:', err);
    res.status(500).json({ error: 'Failed to fetch users' });
  }
});

app.patch('/admin/users/:id/role', requireAdmin, async (req, res) => {
  const { role } = req.body;
  if (!['user', 'admin'].includes(role)) {
    res.status(400).json({ error: 'Role must be user or admin' });
    return;
  }
  try {
    const result = await pool.query(
      `UPDATE users SET role = $1 WHERE id = $2 RETURNING ${PUBLIC_USER_COLS}`,
      [role, req.params.id]
    );
    if ((result.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'User not found' });
      return;
    }
    res.json(result.rows[0]);
  } catch (err) {
    console.error('PATCH /admin/users/:id/role error:', err);
    res.status(500).json({ error: 'Failed to update role' });
  }
});

app.patch('/admin/users/:id/balance', requireAdmin, async (req, res) => {
  const balance = Number(req.body.wallet_balance);
  if (!Number.isFinite(balance) || balance < 0) {
    res.status(400).json({ error: 'Valid non-negative balance required' });
    return;
  }
  try {
    const result = await pool.query(
      `UPDATE users SET wallet_balance = $1 WHERE id = $2 RETURNING ${PUBLIC_USER_COLS}`,
      [balance, req.params.id]
    );
    if ((result.rowCount ?? 0) === 0) {
      res.status(404).json({ error: 'User not found' });
      return;
    }
    res.json(result.rows[0]);
  } catch (err) {
    console.error('PATCH /admin/users/:id/balance error:', err);
    res.status(500).json({ error: 'Failed to update balance' });
  }
});

// ─── Auto-close expired live auctions every 30s ──────────────────────────────

async function closeExpiredAuctions() {
  try {
    const result = await pool.query(
      `UPDATE auctions
       SET status = 'ended'
       WHERE status = 'live' AND end_time <= NOW()
       RETURNING *`
    );
    for (const auction of result.rows) {
      broadcast('auction_ended', auction);
    }
  } catch (err) {
    console.error('closeExpiredAuctions error:', err);
  }
}

setInterval(closeExpiredAuctions, 30_000);

const port = Number(process.env.PORT) || 3000;
server.listen(port, () => {
  console.log(`BidLive backend listening on port ${port}`);
});
