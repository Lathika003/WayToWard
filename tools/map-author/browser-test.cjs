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

async function exercise(svg, json, labels) {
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

  get('nodes').value = 'west_upper';
  get('nodes').dispatchEvent(new Event('change'));
  get('id').value = 'different_id';
  const originalConfirm = window.confirm;
  let warning;
  window.confirm = message => { warning = message; return false; };
  get('save').click();
  window.confirm = originalConfirm;
  check(warning?.includes('printed QR codes'),'Missing QR rename warning');
  get('export').click();
  check(await captured.text() === edited,'Cancelled rename modified graph');

  document.querySelector('[data-mode=labels]').click();
  await load('labelFile','demo-large.json',labels);
  get('exportLabels').click();
  check(download.download === 'demo-large.json','Label filename');
  check(JSON.stringify(JSON.parse(await captured.text())) === JSON.stringify(JSON.parse(labels)),'Label round trip');
  click(300,400);
  get('labelText').value = 'Test label';
  get('saveLabel').click();
  check(get('labelX').value === '300' && get('labelY').value === '400','Label placement');
  click(300,400);
  const [mx,my] = pixel(250,420);
  for (const type of ['pointermove','pointerup']) {
    c.dispatchEvent(new PointerEvent(type,{clientX:rect.left+mx,clientY:rect.top+my}));
  }
  get('labelText').value = 'Moved';
  get('saveLabel').click();
  get('exportLabels').click();
  const moved = JSON.parse(await captured.text()).labels.at(-1);
  check(moved.text === 'Moved' && moved.x === 250 && moved.y === 420,'Label drag or rename');
  get('deleteLabel').click();
  get('exportLabels').click();
  check(JSON.stringify(JSON.parse(await captured.text())) === JSON.stringify(JSON.parse(labels)),'Label deletion');
  get('export').click();
  check(await captured.text() === edited,'Label edits affected the graph');

  document.querySelector('[data-mode=cards]').click();
  check(get('print').disabled,'No nodes selected');
  const selected = ['entrance','ward_6_door','west_upper'];
  for (const id of selected) get('choices').querySelector('input[value="'+id+'"]').click();
  const cards = [...get('cards').querySelectorAll('article')];
  check(cards.length === selected.length && !get('print').disabled,'Card count or print unavailable');
  const rendered = cards.map(card => {
    const canvas = card.querySelector('canvas');
    const payload = card.querySelector('code').textContent;
    const ctx = canvas.getContext('2d');
    const pixels = ctx.getImageData(0,0,canvas.width,canvas.height).data;
    for (let y=0; y<canvas.height; y++) for (let x=0; x<canvas.width; x++) {
      const i = 4*(y*canvas.width+x), v = pixels[i];
      check((v === 0 || v === 255) && pixels[i+1] === v && pixels[i+2] === v && pixels[i+3] === 255,'Contrast');
      if (x<50 || y<50 || x>=canvas.width-50 || y>=canvas.height-50) check(v===255,'Quiet zone');
    }
    return [payload,canvas.toDataURL().split(',')[1]];
  });
  const expectedCodes = selected.map(id => 'waytoward:v1:demo-large:'+id);
  check(expectedCodes.every(code => rendered.some(([payload]) => payload === code)),'Wrong QR selection');
  check(cards.some(card => card.querySelector('strong').textContent === 'Ward 6'),'Destination name');
  const result = document.createElement('output');
  result.hidden = true;
  result.id = 'qr-results';
  result.textContent = JSON.stringify(rendered);
  document.body.append(result);
  return 'PASS '+innerWidth+'x'+innerHeight+' canvas '+rect.width+'x'+rect.height;
}

try {
  fs.mkdirSync(path.join(tmp,'vendor'));
  for (const name of ['style.css','graph.js','editor.js','exports.js','vendor/qrcode.js']) fs.copyFileSync(path.join(__dirname,name),path.join(tmp,name));
  const html = read('index.html').replace('</head>','<script defer src="exercise.js"></script></head>');
  fs.writeFileSync(path.join(tmp,'index.html'),html);
  const fixtures = ['demo-large.svg','demo-large_graph.json','demo-large.json'].map(name => read('../../assets/'+name));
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
    if (process.argv.includes('--decode')) {
      const images = doc.match(/<output [^>]*id="qr-results"[^>]*>(.*?)<\/output>/)[1];
      const decoder = `
import base64, cv2, json, numpy as np, sys
for expected, png in json.load(sys.stdin):
    image = cv2.imdecode(np.frombuffer(base64.b64decode(png), np.uint8), 0)
    actual = cv2.QRCodeDetector().detectAndDecode(image)[0]
    if actual != expected:
        raise ValueError((expected, actual))
    print("Decoded", actual)
`;
      console.log(execFileSync(process.platform === 'win32' ? 'py' : 'python3',
        ['-c',decoder],{input:images,encoding:'utf8'}).trim());
    }
  }
  if (process.argv.includes('--print')) {
    const pdf = path.join(tmp,'cards.pdf');
    execFileSync(browser,[
      '--headless','--disable-background-networking','--no-first-run','--no-pdf-header-footer',
      '--user-data-dir='+path.join(tmp,'profile'),'--window-size=1440,900',
      '--virtual-time-budget=4000','--print-to-pdf='+pdf,pathToFileURL(path.join(tmp,'index.html')).href,
    ],{windowsHide:true,timeout:30000,stdio:'pipe'});
    const contents = fs.readFileSync(pdf,'latin1');
    const images = contents.match(/\/Subtype\s*\/Image\b/g) || [];
    if (images.length !== 3) throw Error('Expected 3 printed QR images, found '+images.length);
    console.log('PASS print sheet with 3 QR images');
  }
} finally {
  fs.rmSync(tmp,{recursive:true,force:true,maxRetries:5});
}
