'use strict';
const $ = id => document.getElementById(id);
const canvas = $('canvas'), ctx = canvas.getContext('2d');
let graph, image, view, selection, drag, first;
let mode = 'select', dirty = false, draft = false;
let roomLabels = [], labelDirty = false, labelIndex = -1;
const selectedIds = new Set();

function error(message = '') {
  $('error').textContent = message;
  if (message) $('error').scrollIntoView({block: 'nearest'});
}

function validate() {
  const warnings = [];
  const issues = Graph.validate(graph, warnings);
  let labelError;
  try { MapExports.labels({labels:roomLabels}, graph.viewBox); }
  catch (e) { labelError = e.message; issues.push(labelError); }
  $('counts').textContent = Object.keys(graph.nodes).length + ' nodes · ' + graph.edges.length + ' edges';
  $('status').className = issues.length || warnings.length ? 'bad' : 'good';
  $('status').textContent = issues.length ? issues.join('\n') :
    warnings.length ? warnings.join('\n') : '✓ All nodes reachable from entrance';
  $('export').disabled = !!issues.length || draft || !!selection?.point;
  $('exportLabels').disabled = !!labelError || draft || !!selection?.point;
  $('print').disabled = !!issues.length || !$('cards').childElementCount || draft;
  if (mode === 'labels') $('counts').textContent = roomLabels.length + ' labels';
}

function drawLabels() {
  const scale = view.width / graph.viewBox[2];
  ctx.save();
  ctx.font = 'bold ' + 22*scale + 'px "Segoe UI", sans-serif';
  ctx.textBaseline = 'middle';
  ctx.textAlign = 'center';
  roomLabels.forEach(({text,x,y},i) => {
    const [cx,cy] = view.screen([x,y]);
    const half = ctx.measureText(text).width/2 + 4;
    if (i === labelIndex) {
      ctx.strokeStyle = '#e56508';
      ctx.lineWidth = 2;
      ctx.strokeRect(cx-half,cy-14*scale,half*2,28*scale);
    }
    ctx.fillStyle = '#123451';
    ctx.fillText(text,cx,cy);
  });
  ctx.restore();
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
  if (mode === 'labels') {
    drawLabels();
    if (selection?.point) {
      ctx.fillStyle = '#e56508';
      ctx.beginPath();
      ctx.arc(...view.screen(selection.point),5,0,Math.PI*2);
      ctx.fill();
    }
    return;
  }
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
    $('nodes').hidden = !ids.length || mode === 'labels' || mode === 'cards';
    $('nodes').replaceChildren(new Option('Select node by ID…',''), ...ids.map(id => new Option(id,id)));
    $('nodes').value = item?.id ?? '';
    validate();
  } else $('help').textContent = 'Open an SVG to begin.';
  draw();
}

