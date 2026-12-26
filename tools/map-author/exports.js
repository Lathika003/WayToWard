'use strict';

const MapExports = (() => {
  function labels(data, [left, top, width, height]) {
    if (!Array.isArray(data?.labels)) throw Error('Expected a labels array.');
    return data.labels.map((item, i) => {
      const {text, x, y} = item ?? {};
      if (typeof text !== 'string' || !text.trim()) throw Error('Missing text for label ' + (i+1));
      if (!Number.isFinite(x) || !Number.isFinite(y) ||
          x < left || x > left+width || y < top || y > top+height) {
        throw Error('Invalid coordinates or outside viewBox: ' + text);
      }
      return {text, x, y};
    });
  }

  function checkpoints(graph) {
    return Object.keys(graph.nodes).map(id => ({
      id,
      name: Object.hasOwn(graph.destinations, id) ? graph.destinations[id] :
        id.replace(/[_-]+/g, ' ').replace(/\b\w/g, c => c.toUpperCase()),
      payload: 'waytoward:v1:' + graph.mapId + ':' + id,
    }));
  }

  function card({name, payload}) {
    const qr = qrcode(0, 'M');
    qr.addData(payload, 'Byte');
    qr.make();
    const count = qr.getModuleCount();
    const quiet = 5, unit = 10;
    const code = document.createElement('canvas');
    code.width = code.height = (count + 2*quiet) * unit;
    const ctx = code.getContext('2d');
    ctx.fillStyle = '#fff';
    ctx.fillRect(0, 0, code.width, code.height);
    ctx.fillStyle = '#000';
    for (let row = 0; row < count; row++) {
      for (let col = 0; col < count; col++) {
        if (qr.isDark(row, col)) ctx.fillRect((col+quiet)*unit, (row+quiet)*unit, unit, unit);
      }
    }
    const article = document.createElement('article');
    const heading = document.createElement('strong');
    const caption = document.createElement('code');
    heading.textContent = name;
    caption.textContent = payload;
    article.append(heading, code, caption);
    return article;
  }

  return {labels, checkpoints, card};
})();
if (typeof module !== 'undefined') module.exports = MapExports;
