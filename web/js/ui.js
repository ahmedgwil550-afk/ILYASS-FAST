(function (G) {
  const IF = G.IF || (G.IF = {});
  const $ = id => document.getElementById(id);

  const screws = pts => pts.map(([x, y]) => `<circle cx="${x}" cy="${y}" r="3.6" fill="#3a3d42"/><circle cx="${x}" cy="${y}" r="3.6" fill="none" stroke="#e8eaee" stroke-width=".8"/><path d="M${x - 2} ${y}h4" stroke="#aeb2ba" stroke-width="1"/>`).join('');
  const metal = id => `<linearGradient id="${id}" x1="0" x2="1" y1="0" y2="1"><stop offset="0" stop-color="#f4f5f7"/><stop offset=".28" stop-color="#9aa0a9"/><stop offset=".48" stop-color="#e3e5e9"/><stop offset=".7" stop-color="#747a84"/><stop offset="1" stop-color="#c6cad1"/></linearGradient>`;

  const GAS = `<svg viewBox="0 0 90 176"><defs>${metal('mg')}</defs>
    <path d="M36 150h18l6 24H30z" fill="#1b1d21" stroke="#555a63"/>
    <path d="M17 6h56q9 0 9 9l-7 140q-1 9-10 9H25q-9 0-10-9L8 15q0-9 9-9z" fill="url(#mg)" stroke="#2a2d33" stroke-width="3"/>
    <path d="M20 13h50q5 0 5 5l-6 130q-1 6-7 6H28q-6 0-7-6L15 18q0-5 5-5z" fill="none" stroke="#fff" stroke-opacity=".5"/>
    ${[28, 46, 64, 82, 100, 118, 136].map(y => `<rect x="23" y="${y}" width="44" height="9" rx="4.5" fill="#15161a"/><rect x="26" y="${y + 1.5}" width="38" height="2" rx="1" fill="#565b64"/>`).join('')}
    ${screws([[21, 18], [69, 18], [25, 154], [65, 154]])}</svg>`;

  const BRAKE = `<svg viewBox="0 0 120 132"><defs>${metal('mb')}</defs>
    <path d="M51 104h18l6 26H45z" fill="#1b1d21" stroke="#555a63"/>
    <path d="M14 8h92q10 0 9 10l-6 92q-1 9-11 9H22q-10 0-11-9L5 18Q4 8 14 8z" fill="url(#mb)" stroke="#2a2d33" stroke-width="3"/>
    <rect x="20" y="24" width="80" height="80" rx="9" fill="#17181c" stroke="#05060a" stroke-width="2"/>
    ${[0, 1, 2, 3].map(r => [0, 1, 2, 3].map(c => `<circle cx="${33 + c * 18}" cy="${36 + r * 19}" r="5.6" fill="url(#mb)"/><circle cx="${33 + c * 18}" cy="${36 + r * 19}" r="3" fill="#2b2e34"/>`).join('')).join('')}
    ${screws([[16, 17], [104, 17], [20, 110], [100, 110]])}</svg>`;

  const WHEEL = `<svg viewBox="0 0 200 200"><defs>${metal('mw')}
      <radialGradient id="lg" cx=".5" cy=".35" r=".8"><stop offset="0" stop-color="#3a3d45"/><stop offset="1" stop-color="#0c0d10"/></radialGradient></defs>
    <circle cx="100" cy="100" r="86" fill="none" stroke="#111216" stroke-width="24"/>
    <circle cx="100" cy="100" r="96" fill="none" stroke="#5b606a" stroke-width="1.5"/>
    <circle cx="100" cy="100" r="76" fill="none" stroke="#000" stroke-width="2"/>
    <circle cx="100" cy="100" r="86" fill="none" stroke="#e8481c" stroke-width="1.6" stroke-dasharray="3 5" opacity=".9"/>
    <path d="M89 3h22v23H89z" fill="#e8481c"/>
    <path d="M24 88Q62 84 78 74h44q16 10 54 14l-2 24q-34 2-48 18l-9 48h-34l-9-48q-14-16-48-18z" fill="url(#mw)" stroke="#202228" stroke-width="2"/>
    <path d="M38 98l30-4-6 16-24-2zM162 98l-30-4 6 16 24-2zM92 138h16l-3 30h-10z" fill="#15161a"/>
    <circle cx="100" cy="101" r="33" fill="url(#lg)" stroke="#6d727c" stroke-width="2"/>
    <text x="100" y="99" text-anchor="middle" font-size="17" font-weight="900" font-style="italic" fill="#fff" font-family="Helvetica,Arial">ILYASS</text>
    <text x="100" y="115" text-anchor="middle" font-size="13" font-weight="900" font-style="italic" fill="#ffb347" font-family="Helvetica,Arial">FAST</text></svg>`;

  function install() {
    $('gas').innerHTML = `<div class="art">${GAS}</div>`;
    $('brake').innerHTML = `<div class="art">${BRAKE}</div>`;
    $('wheelArt').innerHTML = WHEEL;
  }

  const time = t => `${Math.floor(t / 60)}:${(t % 60).toFixed(2).padStart(5, '0')}`;

  let mapPath = null, mapBox = null;
  function setMap(track) {
    const xs = track.samples.map(s => s.x), zs = track.samples.map(s => s.z);
    mapBox = { x0: Math.min(...xs), x1: Math.max(...xs), z0: Math.min(...zs), z1: Math.max(...zs) };
    mapPath = track.samples.filter((_, i) => i % 6 === 0);
  }
  function drawMap(cars) {
    const c = $('minimap'), x = c.getContext('2d'), W = c.width, pad = 14;
    const k = (W - pad * 2) / Math.max(mapBox.x1 - mapBox.x0, mapBox.z1 - mapBox.z0);
    const at = p => [W / 2 - (p.x - (mapBox.x0 + mapBox.x1) / 2) * k, W / 2 - (p.z - (mapBox.z0 + mapBox.z1) / 2) * k];
    x.clearRect(0, 0, W, W);
    x.lineJoin = 'round';
    for (const [style, width] of [['rgba(0,0,0,.55)', 11], ['rgba(255,255,255,.85)', 5]]) {
      x.strokeStyle = style; x.lineWidth = width; x.beginPath();
      mapPath.forEach((p, i) => x[i ? 'lineTo' : 'moveTo'](...at(p)));
      x.closePath(); x.stroke();
    }
    for (let i = cars.length - 1; i >= 0; i--) {
      const [a, b] = at(cars[i]);
      x.fillStyle = i ? '#38b6ff' : '#ff8a1f'; x.beginPath(); x.arc(a, b, i ? 6 : 9, 0, 7); x.fill();
      x.strokeStyle = '#000'; x.lineWidth = 2; x.stroke();
    }
  }

  let toastT = 0;
  function toast(text) {
    const el = $('toast');
    el.textContent = text;
    el.classList.remove('show'); void el.offsetWidth; el.classList.add('show');
    clearTimeout(toastT);
    toastT = setTimeout(() => el.classList.remove('show'), 1100);
  }

  function screen(name) {
    for (const el of document.querySelectorAll('.screen')) el.classList.toggle('on', el.id === name);
    $('hud').classList.toggle('on', name === 'hud' || name === 'pause');
  }

  IF.ui = { $, install, screen, toast, time, setMap, drawMap };
})(globalThis);
