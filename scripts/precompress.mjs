// Writes <file>.br (brotli, best setting) next to the big files every game start downloads: the app code, the engine and
// the fonts. serve-static.cjs serves them as they are; without them it compresses on the first request after a deploy,
// with a quicker setting (about 15 percent bigger) while the visitor waits. Usage: node scripts/precompress.mjs <build/web>
import fs from 'node:fs';
import path from 'node:path';
import { promisify } from 'node:util';
import zlib from 'node:zlib';

const web = process.argv[2];
const brotli = promisify(zlib.brotliCompress);
const files = fs.readdirSync(web, { recursive: true }).map(String).filter((f) =>
  /^(main\.dart\.js|canvaskit[^/]*\/(chromium\/)?canvaskit\.wasm|assets\/.*\.(ttf|otf))$/.test(f.split(path.sep).join('/')));
await Promise.all(files.map(async (f) => {
  const b = fs.readFileSync(path.join(web, f));
  const out = await brotli(b, { params: {
    [zlib.constants.BROTLI_PARAM_QUALITY]: 11,
    [zlib.constants.BROTLI_PARAM_LGWIN]: 22,
    [zlib.constants.BROTLI_PARAM_SIZE_HINT]: b.length } });
  fs.writeFileSync(path.join(web, `${f}.br`), out);
}));
console.log(`precompressed ${files.length} files`);
