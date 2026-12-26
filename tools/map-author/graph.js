'use strict';

// Shared by the file:// editor and Node's built-in test runner.
const Graph = (() => {
  const validId = id => typeof id === 'string' && /^[a-zA-Z0-9_-]+$/.test(id);
  const dictionary = value => value && typeof value === 'object' && !Array.isArray(value);
  const tuple = (value, length) => Array.isArray(value) && value.length === length && value.every(Number.isFinite);

  function floor(mapId, viewBox) {
    if (!validId(mapId)) throw Error('Use letters, digits, underscores or hyphens for the SVG filename.');
    if (!tuple(viewBox, 4) || viewBox[2] <= 0 || viewBox[3] <= 0) throw Error('A valid SVG viewBox is required.');
    return {mapId, viewBox, destinations: {}, nodes: {}, edges: []};
  }

  // JSON.parse alone silently keeps only the last occurrence of a repeated key.
  function parse(text, plan) {
    const g = JSON.parse(text);
    const scopes = [];
    for (const [token] of text.matchAll(/"(?:\\.|[^"\\])*"\s*:?|[{}]/g)) {
      if (token === '{') scopes.push(new Set());
      else if (token === '}') scopes.pop();
      else if (token.endsWith(':')) {
        const key = JSON.parse(token.slice(0, -1));
        const keys = scopes.at(-1);
        if (keys.has(key)) throw Error('Duplicate JSON key: ' + key);
        keys.add(key);
      }
    }
    if (g?.mapId !== plan.mapId) throw Error('Map ID must match the SVG filename: ' + plan.mapId);
    if (!tuple(g.viewBox, 4) || g.viewBox.some((n, i) => n !== plan.viewBox[i])) {
      throw Error('Graph viewBox does not match the floor plan.');
    }
    const errors = structuralErrors(g);
    if (errors.length) throw Error(errors.join(' '));
    return g;
  }

  function structuralErrors(g) {
    if (!dictionary(g.nodes) || !dictionary(g.destinations) || !Array.isArray(g.edges)) {
      return ['Expected nodes and destinations objects and an edges array.'];
    }
    const errors = [];
    for (const [id, xy] of Object.entries(g.nodes)) {
      if (!validId(id) || !tuple(xy, 2)) errors.push('Invalid node or coordinates: ' + id);
    }
    for (const [id, name] of Object.entries(g.destinations)) {
      if (!Object.hasOwn(g.nodes, id) || typeof name !== 'string' || !name.trim()) {
        errors.push('Invalid destination: ' + id);
      }
    }
    const seen = new Set();
    g.edges.forEach((edge, i) => {
      if (!Array.isArray(edge) || edge.length !== 2 ||
          !edge.every(id => validId(id) && Object.hasOwn(g.nodes, id)) || edge[0] === edge[1]) {
        errors.push('Invalid endpoints on edge ' + (i + 1));
        return;
      }
      const key = JSON.stringify([...edge].sort());
      if (seen.has(key)) errors.push('Duplicate edge: ' + edge.join(' ↔ '));
      seen.add(key);
    });
    return errors;
  }

  function validate(g, warnings = []) {
    const errors = structuralErrors(g);
    if (errors.length) return errors;
    const [x, y, w, h] = g.viewBox;
    const adjacent = new Map();
    for (const [id, [px, py]] of Object.entries(g.nodes)) {
      if (px < x || px > x + w || py < y || py > y + h) errors.push('Outside viewBox: ' + id);
      adjacent.set(id, []);
    }
    for (const [a, b] of g.edges) {
      adjacent.get(a).push(b);
      adjacent.get(b).push(a);
    }
    if (!adjacent.has('entrance')) errors.push('Set a start node (entrance).');
    if (!Object.keys(g.destinations).length) errors.push('Mark at least one destination.');
    if (adjacent.has('entrance')) {
      const reached = new Set(['entrance']);
      for (const id of reached) for (const next of adjacent.get(id)) reached.add(next);
      const unreachable = [...adjacent.keys()].filter(id => !reached.has(id));
      if (unreachable.length) warnings.push('Unreachable nodes: ' + unreachable.join(', '));
      for (const [id, name] of Object.entries(g.destinations)) {
        if (!reached.has(id)) errors.push('Disconnected destination: ' + name + ' (' + id + ')');
      }
    }
    return errors;
  }

  function rename(g, from, to, swap = false) {
    if (!validId(to) || !Object.hasOwn(g.nodes, from)) throw Error('Use a valid node ID.');
    if (from === to) return;
    if (!swap && Object.hasOwn(g.nodes, to)) throw Error('Node ID already in use.');
    const change = id => id === from ? to : swap && id === to ? from : id;
    for (const key of ['nodes', 'destinations']) {
      g[key] = Object.fromEntries(Object.entries(g[key]).map(([id, value]) => [change(id), value]));
    }
    g.edges = g.edges.map(edge => edge.map(change));
  }

  function transform([x, y, w, h], width, height) {
    const scale = Math.min((width - 48) / w, (height - 48) / h);
    const left = (width - scale * w) / 2, top = (height - scale * h) / 2;
    return {
      left, top, width: w * scale, height: h * scale,
      screen: ([a, b]) => [left + (a - x) * scale, top + (b - y) * scale],
      point: (a, b) => [x + (a - left) / scale, y + (b - top) / scale],
    };
  }

  function serialize(g) {
    const errors = validate(g);
    if (errors.length) throw Error(errors.join(' '));
    return JSON.stringify(g, null, 2) + '\n';
  }

  return {floor, parse, validate, rename, transform, serialize, structuralErrors};
})();
if (typeof module !== 'undefined') module.exports = Graph;
