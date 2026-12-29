// 把 svg.json 逐張轉成透明 png（需要 playwright）
const {chromium}=require('playwright');const fs=require('fs');const S=JSON.parse(fs.readFileSync('svg.json'));
(async()=>{const b=await chromium.launch();const p=await b.newPage();fs.mkdirSync('png',{recursive:true});
for(const [n,[w,h,s]] of Object.entries(S)){await p.setViewportSize({width:w,height:h});await p.setContent('<style>*{margin:0;background:transparent}svg{display:block}</style>'+s);await p.screenshot({path:`png/${n}.png`,omitBackground:true})}
await b.close()})()
