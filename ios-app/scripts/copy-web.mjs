// Copie le site (../site) dans www/, dossier que Capacitor intègre à l'app.
// Le service worker et les fichiers propres au serveur web ne servent pas dans l'app.
import { cpSync, rmSync, existsSync } from 'node:fs';
import { dirname, join, basename } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const src = join(here, '..', '..', 'site');
const dest = join(here, '..', 'www');
const skip = new Set(['sw.js', '.htaccess', 'LISEZMOI.md', 'manifest.webmanifest']);

if (!existsSync(join(src, 'index.html'))) {
  console.error('site/index.html introuvable : lancez d’abord « python3 tools/build-site.py » à la racine du dépôt.');
  process.exit(1);
}
rmSync(dest, { recursive: true, force: true });
cpSync(src, dest, { recursive: true, filter: (p) => !skip.has(basename(p)) });
console.log('Site copié dans www/');
