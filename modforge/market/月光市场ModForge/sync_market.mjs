#!/usr/bin/env node
// 把 市场/插件/*.mfmod 同步到本地市场服务器（市场/server/data）。
// 读取每个包里的 mod.json，生成 index.json；服务器启动前跑一次即可。
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const PLUGINS = path.join(ROOT, '插件');
const SERVER = path.join(ROOT, 'server');
const DATA = path.join(SERVER, 'data');
const MODS = path.join(DATA, 'mods');
const INDEX = path.join(DATA, 'index.json');

function readZipEntry(file, wanted) {
  const buf = fs.readFileSync(file);
  let eocd = -1;
  for (let i = buf.length - 22; i >= 0; i--) {
    if (buf.readUInt32LE(i) === 0x06054b50) { eocd = i; break; }
  }
  if (eocd < 0) throw new Error('not a zip: ' + file);
  const count = buf.readUInt16LE(eocd + 10);
  const cdOff = buf.readUInt32LE(eocd + 16);
  let p = cdOff;
  for (let i = 0; i < count; i++) {
    if (buf.readUInt32LE(p) !== 0x02014b50) throw new Error('bad central dir: ' + file);
    const method = buf.readUInt16LE(p + 10);
    const compSize = buf.readUInt32LE(p + 20);
    const nl = buf.readUInt16LE(p + 28);
    const el = buf.readUInt16LE(p + 30);
    const cl = buf.readUInt16LE(p + 32);
    const localOff = buf.readUInt32LE(p + 42);
    const name = buf.subarray(p + 46, p + 46 + nl).toString('utf8');
    if (name === wanted) {
      const lnl = buf.readUInt16LE(localOff + 26);
      const lel = buf.readUInt16LE(localOff + 28);
      const dataStart = localOff + 30 + lnl + lel;
      const raw = buf.subarray(dataStart, dataStart + compSize);
      return method === 0 ? raw : zlib.inflateRawSync(raw);
    }
    p += 46 + nl + el + cl;
  }
  return null;
}

fs.mkdirSync(MODS, { recursive: true });
let old = { mods: [] };
try { old = JSON.parse(fs.readFileSync(INDEX, 'utf8')); } catch {}
const oldMap = new Map((old.mods || []).map((m) => [m.id + '@' + m.version, m.downloads || 0]));

const mods = [];
const seen = new Map();
const files = fs.existsSync(PLUGINS) ? fs.readdirSync(PLUGINS).filter((f) => f.endsWith('.mfmod')) : [];
for (const file of files) {
  const abs = path.join(PLUGINS, file);
  let meta;
  try {
    const raw = readZipEntry(abs, 'mod.json');
    if (!raw) { console.warn('[skip] no mod.json:', file); continue; }
    meta = JSON.parse(raw.toString('utf8'));
  } catch (e) {
    console.warn('[skip]', file, e.message);
    continue;
  }
  const id = String(meta.id || file.replace(/\.mfmod$/, ''));
  const version = String(meta.version || '1.0.0');
  const mtime = fs.statSync(abs).mtimeMs;
  if (seen.has(id) && seen.get(id) >= mtime) {
    console.log(`[skip] duplicate id=${id}, keep newer file`);
    continue;
  }
  seen.set(id, mtime);
  const dir = path.join(MODS, id);
  fs.mkdirSync(dir, { recursive: true });
  const rel = `${id}/${version}.mfmod`;
  fs.copyFileSync(abs, path.join(MODS, rel));
  const buf = fs.readFileSync(abs);
  mods.push({
    id,
    name: meta.name || id,
    version,
    author: meta.author || '匿名',
    description: meta.description || '',
    tags: Array.isArray(meta.tags) ? meta.tags : [],
    game: meta.game || '0.3.13',
    api: Number(meta.api || 1),
    file: rel,
    size: buf.length,
    sha256: crypto.createHash('sha256').update(buf).digest('hex'),
    downloads: oldMap.get(id + '@' + version) || 0,
    updated: new Date().toISOString()
  });
  console.log(`[sync] ${id} v${version} <- ${file}`);
}

fs.writeFileSync(INDEX, JSON.stringify({ mods }, null, 2), 'utf8');
console.log(`[sync] ${mods.length} plugins -> ${INDEX}`);