function setMode(next) {
  mode = next;
  first = drag = null;
  $('graphPanel').hidden = $('legend').hidden = mode === 'labels' || mode === 'cards';
  $('labelPanel').hidden = mode !== 'labels';
  $('cardPanel').hidden = $('cards').hidden = mode !== 'cards';
  $('coords').textContent = '';
  $('cards').replaceChildren();
  document.querySelectorAll('[data-mode]').forEach(b => {
    b.disabled = !graph;
    b.setAttribute('aria-pressed', b.dataset.mode === mode);
  });
  canvas.style.cursor = mode === 'select' ? 'default' : 'crosshair';
  select(null);
  if (mode === 'labels') selectLabel(-1);
  if (mode === 'cards') checkpointPanel();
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
    validate();
  };
}
window.onbeforeunload = event => {
  if (dirty || labelDirty || draft) { event.preventDefault(); event.returnValue = true; }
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
  if (old && old !== id) {
    if (!confirm('Rename ' + old + ' to ' + id + '? Existing printed QR codes for ' + old + ' may stop working.')) return;
    Graph.rename(graph, old, id);
    if (selectedIds.delete(old)) selectedIds.add(id);
  }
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
  selectedIds.clear();
  commit({id:'entrance'});
};
$('remove').onclick = () => {
  const {id,edge} = selection;
  if (id) {
    if (!confirm('Delete ' + id + ' and all its edges?')) return;
    delete graph.nodes[id];
    selectedIds.delete(id);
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
  if (mode === 'labels') {
    const scale = view.width / graph.viewBox[2];
    ctx.font = 'bold ' + 22*scale + 'px "Segoe UI", sans-serif';
    const index = roomLabels.findLastIndex(label => {
      const [cx,cy] = view.screen([label.x,label.y]);
      return Math.abs(cx-x) <= ctx.measureText(label.text).width/2+4 && Math.abs(cy-y) <= 14*scale;
    });
    if (index >= 0) {
      selectLabel(index);
      const label = roomLabels[index];
      const [cx,cy] = view.screen([label.x,label.y]);
      drag = {index,x,y,dx:cx-x,dy:cy-y,pointer:event.pointerId};
      if (event.isTrusted) canvas.setPointerCapture(event.pointerId);
    } else if (x >= view.left && x <= view.left+view.width && y >= view.top && y <= view.top+view.height) {
      selectLabel(-1,mapPoint(x,y));
    }
    return;
  }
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
  if (mode === 'labels') {
    drag.moved = labelDirty = true;
    const label = roomLabels[drag.index];
    [label.x,label.y] = mapPoint(x+drag.dx,y+drag.dy);
    $('labelX').value = label.x;
    $('labelY').value = label.y;
    draw();
    return;
  }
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
  roomLabels = [];
  labelDirty = false;
  $('mapId').textContent = plan.mapId;
  $('box').textContent = box.join(' ');
  $('empty').hidden = true;
  $('import').disabled = false;
}
for (const input of [$('svgFile'),$('jsonFile')]) {
  input.onchange = async () => {
    const file = input.files[0];
    input.value = '';
    if (!file || ((dirty || draft || (input === $('svgFile') && labelDirty)) &&
        !confirm('Replace this ' + (input === $('svgFile') ? 'floor and its labels' : 'graph') + ' and discard unsaved changes?'))) return;
    try {
      if (input === $('svgFile')) await loadFloor(file);
      else graph = Graph.parse(await file.text(),graph);
      selectedIds.clear();
      dirty = false;
      setMode(input === $('svgFile') ? 'add' : 'select');
    } catch (e) { error(e.message); }
  };
}
function download(filename, text) {
  const link = document.createElement('a');
  link.href = URL.createObjectURL(new Blob([text], {type:'application/json'}));
  link.download = filename;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href),1000);
}
$('export').onclick = () => {
  download(graph.mapId + '_graph.json',Graph.serialize(graph));
  dirty = false;
};
function selectLabel(index, point) {
  labelIndex = index;
  selection = point ? {point} : null;
  draft = false;
  error();
  const label = roomLabels[index];
  $('labelList').replaceChildren(new Option('Select a label…', '-1'),
    ...roomLabels.map((item,i) => new Option(item.text, i)));
  $('labelList').value = index;
  $('labelForm').hidden = !point && !label;
  $('deleteLabel').hidden = !label;
  if (label || point) {
    $('labelText').value = label?.text ?? '';
    [$('labelX').value,$('labelY').value] = point ?? [label.x,label.y];
    if (point) $('labelText').focus();
  }
  validate();
  draw();
}
$('labelList').onchange = () => {
  if (discardDraft()) selectLabel(Number($('labelList').value));
  else $('labelList').value = labelIndex;
};
$('labelForm').onsubmit = event => {
  event.preventDefault();
  const item = {text:$('labelText').value, x:$('labelX').valueAsNumber, y:$('labelY').valueAsNumber};
  try { MapExports.labels({labels:[item]},graph.viewBox); }
  catch (e) { return error(e.message); }
  const index = labelIndex < 0 ? roomLabels.length : labelIndex;
  roomLabels[index] = item;
  labelDirty = true;
  selectLabel(index);
};
$('deleteLabel').onclick = () => {
  roomLabels.splice(labelIndex,1);
  labelDirty = true;
  selectLabel(-1);
};
$('importLabels').onclick = () => $('labelFile').click();
$('labelFile').onchange = async () => {
  const file = $('labelFile').files[0];
  $('labelFile').value = '';
  if (!file || ((labelDirty || draft) && !confirm('Replace unsaved map labels?'))) return;
  try {
    roomLabels = MapExports.labels(JSON.parse(await file.text()), graph.viewBox);
    labelDirty = false;
    selectLabel(-1);
  } catch (e) { error(e.message); }
};
$('exportLabels').onclick = () => {
  const labels = MapExports.labels({labels:roomLabels}, graph.viewBox);
  download(graph.mapId + '.json',JSON.stringify({labels},null,2) + '\n');
  labelDirty = false;
};

function checkpointPanel() {
  const points = MapExports.checkpoints(graph);
  function preview() {
    error();
    $('cards').replaceChildren();
    try {
      $('cards').replaceChildren(...points.filter(p => selectedIds.has(p.id)).map(MapExports.card));
    } catch {
      error('Cannot encode selection. Check the length of the map and node IDs.');
    }
    validate();
  }
  $('choices').replaceChildren(...points.map(point => {
    const row = document.createElement('label');
    const checkbox = document.createElement('input');
    checkbox.type = 'checkbox';
    checkbox.value = point.id;
    checkbox.checked = selectedIds.has(point.id);
    checkbox.onchange = () => {
      if (checkbox.checked) selectedIds.add(point.id);
      else selectedIds.delete(point.id);
      preview();
    };
    const payload = document.createElement('code');
    payload.textContent = point.payload;
    row.append(checkbox,point.name,payload);
    return row;
  }));
  preview();
}
$('print').onclick = () => window.print();
setMode('select');
