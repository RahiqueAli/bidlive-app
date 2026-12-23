import http from 'http';
import express from 'express';
import cors from 'cors';
import dotenv from 'dotenv';
import { WebSocketServer, WebSocket } from 'ws';
import { pool } from './db';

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

// Health check (verifies Neon DB connection)
app.get('/health', async (_req, res) => {
  try {
    await pool.query('SELECT 1');
    res.json({ ok: true, db: 'connected' });
  } catch (err) {
    console.error('Health check failed:', err);
    res.status(500).json({ ok: false, error: 'Database connection failed' });
  }
});

// List auctions
app.get('/auctions', async (_req, res) => {
  try {
    const result = await pool.query(
      'SELECT * FROM auctions ORDER BY created_at DESC'
    );
    res.json(result.rows);
  } catch (err) {
    console.error('GET /auctions error:', err);
    res.status(500).json({ error: 'Failed to fetch auctions' });
  }
});

// Create auction
app.post('/auctions', async (req, res) => {
  const {
    seller_id,
    title,
    description,
    category,
    image_urls,
    starting_price,
    buy_it_now_price,
    end_time,
  } = req.body;

  if (!seller_id || !title || starting_price == null || !end_time) {
    res.status(400).json({ error: 'Missing required auction fields' });
    return;
  }

  try {
    const result = await pool.query(
      `INSERT INTO auctions (
        seller_id, title, description, category, image_urls,
        starting_price, current_bid, buy_it_now_price, end_time
      ) VALUES ($1,$2,$3,$4,$5,$6,$6,$7,$8)
      RETURNING *`,
      [
        seller_id,
        title,
        description ?? '',
        category ?? null,
        image_urls ?? [],
        starting_price,
        buy_it_now_price ?? null,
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

// Place a bid (atomic PostgreSQL transaction)
app.post('/auctions/:id/bids', async (req, res) => {
  const auctionId = req.params.id;
  const { bidder_id, bidder_name, amount } = req.body;

  if (!bidder_id || !bidder_name || typeof amount !== 'number' || amount <= 0) {
    res.status(400).json({ error: 'Invalid bid payload' });
    return;
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const auctionRes = await client.query(
      'SELECT * FROM auctions WHERE id = $1 FOR UPDATE',
      [auctionId]
    );
    if (auctionRes.rowCount === 0) {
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
      [auctionId, bidder_id, bidder_name, amount]
    );

    const updatedRes = await client.query(
      `UPDATE auctions
       SET current_bid = $1,
           current_bidder_id = $2,
           current_bidder_name = $3,
           bid_count = bid_count + 1
       WHERE id = $4
       RETURNING *`,
      [amount, bidder_id, bidder_name, auctionId]
    );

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

const port = Number(process.env.PORT) || 3000;
server.listen(port, () => {
  console.log(`BidLive backend listening on port ${port}`);
});
