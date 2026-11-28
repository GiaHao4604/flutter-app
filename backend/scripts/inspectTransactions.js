const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
const { pool } = require('../src/config/db');

async function check() {
  const [trans] = await pool.query(`
    SELECT t.id, t.item_id, t.giver_id, t.receiver_id, t.status, i.title, t.created_at, t.updated_at
    FROM transactions t
    JOIN items i ON t.item_id = i.id
    ORDER BY t.id DESC
  `);
  console.log('--- TRANSACTIONS IN DB ---');
  console.log(JSON.stringify(trans, null, 2));

  const [items] = await pool.query('SELECT id, title, user_id, status FROM items');
  console.log('--- ITEMS IN DB ---');
  console.log(JSON.stringify(items, null, 2));

  await pool.end();
}

check().catch(console.error);
