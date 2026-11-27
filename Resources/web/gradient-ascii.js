'use strict';

/* Original lightweight ASCII-gradient backdrop for Papurus Mail.
   It intentionally uses no framework or upstream component code. */

(() => {
  const canvas = document.getElementById('backdrop');
  const context = canvas.getContext('2d');
  const report = text => window.webkit?.messageHandlers?.corvidBackdrop?.postMessage(text);

  if (!context) {
    report('error: canvas-2d-missing');
    return;
  }

  const state = {
    colors: ['#1e3fd8', '#f6f8ff', '#a5d8ff', '#38bdf8'],
    shape: 'horizon',
    characters: ' =+xX0S8#@',
    cell: 15,
    running: true
  };

  const clamp = (value, min, max) => Math.max(min, Math.min(max, value));

  function hexToRgb(hex) {
    const value = hex.replace('#', '');
    const size = value.length === 3 ? 1 : 2;
    const parts = [];
    for (let index = 0; index < 3; index += 1) {
      const piece = value.slice(index * size, (index + 1) * size);
      parts.push(parseInt(size === 1 ? piece + piece : piece, 16));
    }
    return parts;
  }

  function paletteColor(position) {
    const stops = state.colors.map(hexToRgb);
    if (!stops.length) return [255, 255, 255];
    if (stops.length === 1) return stops[0];
    const scaled = clamp(position, 0, 1) * (stops.length - 1);
    const index = Math.min(stops.length - 2, Math.floor(scaled));
    const amount = scaled - index;
    return stops[index].map((start, channel) =>
      Math.round(start + (stops[index + 1][channel] - start) * amount)
    );
  }

  function field(x, y, time) {
    const wave = Math.sin(x * 4.1 + time * 0.32) * 0.035
      + Math.sin((x + y) * 5.3 - time * 0.21) * 0.025;

    switch (state.shape) {
      case 'pinch': {
        const centre = 0.5 + wave;
        const distance = Math.abs(y - centre);
        return Math.exp(-distance * distance * 24) * (0.75 + 0.25 * Math.cos(x * 3));
      }
      case 'rise': {
        const dx = x - 0.5;
        const dy = y - 1.05;
        return clamp(1.15 - Math.sqrt(dx * dx * 1.7 + dy * dy * 1.2), 0, 1);
      }
      case 'eclipse': {
        const dx = x - 0.5;
        const dy = y - 0.48;
        const distance = Math.sqrt(dx * dx + dy * dy);
        const ring = Math.exp(-Math.abs(distance - 0.27) * 8);
        const core = clamp(1 - distance * 2.8, 0, 1) * 0.35;
        return clamp(ring + core, 0, 1);
      }
      case 'horizon':
      default: {
        const horizonLine = 0.68 + wave - x * x * 0.08;
        const below = clamp((y - horizonLine) * 2.4, 0, 1);
        const glow = clamp(1 - Math.abs(y - horizonLine) * 3.2, 0, 1);
        return clamp(below * 0.7 + glow * 0.45, 0, 1);
      }
    }
  }

  function resize() {
    const scale = Math.min(window.devicePixelRatio || 1, 2);
    const width = Math.max(1, Math.floor(window.innerWidth * scale));
    const height = Math.max(1, Math.floor(window.innerHeight * scale));
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }
  }

  function draw(milliseconds) {
    if (!state.running) return;
    resize();

    const width = canvas.width;
    const height = canvas.height;
    const time = milliseconds / 1000;
    const scale = width / Math.max(window.innerWidth, 1);
    const cell = state.cell * scale;

    context.clearRect(0, 0, width, height);
    context.fillStyle = 'rgba(5, 7, 12, 0.7)';
    context.fillRect(0, 0, width, height);
    context.font = `${Math.floor(cell * 0.78)}px ui-monospace, SFMono-Regular, Menlo, monospace`;
    context.textBaseline = 'middle';
    context.textAlign = 'center';

    for (let y = cell * 0.5; y < height + cell; y += cell) {
      for (let x = cell * 0.5; x < width + cell; x += cell) {
        const nx = x / width;
        const ny = y / height;
        const drift = Math.sin(nx * 9 + time * 0.4) * Math.cos(ny * 7 - time * 0.27) * 0.08;
        const intensity = clamp(field(nx, ny, time) + drift, 0, 1);
        if (intensity < 0.08) continue;

        const glyphIndex = Math.min(
          state.characters.length - 1,
          Math.floor(intensity * state.characters.length)
        );
        const glyph = state.characters[glyphIndex];
        if (glyph === ' ') continue;

        const [red, green, blue] = paletteColor(intensity);
        context.fillStyle = `rgba(${red}, ${green}, ${blue}, ${0.16 + intensity * 0.58})`;
        context.fillText(glyph, x, y);
      }
    }

    requestAnimationFrame(draw);
  }

  window.corvidSetBackdrop = next => {
    if (Array.isArray(next.colors) && next.colors.length) state.colors = next.colors;
    if (next.shape) state.shape = next.shape;
  };

  document.addEventListener('visibilitychange', () => {
    state.running = !document.hidden;
    if (state.running) requestAnimationFrame(draw);
  });

  window.addEventListener('error', event => report('error: ' + event.message));
  report('canvas-2d-ok');
  requestAnimationFrame(draw);
})();
