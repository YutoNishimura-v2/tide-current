import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, rmSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const previewSourceDir = join(root, 'tools', 'preview');
const previewOutputDir = join(root, 'docs', 'preview');
const screens = ['home', 'paywall'];

function findChromium() {
  const candidates = [
    process.env.CHROME_PATH,
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
    process.env.LOCALAPPDATA && join(process.env.LOCALAPPDATA, 'Google\\Chrome\\Application\\chrome.exe'),
    'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
    'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
    '/usr/bin/google-chrome',
  ].filter(Boolean);

  for (const candidate of candidates) {
    if (existsSync(candidate)) return candidate;
  }
  throw new Error('Headless Chromium (Chrome or Edge) was not found on this machine. Set CHROME_PATH.');
}

function readPngDimensions(buffer) {
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  if (buffer.length < 24 || !buffer.subarray(0, 8).equals(signature)) {
    throw new Error('Rendered file is not a valid PNG');
  }
  return {
    width: buffer.readUInt32BE(16),
    height: buffer.readUInt32BE(20),
  };
}

function main() {
  const chromium = findChromium();
  mkdirSync(previewOutputDir, { recursive: true });
  const profileDir = join(root, 'tmp', `chrome-preview-${process.pid}`);
  mkdirSync(profileDir, { recursive: true });

  try {
    for (const screen of screens) {
      const htmlPath = join(previewSourceDir, `${screen}.html`);
      const pngPath = join(previewOutputDir, `${screen}-390.png`);
      execFileSync(
        chromium,
        [
          '--headless',
          '--disable-gpu',
          '--no-first-run',
          '--no-default-browser-check',
          '--hide-scrollbars',
          '--force-device-scale-factor=1',
          '--window-size=390,844',
          `--user-data-dir=${profileDir}`,
          `--screenshot=${pngPath}`,
          pathToFileURL(htmlPath).href,
        ],
        { stdio: 'pipe' },
      );
      const data = readFileSync(pngPath);
      const { width, height } = readPngDimensions(data);
      if (width !== 390) {
        throw new Error(`Expected 390px width for ${pngPath}, got ${width}px`);
      }
      const sha256 = createHash('sha256').update(data).digest('hex');
      console.log(`${screen}-390.png: ${width}x${height}, ${data.length} bytes, sha256=${sha256}`);
    }
  } finally {
    rmSync(profileDir, { recursive: true, force: true });
  }
}

main();
