'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Graph = require('./graph.js');
const MapExports = require('./exports.js');
const asset = name => fs.readFileSync(path.join(__dirname, '../../assets', name),'utf8');
const source = asset('demo-large_graph.json');
const box = asset('demo-large.svg').match(/viewBox="([^"]+)"/)[1].split(' ').map(Number);
const plan = Graph.floor('demo-large',box);
const graph = () => Graph.parse(source,plan);

test('label files retain only Flutter fields and preserve viewBox coordinates', () => {
  const data = JSON.parse(asset('demo-large.json'));
  assert.deepEqual({labels:MapExports.labels(data,box)},data);
  const label = {text:'Reception',x:-12.5,y:180};
  assert.deepEqual(MapExports.labels({labels:[{...label,id:'ignored'}]},[-20,80,100,100]),[label]);
  assert.throws(() => MapExports.labels({nodes:{}},box),/labels array/);
  for (const bad of [null, {text:' ',x:0,y:0}, {text:'Room',x:10,y:801},
    {text:'Room',x:'10',y:50}, {text:'Room',x:NaN,y:0}]) {
    assert.throws(() => MapExports.labels({labels:[bad]},box));
  }
});

test('checkpoint names never replace the stable map and node IDs in payloads', () => {
  for (const mapId of ['demo','demo-large']) {
    const data = JSON.parse(asset(mapId + '_graph.json'));
    const original = structuredClone(data);
    const points = MapExports.checkpoints(data);
    assert.deepEqual(points.map(p => p.payload),Object.keys(data.nodes).map(id => 'waytoward:v1:'+mapId+':'+id));
    assert.equal(points.find(p => p.id === 'entrance').name,'Entrance');
    assert.deepEqual(data, original);
  }
});

test('Large Demo keeps all five fields and every value on export', () => {
  assert.deepEqual(JSON.parse(Graph.serialize(graph())), JSON.parse(source));
});
test('Small Demo retains optional units metadata', () => {
  const text = asset('demo_graph.json');
  const g = Graph.parse(text, Graph.floor('demo',[0,0,400,480]));
  assert.deepEqual(JSON.parse(Graph.serialize(g)),JSON.parse(text));
});
test('rejects mismatches, duplicate IDs and invalid coordinates', () => {
  assert.throws(() => Graph.parse(source,{...plan,mapId:'demo'}),/Map ID/);
  assert.throws(() => Graph.parse(source,{...plan,viewBox:[0,0,400,480]}),/viewBox/);
  assert.throws(() => Graph.parse(source.replace('"nodes": {','"nodes": {"lobb\\u0079":[0,0],'),plan),/Duplicate/);
  assert.throws(() => Graph.rename(graph(),'lobby','south'),/already/);
  const g = graph();
  g.nodes.lobby = [100,-1];
  assert.throws(() => Graph.serialize(g),/Outside/);
  g.nodes.lobby = [Infinity,0];
  assert.throws(() => Graph.serialize(g),/Invalid node/);
});
test('rejects loops, reversed duplicates and missing endpoints', () => {
  for (const edge of [['lobby','lobby'],['lobby','entrance'],['missing','south']]) {
    const g = graph();
    g.edges.push(edge);
    assert.throws(() => Graph.serialize(g),/edge/);
  }
});
test('invalid starts, missing and disconnected destinations block export', () => {
  const g = graph();
  Graph.rename(g,'entrance','gate');
  assert.throws(() => Graph.serialize(g),/start/);
  Graph.rename(g,'gate','entrance');
  g.destinations.ghost = 'Unknown';
  assert.throws(() => Graph.serialize(g),/Invalid destination/);
  delete g.destinations.ghost;
  g.edges = g.edges.filter(e => !e.includes('reception'));
  assert.throws(() => Graph.serialize(g),/Disconnected destination: Reception/);
  delete g.destinations.reception;
  const warnings = [];
  assert.deepEqual(Graph.validate(g,warnings),[]);
  assert.match(warnings.join(),/reception/);
});
test('changing starts swaps IDs and preserves physical destinations and edges', () => {
  const g = graph();
  Graph.rename(g,'reception','entrance',true);
  assert.deepEqual(g.nodes.entrance,[400,716]);
  assert.equal(g.destinations.entrance,'Reception');
  assert.deepEqual(g.edges[0],['reception','lobby']);
  assert.deepEqual(g.edges[1],['lobby','entrance']);
  assert.deepEqual(Graph.validate(g),[]);
});
test('letterboxing with nonzero viewBox origins in both directions', () => {
  for (const [w,h] of [[448,1048],[1248,848]]) {
    const t = Graph.transform([-100,50,400,500],w,h);
    assert.deepEqual(t.point(w/2,h/2),[100,300]);
    assert.deepEqual(t.point(...t.screen([20,180])),[20,180]);
  }
});
