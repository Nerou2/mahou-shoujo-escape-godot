#!/usr/bin/env node
// 月光工坊 Mod 市场服务器（零依赖）
// 启动: node server.mjs
// 默认 http://0.0.0.0:8899
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const DATA = path.join(ROOT, 'data');
const MODS = path.join(DATA, 'mods');
const INDEX = path.join(DATA, 'index.json');
const PUBLIC = path.join(ROOT, 'public');
const HUB = path.join(ROOT, '..', '插件');
const PORT = Number(process.env.PORT || 8899);
const HOST = process.env.HOST || '0.0.0.0';
const TOKEN = process.env.MODFORGE_TOKEN || '';

fs.mkdirSync(MODS, { recursive: true });
fs.mkdirSync(PUBLIC, { recursive: true });

function readIndex() {
  try {
    const j = JSON.parse(fs.readFileSync(INDEX, 'utf8'));
    if (j && Array.isArray(j.mods)) return j;
  } catch {}
  return { mods: [] };
}
function writeIndex(idx) {
  fs.writeFileSync(INDEX, JSON.stringify(idx, null, 2), 'utf8');
}
let index = readIndex();

function sendJson(res, code, obj) {
  const body = Buffer.from(JSON.stringify(obj), 'utf8');
  res.writeHead(code, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': body.length,
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'content-type,x-modforge-token',
    'Access-Control-Allow-Methods': 'GET,POST,OPTIONS'
  });
  res.end(body);
}

function safeId(id) {
  return /^[a-zA-Z0-9_-]{1,64}$/.test(id);
}

function readBody(req, limit = 80 * 1024 * 1024) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on('data', (c) => {
      total += c.length;
      if (total > limit) {
        reject(new Error('body too large'));
        req.destroy();
        return;
      }
      chunks.push(c);
    });
    req.on('end', () => resolve(Buffer.concat(chunks)));
    req.on('error', reject);
  });
}

function parseMultipart(buf, boundary) {
  const delim = Buffer.from('--' + boundary);
  const parts = [];
  let pos = 0;
  while (true) {
    const start = buf.indexOf(delim, pos);
    if (start < 0) break;
    let p = start + delim.length;
    if (buf.slice(p, p + 2).toString() === '--') break;
    if (buf.slice(p, p + 2).toString() === '\r\n') p += 2;
    const headEnd = buf.indexOf('\r\n\r\n', p);
    if (headEnd < 0) break;
    const head = buf.slice(p, headEnd).toString('utf8');
    const next = buf.indexOf(delim, headEnd + 4);
    if (next < 0) break;
    let dataEnd = next;
    if (buf.slice(dataEnd - 2, dataEnd).toString() === '\r\n') dataEnd -= 2;
    const data = buf.slice(headEnd + 4, dataEnd);
    const nameMatch = /name="([^"]*)"/i.exec(head);
    const fileMatch = /filename="([^"]*)"/i.exec(head);
    parts.push({
      name: nameMatch ? nameMatch[1] : '',
      filename: fileMatch ? fileMatch[1] : '',
      data
    });
    pos = next;
  }
  return parts;
}

