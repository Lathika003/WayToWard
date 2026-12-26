'use strict';
const $ = id => document.getElementById(id);
const canvas = $('canvas'), ctx = canvas.getContext('2d');
let graph, image, view, selection, drag, first;
let mode = 'select', dirty = false, draft = false;

function error(message = '') {
  $('error').textContent = message;
  if (message) $('error').scrollIntoView({block: 'nearest'});
}

function validate() {
  const warnings = [];
  const issues = Graph.validate(graph, warnings);
  $('counts').textContent = Object.keys(graph.nodes).length + ' nodes · ' + graph.edges.length + ' edges';
  $('status').className = issues.length || warnings.length ? 'bad' : 'good';
  $('status').textContent = issues.length ? issues.join('\n') :
    warnings.length ? warnings.join('\n') : '✓ All nodes reachable from entrance';
  $('export').disabled = !!issues.length || draft || !!selection?.point;
}

function draw() {
  if (!graph) return;
  const {width, height} = canvas.getBoundingClientRect();
  view = Graph.transform(graph.viewBox, width, height);
  ctx.setTransform(canvas.width / width, 0, 0, canvas.height / height, 0, 0);
  ctx.clearRect(0, 0, width, height);
  ctx.fillStyle = 'white';
  ctx.fillRect(view.left, view.top, view.width, view.height);
  ctx.drawImage(image, view.left, view.top, view.width, view.height);
  ctx.lineCap = 'round';
  graph.edges.forEach(([a, b], index) => {
    ctx.beginPath();
    ctx.moveTo(...view.screen(graph.nodes[a]));
    ctx.lineTo(...view.screen(graph.nodes[b]));
    ctx.strokeStyle = 'white';
    ctx.lineWidth = 6;
    ctx.stroke();
    ctx.lineWidth = 3;
    ctx.strokeStyle = selection?.edge === index ? '#e56508' : '#165edb';
    ctx.stroke();
  });

  const labels = [];
  ctx.font = '600 12px "Segoe UI", sans-serif';
  ctx.textBaseline = 'middle';
  const nodes = Object.entries(graph.nodes);
  for (const [id, point] of nodes) {
    const [x,y] = view.screen(point);
    const active = selection?.id === id || first === id;
    const dest = Object.hasOwn(graph.destinations, id);
    ctx.beginPath();
    ctx.arc(x,y,6,0,Math.PI*2);
    ctx.strokeStyle = active ? '#f58b1c' : 'white';
    ctx.lineWidth = active ? 7 : 4;
    ctx.stroke();
    ctx.fillStyle = id === 'entrance' ? '#00786c' : dest ? '#c43428' : '#165edb';
    ctx.fill();
    const w = ctx.measureText(id).width + 8;
    const options = [[x+11,y],[x-11-w,y],[x-w/2,y-20],[x-w/2,y+20]];
    const [left, cy] = options.find(([l,c]) =>
      l >= 0 && l+w < width && c > 9 && c < height-9 &&
      !labels.some(([a,b,size]) => Math.abs(c-b)<18 && l<a+size && l+w>a) &&
      !nodes.some(([,p]) => {
        const [a,b] = view.screen(p);
        return a>l-8 && a<l+w+8 && Math.abs(b-c)<16;
      })) || options[x > width/2 ? 1 : 0];
    labels.push([left,cy,w]);
    ctx.fillStyle = active ? '#ffedcf' : '#fffffff0';
    ctx.fillRect(left,cy-8,w,16);
    ctx.fillStyle = '#123451';
    ctx.fillText(id,left+4,cy);
  }
  if (selection?.point) {
    ctx.beginPath();
    ctx.arc(...view.screen(selection.point),7,0,Math.PI*2);
    ctx.fillStyle = '#e56508';
    ctx.fill();
  }
}

new ResizeObserver(() => {
  const rect = canvas.getBoundingClientRect();
  canvas.width = Math.round(rect.width * devicePixelRatio);
  canvas.height = Math.round(rect.height * devicePixelRatio);
  draw();
}).observe(canvas);

