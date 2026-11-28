const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });
const { pool } = require('../src/config/db');

async function checkMessages() {
  const [messages] = await pool.query(`
    SELECT id, conversation_id, sender_id, message, shared_post_id, created_at
    FROM messages
    ORDER BY id DESC
    LIMIT 10
  `);
  console.log('--- LATEST 10 MESSAGES ---');
  console.log(JSON.stringify(messages, null, 2));
  await pool.end();
}

checkMessages().catch(console.error);
