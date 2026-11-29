import { deflateSync } from 'node:zlib';
import { writeFileSync } from 'node:fs';

/**
 * Draws the app icon pixel by pixel at 4x and box-filters it down, which is cheaper and sharper than
 * asking a model for a picture of a symbol.
 *
 * The mark: a white house with three rising bars cut out of it. A meter, and a bill going the right way.
 */

const OUT = 1024;
const SS = 4; // supersample factor
const N = OUT * SS;

const BG = [15, 84, 54]; // #0F5436
const WHITE = [255, 255, 255];

function inTriangle(x, y, ax, ay, bx, by, cx, cy) {
  const d1 = (x - bx) * (ay - by) - (ax - bx) * (y - by);
  const d2 = (x - cx) * (by - cy) - (bx - cx) * (y - cy);
  const d3 = (x - ax) * (cy - ay) - (cx - ax) * (y - ay);
  const hasNeg = d1 < 0 || d2 < 0 || d3 < 0;
  const hasPos = d1 > 0 || d2 > 0 || d3 > 0;
  return !(hasNeg && hasPos);
}

function inRect(x, y, x0, y0, x1, y1) {
  return x >= x0 && x <= x1 && y >= y0 && y <= y1;
}

// All coordinates are fractions of the canvas so the shape scales with SS.
const p = (v) => v * N;
const roofA = [0.5, 0.245];
const roofB = [0.262, 0.508];
const roofC = [0.738, 0.508];
const body = [0.328, 0.508, 0.672, 0.755];

const bars = [
  [0.385, 0.665, 0.442, 0.728],
  [0.472, 0.612, 0.529, 0.728],
  [0.559, 0.559, 0.616, 0.728],
];

const pixels = Buffer.alloc(N * N * 4);

for (let y = 0; y < N; y += 1) {
  for (let x = 0; x < N; x += 1) {
    const fx = x / N;
    const fy = y / N;

    let colour = BG;
    const inRoof = inTriangle(fx, fy, roofA[0], roofA[1], roofB[0], roofB[1], roofC[0], roofC[1]);
    const inBody = inRect(fx, fy, body[0], body[1], body[2], body[3]);

    if (inRoof || inBody) colour = WHITE;
    if (inBody) {
      for (const [x0, y0, x1, y1] of bars) {
        if (inRect(fx, fy, x0, y0, x1, y1)) {
          colour = BG;
          break;
        }
      }
    }

    const i = (y * N + x) * 4;
    pixels[i] = colour[0];
    pixels[i + 1] = colour[1];
    pixels[i + 2] = colour[2];
    pixels[i + 3] = 255;
  }
}

// Box filter down to the delivered size.
const out = Buffer.alloc(OUT * OUT * 4);
for (let y = 0; y < OUT; y += 1) {
  for (let x = 0; x < OUT; x += 1) {
    let r = 0;
    let g = 0;
    let b = 0;
    for (let dy = 0; dy < SS; dy += 1) {
      for (let dx = 0; dx < SS; dx += 1) {
        const i = ((y * SS + dy) * N + (x * SS + dx)) * 4;
        r += pixels[i];
        g += pixels[i + 1];
        b += pixels[i + 2];
      }
    }
    const n = SS * SS;
    const o = (y * OUT + x) * 4;
    out[o] = Math.round(r / n);
    out[o + 1] = Math.round(g / n);
    out[o + 2] = Math.round(b / n);
    out[o + 3] = 255;
  }
}

// PNG container.
const crcTable = (() => {
  const table = new Int32Array(256);
  for (let n = 0; n < 256; n += 1) {
    let c = n;
    for (let k = 0; k < 8; k += 1) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c;
  }
  return table;
})();

function crc32(buffer) {
  let c = 0xffffffff;
  for (const byte of buffer) c = crcTable[(c ^ byte) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}

const ihdr = Buffer.alloc(13);
ihdr.writeUInt32BE(OUT, 0);
ihdr.writeUInt32BE(OUT, 4);
ihdr[8] = 8; // bit depth
ihdr[9] = 6; // RGBA
ihdr[10] = 0;
ihdr[11] = 0;
ihdr[12] = 0;

const raw = Buffer.alloc(OUT * (OUT * 4 + 1));
for (let y = 0; y < OUT; y += 1) {
  raw[y * (OUT * 4 + 1)] = 0; // filter: none
  out.copy(raw, y * (OUT * 4 + 1) + 1, y * OUT * 4, (y + 1) * OUT * 4);
}

const png = Buffer.concat([
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
  chunk('IHDR', ihdr),
  chunk('IDAT', deflateSync(raw, { level: 9 })),
  chunk('IEND', Buffer.alloc(0)),
]);

const target = process.argv[2] ?? 'RateWise/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png';
writeFileSync(target, png);
console.log(`wrote ${target} (${OUT}px, ${(png.length / 1024).toFixed(1)} KB)`);
