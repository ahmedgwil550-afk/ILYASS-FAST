// Packs web/ into one self-contained page: dist/ilyass-fast.html
const fs = require('fs');
const path = require('path');
const root = path.resolve(__dirname, '..');
const read = f => fs.readFileSync(path.join(root, 'web', f), 'utf8');
const about = 'ILYASS FAST is a 3D arcade car racing game played with an on-screen steering wheel, gas, brake and nitro pedals. ' +
  'Race computer rivals on a snow mountain, a tropical coast, a neon night city and a desert canyon, then buy and upgrade cars. The interface is in Arabic.';
const html = read('index.html')
  .replace('</title>', () => `</title>\n<meta name="claude:search" content="${about}">`)
  .replace('<link rel="stylesheet" href="style.css">', () => `<style>\n${read('style.css')}</style>`)
  .replace(/<script src="([^"]+)"><\/script>/g, (_, f) => `<script>\n${read(f).replace(/<\/script/g, '<\\/script')}</script>`);
fs.mkdirSync(path.join(root, 'dist'), { recursive: true });
fs.writeFileSync(path.join(root, 'dist', 'ilyass-fast.html'), html);
console.log('dist/ilyass-fast.html', (html.length / 1024).toFixed(0), 'KB');