function listMods() {
  return index.mods
    .slice()
    .sort((a, b) => String(b.updated || '').localeCompare(String(a.updated || '')));
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'content-type,x-modforge-token',
      'Access-Control-Allow-Methods': 'GET,POST,OPTIONS'
    });
    res.end();
    return;
  }

  try {
    if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
      const html = fs.readFileSync(path.join(PUBLIC, 'index.html'));
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Content-Length': html.length });
      res.end(html);
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/mods') {
      sendJson(res, 200, { mods: listMods() });
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/health') {
      sendJson(res, 200, { ok: true, version: '1.0.0', mods: index.mods.length, time: new Date().toISOString() });
      return;
    }

    const dl = /^\/api\/mods\/([a-zA-Z0-9_-]+)\/download$/.exec(url.pathname);
    if (req.method === 'GET' && dl) {
      const id = dl[1];
      const ver = url.searchParams.get('version');
      const item = index.mods.find((m) => m.id === id && (!ver || m.version === ver)) ||
        index.mods.find((m) => m.id === id);
      if (!item) {
        sendJson(res, 404, { error: 'mod not found' });
        return;
      }
      const file = path.join(MODS, item.file);
      if (!file.startsWith(MODS) || !fs.existsSync(file)) {
        sendJson(res, 404, { error: 'file missing' });
        return;
      }
      item.downloads = Number(item.downloads || 0) + 1;
      writeIndex(index);
      const stat = fs.statSync(file);
      res.writeHead(200, {
        'Content-Type': 'application/octet-stream',
        'Content-Length': stat.size,
        'Content-Disposition': `attachment; filename="${encodeURIComponent(item.id)}-${encodeURIComponent(item.version)}.mfmod"`,
        'Access-Control-Allow-Origin': '*'
      });
      fs.createReadStream(file).pipe(res);
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/mods') {
      if (TOKEN) {
        const got = req.headers['x-modforge-token'];
        if (got !== TOKEN) {
          sendJson(res, 403, { error: 'invalid token' });
          return;
        }
      }
      const ct = String(req.headers['content-type'] || '');
      const bm = /boundary=(?:"([^"]+)"|([^;]+))/i.exec(ct);
      if (!bm) {
        sendJson(res, 400, { error: 'multipart/form-data required' });
        return;
      }
      const boundary = bm[1] || bm[2];
      const body = await readBody(req);
      const parts = parseMultipart(body, boundary);
      const fields = {};
      let filePart = null;
      for (const p of parts) {
        if (p.filename) filePart = p;
        else fields[p.name] = p.data.toString('utf8').trim();
      }
      if (!filePart || !filePart.data.length) {
        sendJson(res, 400, { error: 'missing .mfmod file' });
        return;
      }
      const id = fields.id || path.basename(filePart.filename).replace(/\.(mfmod|zip)$/i, '');
      const version = fields.version || '1.0.0';
      if (!safeId(id)) {
        sendJson(res, 400, { error: 'id must match [a-zA-Z0-9_-]{1,64}' });
        return;
      }
      if (!/^[0-9A-Za-z._-]{1,32}$/.test(version)) {
        sendJson(res, 400, { error: 'bad version' });
        return;
      }
      const dir = path.join(MODS, id);
      fs.mkdirSync(dir, { recursive: true });
      const filename = `${version}.mfmod`;
      const abs = path.join(dir, filename);
      fs.writeFileSync(abs, filePart.data);
      // 上传同时落一份到 市场/插件，保证「一个文件夹就是本地市场」；
      // 下次启动本地市场时 sync_market.mjs 会把它同步回来。
      try {
        fs.mkdirSync(HUB, { recursive: true });
        fs.writeFileSync(path.join(HUB, id + '.mfmod'), filePart.data);
      } catch (e) {
        console.warn('[hub] 写入 市场/插件 失败:', e.message);
      }
      const rel = path.join(id, filename).replace(/\\/g, '/');
      const sha = crypto.createHash('sha256').update(filePart.data).digest('hex');
      const item = {
        id,
        name: fields.name || id,
        version,
        author: fields.author || '匿名',
        description: fields.description || '',
        tags: (fields.tags || '').split(/[,，]/).map((s) => s.trim()).filter(Boolean),
        game: fields.game || '0.3.13',
        api: Number(fields.api || 1),
        file: rel,
        size: filePart.data.length,
        sha256: sha,
        downloads: 0,
        updated: new Date().toISOString()
      };
      const old = index.mods.findIndex((m) => m.id === id && m.version === version);
      if (old >= 0) index.mods[old] = { ...item, downloads: index.mods[old].downloads || 0 };
      else index.mods.push(item);
      writeIndex(index);
      console.log(`[upload] ${id} v${version} ${filePart.data.length} bytes sha256=${sha.slice(0, 12)}…`);
      sendJson(res, 200, { ok: true, mod: item });
      return;
    }

    sendJson(res, 404, { error: 'not found' });
  } catch (e) {
    console.error(e);
    sendJson(res, 500, { error: String(e && e.message || e) });
  }
});

server.listen(PORT, HOST, () => {
  console.log('==================================================');
  console.log('  月光工坊 Mod 市场服务器');
  console.log('==================================================');
  console.log(`  本机:   http://127.0.0.1:${PORT}`);
  for (const [name, addrs] of Object.entries(os.networkInterfaces())) {
    for (const a of addrs || []) {
      if (a.family === 'IPv4' && !a.internal) console.log(`  局域网: http://${a.address}:${PORT}  (${name})`);
    }
  }
  console.log(`  模组数: ${index.mods.length}`);
  if (TOKEN) console.log('  上传令牌: 已启用（环境变量 MODFORGE_TOKEN）');
  console.log('  按 Ctrl+C 停止');
  console.log('==================================================');
});