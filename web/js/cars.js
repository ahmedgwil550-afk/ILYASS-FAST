(function (G) {
  const IF = G.IF || (G.IF = {});
  // Original designs. shape: metres. len, wid, roof height, wheel radius, nose/tail heights,
  // cabF/cabR = windscreen base and rear window base along the length (+ is forward).
  const list = [
    { id: 'atlas', name: 'ATLAS GT', price: 0, stats: { speed: 5, accel: 5, handling: 6, nitro: 5 }, color: [0.62, 0.015, 0.02],
      shape: { len: 4.45, wid: 1.96, roof: 1.27, wheel: 0.36, nose: 0.62, hood: 0.86, tail: 0.92, cabF: 0.55, roofF: -0.1, roofR: -0.75, cabR: -1.55, wing: 1, stripe: 1 } },
    { id: 'sirocco', name: 'SIROCCO R', price: 1500, stats: { speed: 6, accel: 6, handling: 7, nitro: 5 }, color: [0.01, 0.12, 0.55],
      shape: { len: 4.3, wid: 1.94, roof: 1.3, wheel: 0.35, nose: 0.66, hood: 0.9, tail: 1.02, cabF: 0.7, roofF: 0.0, roofR: -1.05, cabR: -1.8, wing: 2, stripe: 2 } },
    { id: 'mirage', name: 'MIRAGE S', price: 3500, stats: { speed: 7, accel: 7, handling: 7, nitro: 6 }, color: [0.75, 0.33, 0.0],
      shape: { len: 4.55, wid: 2.02, roof: 1.16, wheel: 0.36, nose: 0.5, hood: 0.72, tail: 0.9, cabF: 0.85, roofF: 0.1, roofR: -0.55, cabR: -1.45, wing: 0, stripe: 0 } },
    { id: 'toubkal', name: 'TOUBKAL X', price: 5000, stats: { speed: 7, accel: 8, handling: 9, nitro: 6 }, color: [0.03, 0.28, 0.14],
      shape: { len: 4.4, wid: 2.04, roof: 1.48, wheel: 0.42, nose: 0.82, hood: 1.05, tail: 1.14, cabF: 0.6, roofF: 0.02, roofR: -1.45, cabR: -1.95, wing: 1, stripe: 2 } },
    { id: 'nomad', name: 'NOMAD RS', price: 7500, stats: { speed: 9, accel: 8, handling: 6, nitro: 8 }, color: [0.02, 0.02, 0.025],
      shape: { len: 4.85, wid: 2.0, roof: 1.25, wheel: 0.37, nose: 0.74, hood: 0.93, tail: 0.98, cabF: 0.2, roofF: -0.5, roofR: -1.15, cabR: -1.95, wing: 1, stripe: 1 } },
    { id: 'zephyr', name: 'ZEPHYR V12', price: 12000, stats: { speed: 10, accel: 10, handling: 9, nitro: 9 }, color: [0.55, 0.57, 0.6],
      shape: { len: 4.7, wid: 2.08, roof: 1.12, wheel: 0.37, nose: 0.46, hood: 0.68, tail: 0.94, cabF: 0.95, roofF: 0.2, roofR: -0.5, cabR: -1.6, wing: 2, stripe: 0 } },
  ];
  IF.cars = { list, byId: id => list.find(c => c.id === id) || list[0] };
})(globalThis);