function destinationField() {
  $('destField').hidden = !$('dest').checked;
  $('name').required = $('dest').checked;
}
$('dest').onchange = destinationField;
function select(item) {
  selection = item;
  draft = false;
  error();
  const edge = item?.edge !== undefined;
  $('nodeForm').hidden = !item || edge;
  $('edgeForm').hidden = !edge;
  $('remove').hidden = !item || !!item.point;
  $('heading').textContent = edge ? 'Edit edge' : item?.point ? 'New node' : item ? 'Edit node' : 'Selection';
  $('help').textContent = item ? '' : mode === 'connect' ?
    (first ? 'From ' + first + ' · Select the second node.' : 'Select the first node.') :
    mode === 'add' ? 'Click the floor plan, then name the node.' :
    'Drag a node to move it. Select a node or line to edit it.';
  if (edge) {
    $('remove').textContent = 'Delete edge';
    for (const [i, el] of [$('a'),$('b')].entries()) {
      el.replaceChildren(...Object.keys(graph.nodes).map(id => new Option(id,id)));
      el.value = graph.edges[item.edge][i];
    }
  } else if (item) {
    const {id, point} = item;
    $('remove').textContent = 'Delete node';
    $('id').value = id ?? (Object.keys(graph.nodes).length ? '' : 'entrance');
    [$('x').value, $('y').value] = point ?? graph.nodes[id];
    $('dest').checked = !!id && Object.hasOwn(graph.destinations,id);
    $('name').value = $('dest').checked ? graph.destinations[id] : '';
    destinationField();
    $('start').hidden = !!point || id === 'entrance';
    $('save').textContent = point ? 'Add node' : 'Save node';
    if (id === 'entrance') $('help').textContent = 'Default start · Keep this ID or set another start.';
    if (point) $('id').focus();
  }
  if (graph) {
    const ids = Object.keys(graph.nodes);
    $('nodes').hidden = !ids.length;
    $('nodes').replaceChildren(new Option('Select node by ID…',''), ...ids.map(id => new Option(id,id)));
    $('nodes').value = item?.id ?? '';
    validate();
  } else $('help').textContent = 'Open an SVG to begin.';
  draw();
}

function setMode(next) {
  mode = next;
  first = drag = null;
  document.querySelectorAll('[data-mode]').forEach(b => {
    b.disabled = !graph;
    b.setAttribute('aria-pressed', b.dataset.mode === mode);
  });
  canvas.style.cursor = mode === 'select' ? 'default' : 'crosshair';
  select(null);
}

const discardDraft = () => !draft || confirm('Discard unsaved form edits?');
$('nodes').onchange = () => {
  const id = $('nodes').value;
  if (!discardDraft()) {
    $('nodes').value = selection?.id ?? '';
    return;
  }
  setMode('select');
  if (id) select({id});
};
for (const button of document.querySelectorAll('[data-mode]')) {
  button.onclick = () => { if (discardDraft()) setMode(button.dataset.mode); };
}
for (const form of document.forms) {
  form.oninput = () => {
    draft = true;
    $('export').disabled = true;
  };
}
window.onbeforeunload = event => {
  if (dirty || draft) { event.preventDefault(); event.returnValue = true; }
};

function commit(item) {
  dirty = true;
  first = null;
  select(item);
}

function updateEdge(index, a, b) {
  const edges = graph.edges.slice();
  edges[index] = [a,b];
  const issues = Graph.structuralErrors({...graph,edges});
  if (issues.length) return error(issues.join(' '));
  graph.edges = edges;
  commit(mode === 'connect' ? null : {edge:index});
}
$('edgeForm').onsubmit = event => {
  event.preventDefault();
  updateEdge(selection.edge, $('a').value, $('b').value);
};

$('nodeForm').onsubmit = event => {
  event.preventDefault();
  const id = $('id').value, old = selection.id;
  const name = $('name').value.trim();
  if ($('dest').checked && !name) return error('Enter a destination name.');
  if (old !== id && Object.hasOwn(graph.nodes,id)) return error('Node ID already in use.');
  if (old && old !== id) Graph.rename(graph, old, id);
  Object.defineProperty(graph.nodes, id, {
    value:[$('x').valueAsNumber,$('y').valueAsNumber], enumerable:true, writable:true, configurable:true,
  });
  if ($('dest').checked) {
    graph.destinations = Object.fromEntries([...Object.entries(graph.destinations), [id,name]]);
  } else delete graph.destinations[id];
  commit({id});
};
$('start').onclick = () => {
  if (draft) return error('Save the node before changing the start.');
  const id = selection.id;
  const change = Object.hasOwn(graph.nodes,'entrance') ?
    'Swap IDs between ' + id + ' and entrance?' : 'Rename ' + id + ' to entrance?';
  if (!confirm(change + ' Edges and destinations follow their nodes. Update affected QR codes.')) return;
  Graph.rename(graph,id,'entrance',true);
  commit({id:'entrance'});
};
$('remove').onclick = () => {
  const {id,edge} = selection;
  if (id) {
    if (!confirm('Delete ' + id + ' and all its edges?')) return;
    delete graph.nodes[id];
    delete graph.destinations[id];
    graph.edges = graph.edges.filter(e => !e.includes(id));
  } else graph.edges.splice(edge,1);
  commit(null);
};

