'use strict';
// Optional developer test. Run with Node and a Chromium executable path.
// The test page is a temporary copy, with fixture files embedded for file://.
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {pathToFileURL} = require('node:url');
const {execFileSync} = require('node:child_process');
const browser = process.argv[2];
if (!browser) throw Error('Pass the path to Chrome or Edge as the first argument.');
const read = file => fs.readFileSync(path.join(__dirname,file),'utf8');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(),'waytoward-test-'));

async function exercise(svg, json) {
  const get = id => document.getElementById(id);
  function check(ok, message) { if (!ok) throw Error(message); }
  async function load(id, name, content) {
    const data = new DataTransfer();
    data.items.add(new File([content],name));
    get(id).files = data.files;
    await get(id).onchange();
    check(!get('error').textContent,get('error').textContent);
  }
  await load('svgFile','demo-large.svg',svg);
  await load('jsonFile','demo-large_graph.json',json);
  check(!get('export').disabled,'Export disabled');
  let download;
  HTMLAnchorElement.prototype.click = function() { download = this; };
  get('export').click();
  check(download.download === 'demo-large_graph.json','Filename');
  check(JSON.stringify(JSON.parse(await captured.text())) === JSON.stringify(JSON.parse(json)),'Round trip');
  const c = get('canvas');
  const rect = c.getBoundingClientRect();
  const k = Math.min((rect.width-48)/600,(rect.height-48)/800);
  const pixel = (x,y) => [rect.width/2+(x-300)*k, rect.height/2+(y-400)*k];
  const [sx,sy] = pixel(70,190);
  const rgba = c.getContext('2d').getImageData(sx*c.width/rect.width,sy*c.height/rect.height,1,1).data;
  check(rgba.join() === '212,231,255,255','SVG did not render: '+rgba);
  function click(x,y) {
    const [px,py] = pixel(x,y);
    c.dispatchEvent(new PointerEvent('pointerdown',{
      clientX:rect.left+px, clientY:rect.top+py, bubbles:true,
    }));
  }
  document.querySelector('[data-mode=add]').click();
  for (const [id,x,y] of [['test_one',300,400],['test_two',150,200]]) {
    click(x,y);
    check(Number(get('x').value)===x && Number(get('y').value)===y,'Coordinates '+get('x').value+','+get('y').value);
    get('id').value = id;
    get('save').click();
    check(!get('error').textContent,'Failed to save '+id);
  }
  document.querySelector('[data-mode=connect]').click();
  click(300,400);
  click(150,200);
  check(get('counts').textContent === '22 nodes · 22 edges',get('counts').textContent);
  document.querySelector('[data-mode=select]').click();
  click(225,300);
  check(!get('edgeForm').hidden,'Cannot select edge');
  get('remove').click();
  check(get('counts').textContent.endsWith('21 edges'),'Delete edge');

  // Add a reachable destination, then load the export into a fresh floor.
  document.querySelector('[data-mode=add]').click();
  click(300,80);
  get('id').value = 'north_stop';
  get('dest').click();
  get('name').value = 'North stop';
  get('save').click();
  check(get('export').disabled,'Disconnected destination should block export');
  document.querySelector('[data-mode=connect]').click();
  click(300,80);
  click(200,80);
  check(!get('export').disabled,'Connected destination should allow export');
  get('export').click();
  const edited = await captured.text();
  const expected = JSON.parse(json);
  expected.nodes.test_one = [300,400];
  expected.nodes.test_two = [150,200];
  expected.nodes.north_stop = [300,80];
  expected.destinations.north_stop = 'North stop';
  expected.edges.push(['north_stop','west_north']);
  check(JSON.stringify(JSON.parse(edited)) === JSON.stringify(expected),'Edited graph differs');
  await load('svgFile','demo-large.svg',svg);
  await load('jsonFile','demo-large_graph.json',edited);
  check(!get('export').disabled,'Re-imported graph cannot be exported');
  captured = null;
  get('export').click();
  check(await captured.text() === edited,'Re-export changed the graph');
  return 'PASS '+innerWidth+'x'+innerHeight+' canvas '+rect.width+'x'+rect.height;
}

try {
  for (const name of ['style.css','graph.js','editor.js']) fs.copyFileSync(path.join(__dirname,name),path.join(tmp,name));
  const html = read('index.html').replace('</head>','<script defer src="exercise.js"></script></head>');
  fs.writeFileSync(path.join(tmp,'index.html'),html);
  const fixtures = ['demo-large.svg','demo-large_graph.json'].map(name => read('../../assets/'+name));
  fs.writeFileSync(path.join(tmp,'exercise.js'),[
    'let captured; const originalURL = URL.createObjectURL;',
    'URL.createObjectURL = blob => { captured = blob; return originalURL.call(URL,blob); };',
    '('+exercise.toString()+')(...'+JSON.stringify(fixtures)+')',
    '.then(result => document.title = result).catch(e => document.title = "FAIL "+e.message);',
  ].join('\n'));
  for (const size of ['1440,900','940,1100']) {
    const doc = execFileSync(browser,[
      '--headless','--disable-background-networking','--no-first-run',
      '--user-data-dir='+path.join(tmp,'profile'),'--window-size='+size,
      '--virtual-time-budget=4000','--dump-dom',pathToFileURL(path.join(tmp,'index.html')).href,
    ],{encoding:'utf8',windowsHide:true,timeout:30000,stdio:['ignore','pipe','pipe']});
    const title = doc.match(/<title>(.*?)<\/title>/)?.[1];
    if (!title?.startsWith('PASS')) throw Error(title || 'No browser result');
    console.log(title);
  }
} finally {
  fs.rmSync(tmp,{recursive:true,force:true,maxRetries:5});
}
