// Renders 1920x1080 slides + thumbnail with Playwright.
const { chromium } = require('playwright');
const fs = require('fs');

const css = `
*{margin:0;padding:0;box-sizing:border-box}
body{width:1920px;height:1080px;font-family:'Inter',sans-serif;color:#F4F1EA;
 background:radial-gradient(circle at 20% 15%,#1d3b34 0%,#0e1a17 55%,#08100e 100%);
 display:flex;flex-direction:column;justify-content:center;padding:0 160px;position:relative;overflow:hidden}
.brand{position:absolute;top:60px;left:160px;font-weight:800;font-size:34px;letter-spacing:2px;color:#7FE0B0}
.brand span{color:#F4F1EA}
.tag{display:inline-block;background:#7FE0B0;color:#08100e;font-weight:800;font-size:38px;padding:12px 28px;border-radius:14px;margin-bottom:40px;align-self:flex-start}
h1{font-size:120px;font-weight:900;line-height:1.02;letter-spacing:-3px}
h2{font-size:84px;font-weight:800;line-height:1.08;letter-spacing:-2px;margin-bottom:50px}
.big{font-size:260px;font-weight:900;color:#7FE0B0;letter-spacing:-8px;line-height:1}
.sub{font-size:48px;color:#B9C4BF;margin-top:24px;font-weight:500;line-height:1.3}
.row{display:flex;gap:40px;margin-top:20px}
.card{flex:1;background:rgba(255,255,255,.06);border:2px solid rgba(127,224,176,.25);border-radius:28px;padding:44px}
.card b{display:block;font-size:96px;color:#7FE0B0;font-weight:900;letter-spacing:-3px}
.card p{font-size:40px;color:#D6DDD9;margin-top:10px;line-height:1.25}
.bar{height:90px;border-radius:18px;display:flex;align-items:center;padding-left:30px;font-size:42px;font-weight:800}
ul{list-style:none}
li{font-size:62px;font-weight:700;margin:26px 0;display:flex;gap:30px;align-items:center}
li i{font-style:normal;background:#7FE0B0;color:#08100e;width:90px;height:90px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-weight:900;flex-shrink:0}
.foot{position:absolute;bottom:50px;left:160px;font-size:26px;color:#6F7E78}
`;

const brand = `<div class="brand">GELD<span>KLAR</span></div>`;
const foot = `<div class="foot">Keine Steuerberatung · Stand: 2026 · Angaben ohne Gewähr</div>`;

const slides = [
  // 0 Hook
  `<div class="tag">ETF &amp; STEUERN</div><h1>Wie viel Steuern<br>zahlst du <span style="color:#7FE0B0">wirklich</span>?</h1><p class="sub">3 Regeln, die dir jedes Jahr Geld sparen – legal.</p>`,
  // 1 Abgeltungsteuer
  `<div class="tag">GRUNDLAGEN</div><h2>Abgeltungsteuer</h2>
   <div class="row"><div class="card"><b>25 %</b><p>Abgeltungsteuer</p></div>
   <div class="card"><b>+ 5,5 %</b><p>Soli auf die Steuer</p></div>
   <div class="card" style="border-color:#7FE0B0"><b>≈ 26,4 %</b><p>Gesamt (ohne Kirchensteuer)</p></div></div>`,
  // 2 Freistellungsauftrag
  `<div class="tag">REGEL 1</div><h2>Freistellungsauftrag</h2>
   <div class="row"><div class="card"><b>1.000 €</b><p>steuerfrei pro Jahr<br>(Single)</p></div>
   <div class="card"><b>2.000 €</b><p>steuerfrei pro Jahr<br>(Verheiratete)</p></div></div>
   <p class="sub">⚠️ Ohne Auftrag zieht die Bank die Steuer sofort ab. Aufteilbar auf mehrere Banken.</p>`,
  // 3 Teilfreistellung
  `<div class="tag">REGEL 2</div><h2>Teilfreistellung</h2>
   <p class="sub" style="margin:0 0 20px">100 € Gewinn mit einem Aktien-ETF:</p>
   <div class="bar" style="background:#7FE0B0;color:#08100e;width:100%">30 € steuerfrei</div>
   <div class="bar" style="background:rgba(255,255,255,.12);width:70%;margin-top:20px">70 € steuerpflichtig</div>
   <p class="sub">Effektive Steuer: <b style="color:#7FE0B0">≈ 18,5 %</b> statt 26,4 % · ab 51 % Aktienquote</p>`,
  // 4 Vorabpauschale
  `<div class="tag">REGEL 3</div><h2>Vorabpauschale</h2>
   <ul><li><i>📅</i>Wird im Januar abgebucht</li>
   <li><i>🔁</i>Vor allem thesaurierende ETFs</li>
   <li><i>✅</i>Wird beim Verkauf angerechnet</li>
   <li><i>💶</i>Geld auf dem Verrechnungskonto lassen</li></ul>`,
  // 5 Bonus NV
  `<div class="tag">BONUS</div><h2>Nichtveranlagungs-<br>bescheinigung</h2>
   <p class="sub">Niedriges Einkommen (z. B. Studium)?<br>Dann bleiben Kapitalerträge auch <b style="color:#7FE0B0">über 1.000 €</b> steuerfrei.</p>`,
  // 6 Summary
  `<div class="tag">ZUSAMMENFASSUNG</div>
   <ul><li><i>1</i>Freistellungsauftrag stellen</li>
   <li><i>2</i>Teilfreistellung bei Aktien-ETFs nutzen</li>
   <li><i>3</i>Geld für die Vorabpauschale bereithalten</li></ul>`,
  // 7 Outro
  `<h1 style="text-align:center">Abonnieren 🔔</h1><p class="sub" style="text-align:center">Jede Woche: ETFs · Sparen · Steuern – klar erklärt.</p>`,
];

const thumb = `<body style="padding:0 110px">
  <div style="font-size:190px;font-weight:900;line-height:.95;letter-spacing:-6px">ETF<br><span style="color:#7FE0B0">STEUERN</span></div>
  <div style="margin-top:40px;display:flex;gap:30px;align-items:center">
    <div style="background:#FF5A4E;color:#fff;font-size:90px;font-weight:900;padding:10px 36px;border-radius:20px;text-decoration:line-through">26,4 %</div>
    <div style="font-size:90px;font-weight:900">→</div>
    <div style="background:#7FE0B0;color:#08100e;font-size:90px;font-weight:900;padding:10px 36px;border-radius:20px">0 %?</div>
  </div>
  <div style="position:absolute;right:110px;top:90px;font-size:300px">💶</div>
</body>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
  fs.mkdirSync('slides', { recursive: true });
  for (let i = 0; i < slides.length; i++) {
    await page.setContent(`<html><head><style>${css}</style></head><body>${brand}${slides[i]}${foot}</body></html>`);
    await page.screenshot({ path: `slides/s${i}.png` });
  }
  await page.setContent(`<html><head><style>${css}</style></head>${thumb}</html>`);
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.setContent(`<html><head><style>${css} body{width:1280px;height:720px;transform:scale(1);} </style></head>${thumb.replace(/190px/g,'130px').replace(/90px/g,'62px').replace(/300px/g,'200px').replace(/110px/g,'70px')}</html>`);
  await page.screenshot({ path: 'thumbnail.png' });
  await browser.close();
})();