function pointer(event) {
  const rect = canvas.getBoundingClientRect();
  return [event.clientX - rect.left,event.clientY - rect.top];
}
function mapPoint(x,y) {
  const [left,top,w,h] = graph.viewBox;
  return view.point(x,y).map((v,i) => {
    const min = i ? top : left;
    return Math.max(min, Math.min(min + (i ? h : w), Math.round(v*100)/100));
  });
}
function edgeDistance([a,b],x,y) {
  const [ax,ay] = view.screen(graph.nodes[a]);
  const [bx,by] = view.screen(graph.nodes[b]);
  const dx = bx-ax, dy = by-ay;
  const t = Math.max(0, Math.min(1, ((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy || 1)));
  return Math.hypot(x-ax-t*dx,y-ay-t*dy);
}

canvas.onpointerdown = event => {
  if (!graph || event.button || !discardDraft()) return;
  const [x,y] = pointer(event);
  if (mode === 'add') {
    if (x < view.left || x > view.left+view.width || y < view.top || y > view.top+view.height) return;
    return select({point:mapPoint(x,y)});
  }
  let id, nearest = 10;
  for (const [key,point] of Object.entries(graph.nodes)) {
    const [a,b] = view.screen(point);
    const d = Math.hypot(x-a,y-b);
    if (d < nearest) { nearest = d; id = key; }
  }
  if (mode === 'connect') {
    if (id && first && id !== first) return updateEdge(graph.edges.length,first,id);
    first = first === id ? null : id;
    return select(null);
  }
  if (id) {
    select({id});
    drag = {id,x,y,pointer:event.pointerId};
    canvas.setPointerCapture(event.pointerId);
  } else {
    const edge = graph.edges.findIndex(pair => edgeDistance(pair,x,y) <= 5);
    select(edge < 0 ? null : {edge});
  }
};
canvas.onpointermove = event => {
  if (!graph) return;
  const [x,y] = pointer(event);
  const xy = mapPoint(x,y);
  $('coords').textContent = xy.join(', ');
  if (!drag || event.pointerId !== drag.pointer || (!drag.moved && Math.hypot(x-drag.x,y-drag.y)<2)) return;
  drag.moved = dirty = true;
  graph.nodes[drag.id] = xy;
  [$('x').value,$('y').value] = xy;
  draw();
};
canvas.onlostpointercapture = canvas.onpointerup = canvas.onpointercancel = () => {
  if (drag) validate();
  drag = null;
};
canvas.onpointerleave = () => { $('coords').textContent = ''; };

$('open').onclick = $('choose').onclick = () => $('svgFile').click();
$('import').onclick = () => $('jsonFile').click();
async function loadFloor(file) {
  const text = await file.text();
  const root = new DOMParser().parseFromString(text,'image/svg+xml').documentElement;
  if (root.localName !== 'svg' || root.namespaceURI !== 'http://www.w3.org/2000/svg') {
    throw Error('Choose a valid SVG file.');
  }
  const box = (root.getAttribute('viewBox') || '').trim().split(/[\s,]+/).map(Number);
  const plan = Graph.floor(file.name.replace(/\.svg$/i,''),box);
  // Decode only as an image. Normalize explicit dimensions to the viewBox ratio.
  root.setAttribute('width',box[2]);
  root.setAttribute('height',box[3]);
  const url = URL.createObjectURL(new Blob([new XMLSerializer().serializeToString(root)], {type:'image/svg+xml'}));
  const img = new Image();
  try {
    img.src = url;
    await img.decode();
  } finally { URL.revokeObjectURL(url); }
  image = img;
  graph = plan;
  $('mapId').textContent = plan.mapId;
  $('box').textContent = box.join(' ');
  $('empty').hidden = true;
  $('import').disabled = false;
}
for (const input of [$('svgFile'),$('jsonFile')]) {
  input.onchange = async () => {
    const file = input.files[0];
    input.value = '';
    if (!file || ((dirty || draft) && !confirm('Replace the current graph and discard unsaved changes?'))) return;
    try {
      if (input === $('svgFile')) await loadFloor(file);
      else graph = Graph.parse(await file.text(),graph);
      dirty = false;
      setMode(input === $('svgFile') ? 'add' : 'select');
    } catch (e) { error(e.message); }
  };
}
$('export').onclick = () => {
  const link = document.createElement('a');
  link.href = URL.createObjectURL(new Blob([Graph.serialize(graph)], {type:'application/json'}));
  link.download = graph.mapId + '_graph.json';
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href),1000);
  dirty = false;
};
setMode('select');
