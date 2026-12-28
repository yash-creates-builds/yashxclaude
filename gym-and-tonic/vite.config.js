import { defineConfig } from 'vite';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';

// Writes /sw.js with a list of every built file, so the app opens without internet (gym basements!).
function serviceWorker() {
  return {
    name: 'gym-and-tonic-sw',
    apply: 'build',
    generateBundle(_, bundle) {
      const files = Object.keys(bundle).filter((f) => !f.endsWith('.map') && f !== 'index.html');
      const urls = ['/', '/manifest.webmanifest', '/icon-192.png', '/icon-512.png', '/apple-touch-icon.png', ...files.map((f) => '/' + f)];
      const version = createHash('sha1').update(urls.join('|')).digest('hex').slice(0, 10);
      const source = readFileSync(new URL('./src/sw-template.js', import.meta.url), 'utf8')
        .replace('__VERSION__', version).replace('__PRECACHE__', JSON.stringify(urls));
      this.emitFile({ type: 'asset', fileName: 'sw.js', source });
    },
  };
}
export default defineConfig({ plugins: [serviceWorker()], build: { target: 'es2022', assetsInlineLimit: 0 } });
