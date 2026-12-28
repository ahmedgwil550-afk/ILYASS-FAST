(function (G) {
  const IF = G.IF || (G.IF = {});
  const PRIZES = [1200, 800, 600, 400, 300, 200];
  const POINTS = [10, 7, 5, 3, 2, 1];
  const MAX = 5;

  const fresh = () => ({
    coins: 0, owned: [IF.cars.list[0].id], selected: IF.cars.list[0].id, upgrades: {}, colors: {}, best: {},
    champ: null, trophies: 0,
    settings: { assist: true, sound: true, music: true, quality: 'high' },
  });

  function parse(text) {
    const base = fresh();
    try {
      const s = JSON.parse(text);
      if (!s || typeof s !== 'object' || !Array.isArray(s.owned)) return base;
      return { ...base, ...s, settings: { ...base.settings, ...s.settings } };
    } catch (e) { return base; }
  }

  const level = (s, id, stat) => (s.upgrades[id] && s.upgrades[id][stat]) || 0;
  const stats = (s, id) => {
    const out = {};
    for (const [k, v] of Object.entries(IF.cars.byId(id).stats)) out[k] = v + level(s, id, k) * 0.5;
    return out;
  };
  const upgradeCost = (s, id, stat) => (level(s, id, stat) >= MAX ? 0 : 500 * (level(s, id, stat) + 1));

  function buy(s, id) {
    const car = IF.cars.byId(id);
    if (s.owned.includes(id) || s.coins < car.price) return false;
    s.coins -= car.price; s.owned.push(id); s.selected = id;
    return true;
  }
  function upgrade(s, id, stat) {
    const cost = upgradeCost(s, id, stat);
    if (!cost || !s.owned.includes(id) || s.coins < cost) return false;
    s.coins -= cost;
    s.upgrades[id] = { ...s.upgrades[id], [stat]: level(s, id, stat) + 1 };
    return true;
  }
  function award(s, place) {
    const prize = PRIZES[place - 1] || 100;
    s.coins += prize;
    return prize;
  }
  IF.career = { fresh, parse, stats, level, upgradeCost, buy, upgrade, award, MAX, POINTS };
})(globalThis);
