// Try the example against a real engine in a browser: node tool/serve.mjs [port] [engine address]
// Serves example/build/web, passes /api to the engine, and answers /login with a toy token (password: demo).
import { createServer, request } from 'node:http';
import { createReadStream, existsSync, statSync } from 'node:fs';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';

const [port = 5210, engine = 'http://localhost:5199'] = process.argv.slice(2);
const root = fileURLToPath(new URL('../example/build/web', import.meta.url));
const types = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.css': 'text/css', '.png': 'image/png' };

createServer((req, res) => {
  const path = new URL(req.url, 'http://x').pathname;
  if (path === '/login') {
    let body = '';
    req.on('data', d => body += d).on('end', () => {
      const ok = JSON.parse(body || '{}').password === 'demo';
      res.writeHead(ok ? 200 : 401, { 'Content-Type': 'application/json' }).end(ok ? '{"token":"demo-token"}' : '{}');
    });
  } else if (path.startsWith('/api/')) {
    if (req.headers.authorization !== 'Bearer demo-token') return void res.writeHead(401).end();
    const to = request(engine + req.url, { method: req.method, headers: { ...req.headers, host: new URL(engine).host } }, r => { res.writeHead(r.statusCode, r.headers); r.pipe(res); });
    to.on('error', () => res.writeHead(502).end());
    req.pipe(to);
  } else {
    const file = join(root, normalize(path));
    const found = file.startsWith(root) && existsSync(file) && statSync(file).isFile() ? file : join(root, 'index.html');
    res.writeHead(200, { 'Content-Type': types[extname(found)] ?? 'application/octet-stream' });
    createReadStream(found).pipe(res);
  }
}).listen(Number(port), '127.0.0.1', () => console.log(`http://localhost:${port}`));
