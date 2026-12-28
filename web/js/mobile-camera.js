(function (G) {
  const IF = G.IF || (G.IF = {});
  const { clamp, wrapAngle } = IF.math;
  const STORAGE_KEY = 'ilyass-fast-camera-view';
  const MODES = { chase: 'خلفية', cockpit: 'قمرة' };
  let view = 'chase';
  let heading = null;
  let lastFrameTime = null;

  try {
    view = G.localStorage.getItem(STORAGE_KEY) === 'cockpit' ? 'cockpit' : 'chase';
  } catch (_) { /* private browsing can disable storage */ }

  function cockpitFrame(frame, car, angle) {
    const forward = [Math.sin(angle), 0, Math.cos(angle)];
    const eye = [
      car.x + forward[0] * 0.28,
      car.y + 1.12,
      car.z + forward[2] * 0.28,
    ];
    const target = [
      eye[0] + forward[0] * 32,
      car.y + 0.84 + Math.sin(car.pitch || 0) * 2.2,
      eye[2] + forward[2] * 32,
    ];
    return {
      ...frame,
      cam: {
        ...frame.cam,
        eye,
        at: target,
        fov: clamp(Math.max(frame.cam && frame.cam.fov || 0.9, 0.94), 0.88, 1.08),
      },
      focus: [
        car.x + forward[0] * 26,
        car.y,
        car.z + forward[2] * 26,
      ],
      // The driver's own bodywork must not appear in front of an inside-car camera.
      cars: (frame.cars || []).filter(item => !item.player),
    };
  }

  function syncUI() {
    const doc = G.document;
    if (!doc) return;
    const btn = doc.getElementById('cameraBtn');
    const hud = doc.getElementById('hud');
    const state = G.IFGame && G.IFGame.state ? G.IFGame.state() : null;
    const active = state && ['race', 'pause', 'results'].includes(state.mode);
    if (hud) hud.classList.toggle('cockpit-view', view === 'cockpit' && !!active);
    if (btn) {
      btn.textContent = MODES[view];
      btn.setAttribute('aria-pressed', String(view === 'cockpit'));
      btn.title = view === 'cockpit' ? 'التبديل إلى المنظور الخلفي' : 'التبديل إلى منظور قمرة القيادة';
    }
  }

  function setView(next) {
    view = next === 'cockpit' ? 'cockpit' : 'chase';
    try { G.localStorage.setItem(STORAGE_KEY, view); } catch (_) { /* optional preference */ }
    syncUI();
  }

  IF.mobileCamera = { cockpitFrame, setView, getView: () => view };

  const Renderer = IF.Renderer;
  if (Renderer && Renderer.prototype && !Renderer.prototype.__mobileCameraWrapped) {
    const originalRender = Renderer.prototype.render;
    Renderer.prototype.render = function (frame) {
      const game = G.IFGame;
      const state = game && game.state ? game.state() : null;
      const active = state && ['race', 'pause', 'results'].includes(state.mode);
      if (view === 'cockpit' && active && game && game.car && game.car()) {
        const car = game.car();
        const elapsed = lastFrameTime == null ? 1 / 60 : clamp((frame.time - lastFrameTime) || 0, 0, 0.06);
        lastFrameTime = frame.time;
        if (heading == null) heading = car.h;
        heading = wrapAngle(heading + wrapAngle(car.h - heading) * (1 - Math.exp(-elapsed * 10)));
        frame = cockpitFrame(frame, car, heading);
      } else {
        heading = null;
        lastFrameTime = frame && frame.time;
      }
      syncUI();
      return originalRender.call(this, frame);
    };
    Renderer.prototype.__mobileCameraWrapped = true;
  }

  if (G.document) {
    const bind = () => {
      const btn = G.document.getElementById('cameraBtn');
      if (btn && !btn.dataset.bound) {
        btn.dataset.bound = '1';
        btn.addEventListener('click', () => setView(view === 'chase' ? 'cockpit' : 'chase'));
      }
      G.addEventListener('keydown', event => {
        if (event.key && event.key.toLowerCase() === 'v' && !event.repeat) setView(view === 'chase' ? 'cockpit' : 'chase');
      });
      syncUI();
    };
    if (G.document.readyState === 'loading') G.document.addEventListener('DOMContentLoaded', bind, { once: true });
    else bind();
  }
})(globalThis);
