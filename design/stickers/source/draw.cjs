const sharp=require('../../../web/node_modules/sharp'),fs=require('fs')
const ink='#192639',white='#fff',rose='#e0475b'
const colors={sun:['#fff197','#ffbf35','#ef751e'],red:['#ff9b93','#f44e64','#b91947'],leaf:['#8ce4ad','#28ad80','#086550'],blue:['#bbf4ff','#62b9f6','#3465bf'],ice:['#ffffff','#e8f4ff','#a0bde4'],jade:['#58d8b1','#149376','#075342'],violet:['#c7cdff','#8796ec','#5059ac']}
const defs=Object.entries(colors).map(([k,c])=>`<radialGradient id="${k}" cx=".34" cy=".18" r=".87"><stop stop-color="${c[0]}"/><stop offset=".65" stop-color="${c[1]}"/><stop offset="1" stop-color="${c[2]}"/></radialGradient>`).join('')
const fill=c=>colors[c]?'url(#'+c+')':c
const p=(d,c)=>`<path d="${d}" fill="${fill(c)}"/>`
const l=(d,w=5,c=ink)=>`<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`
const e=(x,y,a,b,c,t=0)=>`<ellipse cx="${x}" cy="${y}" rx="${a}" ry="${b}" fill="${fill(c)}" transform="rotate(${t} ${x} ${y})"/>`
const r=(x,y,w,h,a,c)=>`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${a}" fill="${fill(c)}"/>`
const g=(s,x=0,y=0,a=1,t=0)=>`<g transform="translate(${x} ${y}) rotate(${t}) scale(${a})">${s}</g>`
const heart=p('M0 32C-9 26 -42 5 -35 -16Q-26 -41 0 -23Q26 -41 35 -16C42 5 9 26 0 32','red')+e(-20,-17,7,3,'#ffffff99',-36)
const shine=(x,y,a=1)=>g(p('M0 -18Q3 -3 16 0Q3 3 0 18Q-3 3 -16 0Q-3 -3 0 -18','sun'),x,y,a)
const tick=(x,y,a=1)=>g(e(0,0,39,39,white)+e(0,0,35,35,'jade')+l('M-17 0L-5 12L18 -13',10,white),x,y,a)
const mango=(m='smile')=>p('M-6 -54Q-17 -90 -63 -82Q-53 -39 -6 -54','leaf')+l('M-4 -49Q-10 -69 4 -78',7,'#724429')+p('M0 -58C-46 -64 -77 -28 -72 17C-69 58 -30 78 19 71C57 66 90 37 75 7C58 -24 54 -53 0 -58','sun')+e(-43,-30,13,5,'#ffffff9c',-40)+[-1,1].map(i=>e(i*44,21,11,6,'#f47d51')+(m==='happy'?l(`M${i*29-9} 8q9 -19 18 0`,6):m==='sleep'?l(`M${i*29-9} 6q9 10 18 0`,5):e(i*29,5,5,8,ink))).join('')+(m==='happy'?p('M-15 15H15C15 40 -15 40 -15 15',ink)+p('M-10 29Q0 21 10 29Q0 39 -10 29',rose):m==='ok'?l('M-8 23H8'):l('M-10 18Q0 30 10 18'))
const art={
'nainom-na':g(r(-92,-40,184,80,40,'ice')+p('M0 -40H-52A40 40 0 0 0 -52 40H0Z','red')+l('M-65 -24Q-58 -28 -48 -28H-23',7,'#ffffff99'),115,119,1,-43)+tick(172,169,1.25),
'tapos-ngayon':r(34,43,166,158,30,'ice')+p('M34 88V63Q34 38 59 38H175Q200 38 200 63V88Z','red')+[73,161].map(x=>r(x-9,22,18,41,9,ink)).join('')+tick(117,143,1.18)+shine(201,172,.94),
'pitong-araw':p('M69 132L41 221L79 211L102 235L124 150Z','red')+p('M171 132L199 221L161 211L138 235L116 150Z','red')+e(120,99,87,87,'sun')+e(120,99,73,73,'#d77b19')+e(120,101,70,70,'sun')+Array.from({length:7},(_,j)=>{let a=(j-3)*.424;return e(120+54*Math.sin(a),101-54*Math.cos(a),6,6,ink)}).join('')+g(heart,120,114,1.16),
'mabuti':g(mango('happy'),117,129,1.2)+shine(209,48,.95),
'okay-lang':g(mango('ok'),117,129,1.2),
'hindi-maganda':e(120,120,96,96,ink)+e(120,120,85,85,'#f3f7ff')+l('M72 91L96 80M144 80L168 91M87 163Q120 129 153 163',10)+[88,152].map(x=>e(x,107,7,10,ink)).join(''),
'ako-ang-titingin':g(mango(),100,137,.95,-12)+g(r(-12,-31,24,97,12,'jade')+e(0,-48,46,46,ink)+e(0,-48,35,35,'blue')+e(-3,-45,10,14,ink)+e(-6,-51,3,4,white)+l('M-22 -52Q-19 -66 -7 -69',7,white),171,157,1,-34),
'salamat':g(mango('happy'),118,99,.96)+g(heart,120,179,1.57)+e(67,171,13,21,'sun',-32)+e(173,171,13,21,'sun',32)+shine(205,108),
'tatawag-ako':p('M35 41Q55 20 72 39L95 77Q102 91 85 103L76 111Q93 147 130 163L144 146Q152 136 166 143L206 166Q223 181 201 205Q178 230 132 211C73 187 23 123 21 75Q20 55 35 41','jade')+l('M133 32Q202 40 208 108M132 63Q168 68 176 109',13,ink)+g(heart,133,108,.49),
'pahinga':g(mango('sleep'),105,108,.94,-9)+p('M22 151Q110 127 197 164L180 210Q91 222 22 194Z','violet')+g(r(-31,-81,62,87,13,'ice')+r(-24,-56,48,55,8,'blue')+l('M-14 -46V-21',5,white),183,201,1.19,6),
'pamilya':g(mango(),123,88,.80)+g(mango('happy'),60,166,.69,-12)+g(mango(),177,173,.69,14)+g(heart,119,188,.92),
'wala-pang-balita':r(24,66,192,129,24,'blue')+p('M25 95L119 144L215 95V90Q215 66 192 66H48Q24 66 25 95','ice')+l('M34 182L86 137M206 182L154 137',5,'#ffffff85')+g(mango('sleep'),121,128,.58,6)
}
async function main(){
for (let [name,s] of Object.entries(art)){
let svg=`<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1920" viewBox="-20 -20 280 280"><defs>${defs}</defs>${s}</svg>`
fs.writeFileSync(__dirname+'/'+name+'.svg',svg)
let a=await sharp(Buffer.from(svg)).trim({threshold:1}).resize(832,832,{fit:'inside'}).png().toBuffer()
let {width,height}=await sharp(a).metadata()
let base=await sharp({create:{width:1024,height:1024,channels:4,background:'#0000'}}).composite([{input:a,left:Math.round((1024-width)/2),top:Math.round((1024-height)/2)}]).png().toBuffer()
fs.writeFileSync(name+'.png',base)
}}
main()
