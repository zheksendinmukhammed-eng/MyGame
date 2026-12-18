'use strict';

const http = require('http');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const PORT = process.env.PORT ? Number(process.env.PORT) : 8080;
const DATA_FILE = path.join(__dirname, 'data.json');

const STARTING_BALANCE = 1000;

function loadData() {
  try {
    return JSON.parse(fs.readFileSync(DATA_FILE, 'utf8'));
  } catch (e) {
    return { users: {}, tokens: {}, transactions: {} };
  }
}

let state = loadData();

function saveData() {
  const tmp = DATA_FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(state, null, 2));
  fs.renameSync(tmp, DATA_FILE);
}

function hashPassword(password, salt) {
  return crypto.scryptSync(password, salt, 32).toString('hex');
}

function newUser(username, password) {
  const salt = crypto.randomBytes(16).toString('hex');
  return {
    username,
    salt,
    passwordHash: hashPassword(password, salt),
    balance: STARTING_BALANCE,
    createdAt: new Date().toISOString(),
  };
}

function sendJson(res, status, body) {
  const data = JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
  });
  res.end(data);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', (chunk) => {
      raw += chunk;
      if (raw.length > 1e6) {
        reject(new Error('body too large'));
        req.destroy();
      }
    });
    req.on('end', () => {
      if (!raw) return resolve({});
      try {
        resolve(JSON.parse(raw));
      } catch (e) {
        reject(new Error('invalid JSON'));
      }
    });
    req.on('error', reject);
  });
}

function authUser(req) {
  const header = req.headers['authorization'] || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return null;
  const username = state.tokens[token];
  if (!username) return null;
  return state.users[username] || null;
}

function addTransaction(username, type, amount, balanceAfter) {
  if (!state.transactions[username]) state.transactions[username] = [];
  state.transactions[username].unshift({
    id: crypto.randomUUID(),
    type,
    amount,
    balanceAfter,
    at: new Date().toISOString(),
  });
  if (state.transactions[username].length > 200) {
    state.transactions[username].length = 200;
  }
}

function publicUser(u) {
  return { username: u.username, balance: u.balance };
}

function publicTransactions(username) {
  return state.transactions[username] || [];
}

const routes = {
  'POST /api/register': async (req, res, body) => {
    const username = String(body.username || '').trim();
    const password = String(body.password || '');
    if (username.length < 3 || username.length > 24) {
      return sendJson(res, 400, { error: 'Логин должен быть от 3 до 24 символов' });
    }
    if (password.length < 4) {
      return sendJson(res, 400, { error: 'Пароль должен быть не короче 4 символов' });
    }
    if (state.users[username]) {
      return sendJson(res, 409, { error: 'Такой логин уже занят' });
    }
    state.users[username] = newUser(username, password);
    const token = crypto.randomBytes(24).toString('hex');
    state.tokens[token] = username;
    addTransaction(username, 'signup_bonus', STARTING_BALANCE, STARTING_BALANCE);
    saveData();
    sendJson(res, 200, { token, user: publicUser(state.users[username]) });
  },

  'POST /api/login': async (req, res, body) => {
    const username = String(body.username || '').trim();
    const password = String(body.password || '');
    const user = state.users[username];
    if (!user || hashPassword(password, user.salt) !== user.passwordHash) {
      return sendJson(res, 401, { error: 'Неверный логин или пароль' });
    }
    const token = crypto.randomBytes(24).toString('hex');
    state.tokens[token] = username;
    saveData();
    sendJson(res, 200, { token, user: publicUser(user) });
  },

  'GET /api/me': async (req, res) => {
    const user = authUser(req);
    if (!user) return sendJson(res, 401, { error: 'Не авторизован' });
    sendJson(res, 200, { user: publicUser(user) });
  },

  'POST /api/deposit': async (req, res, body) => {
    const user = authUser(req);
    if (!user) return sendJson(res, 401, { error: 'Не авторизован' });
    const amount = Math.floor(Number(body.amount));
    if (!Number.isFinite(amount) || amount <= 0 || amount > 1e9) {
      return sendJson(res, 400, { error: 'Неверная сумма' });
    }
    user.balance += amount;
    addTransaction(user.username, 'deposit', amount, user.balance);
    saveData();
    sendJson(res, 200, { user: publicUser(user) });
  },

  'POST /api/withdraw': async (req, res, body) => {
    const user = authUser(req);
    if (!user) return sendJson(res, 401, { error: 'Не авторизован' });
    const amount = Math.floor(Number(body.amount));
    if (!Number.isFinite(amount) || amount <= 0 || amount > 1e9) {
      return sendJson(res, 400, { error: 'Неверная сумма' });
    }
    if (user.balance < amount) {
      return sendJson(res, 400, { error: 'Недостаточно средств' });
    }
    user.balance -= amount;
    addTransaction(user.username, 'withdraw', -amount, user.balance);
    saveData();
    sendJson(res, 200, { user: publicUser(user) });
  },

  'GET /api/transactions': async (req, res) => {
    const user = authUser(req);
    if (!user) return sendJson(res, 401, { error: 'Не авторизован' });
    sendJson(res, 200, { transactions: publicTransactions(user.username) });
  },

  'POST /api/game/settle': async (req, res, body) => {
    const user = authUser(req);
    if (!user) return sendJson(res, 401, { error: 'Не авторизован' });
    const bet = Math.floor(Number(body.bet));
    const result = String(body.result || '');
    if (!Number.isFinite(bet) || bet <= 0) {
      return sendJson(res, 400, { error: 'Неверная ставка' });
    }
    const multipliers = { win: 2, blackjack: 2.5, push: 1, lose: 0 };
    if (!(result in multipliers)) {
      return sendJson(res, 400, { error: 'Неверный результат' });
    }
    const payout = Math.floor(bet * multipliers[result]);
    user.balance += payout;
    addTransaction(user.username, 'game_' + result, payout - bet, user.balance);
    saveData();
    sendJson(res, 200, { user: publicUser(user), payout });
  },
};

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const key = req.method + ' ' + url.pathname;
  const handler = routes[key];
  if (!handler) return sendJson(res, 404, { error: 'Не найдено' });
  if (req.method === 'OPTIONS') return sendJson(res, 200, {});
  try {
    const body = req.method === 'POST' ? await readBody(req) : {};
    await handler(req, res, body);
  } catch (e) {
    sendJson(res, 400, { error: e.message || 'Ошибка сервера' });
  }
});

server.listen(PORT, () => {
  console.log('Bank server listening on http://0.0.0.0:' + PORT);
});
