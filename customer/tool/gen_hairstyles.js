// Generates assets/data/hairstyles.json (bundled offline fallback catalog).
// Usage: node tool/gen_hairstyles.js assets/data/hairstyles.json
const S = { O: 'Oval', R: 'Round', S: 'Square', H: 'Heart', L: 'Oblong' };
const H = 'Haircut', ST = 'Styling', BD = 'Beard trim', BS = 'Beard styling',
  CL = 'Hair colour', HL = 'Highlights', SP = 'Hair spa',
  KR = 'Keratin / smoothening', WB = 'Hair wash & blow-dry';
// name | audience | shapes | length | maintenance | description | tags | services
const rows = `
Classic Taper|men|ORSHL|short|low|Short sides blending into a slightly longer top. Clean, office-ready and easy to maintain.|classic,office|${H}
High Fade with Quiff|men|RSO|short|high|Skin-fade sides with volume swept up at the front. Adds height to rounder faces.|fade,volume|${H},${ST}
Textured Crop|men|ORSHL|short|low|Short, choppy top with a light fringe. Texture hides a strong jaw or high forehead.|crop,texture|${H},${ST}
Side Part|men|OSLH|short|low|A neat parting with tidy sides. Timeless and formal.|classic,formal|${H},${ST}
Pompadour|men|OSH|medium|high|Voluminous swept-back top with short sides. Adds length and drama.|volume,retro|${H},${ST}
Slick Back|men|OSHL|medium|medium|Hair combed back with product for a polished finish.|formal,slick|${H},${ST}
Undercut with Long Top|men|ORSH|medium|high|Shaved sides with a longer disconnected top that can be styled up or back.|undercut,trend|${H},${ST}
Messy Fringe|men|OSLR|medium|low|Soft, tousled fringe that shortens a long face and softens angles.|fringe,casual|${H}
Buzz Cut|men|OS|short|low|Even clipper cut all over. Best for well-shaped heads and strong jaws.|clipper,minimal|${H}
Crew Cut|men|ORSL|short|low|Short tapered sides with a slightly longer top. Sporty and neat.|sporty,classic|${H}
French Crop|men|ORHL|short|low|Short textured top with a blunt fringe. Balances a long forehead.|fringe,crop|${H}
Ivy League|men|OSHR|short|low|Short sides with a longer parted top. Smart and versatile.|classic,preppy|${H},${ST}
Curly Top Fade|men|ROSH|medium|medium|Natural curls on top with faded sides. Adds shape and height.|curls,fade|${H},${ST}
Man Bun|men|OSL|long|medium|Long hair gathered at the crown. Pairs well with a defined beard.|long,tied|${H},${BS}
Shoulder-length Waves|men|OSHL|long|medium|Loose natural waves that frame the face.|long,waves|${H},${ST}
Short Layers with Stubble|men|OSRL|short|low|Light layers with groomed stubble to add definition.|stubble,layers|${H},${BD}
Full Beard with Fade|men|ROHL|short|high|Faded sides flowing into a full, shaped beard. Adds structure to chin and jaw.|beard,fade|${H},${BS}
Goatee Style|men|ROHS|short|medium|A shaped goatee lengthens round faces and adds chin weight to heart shapes.|beard,goatee|${BS},${BD}
Anchor Beard|men|RHO|short|medium|Connected chin beard and moustache that adds definition.|beard,defined|${BS}
Spiky Crop|men|OSLR|short|medium|Short spikes with a textured finish for a youthful look.|spiky,youth|${H},${ST}
Long Layers|women|ORSHL|long|medium|Face-framing layers that add movement and soften angles. Works on most shapes.|layers,long|${H},${WB}
Blunt Bob|women|OHL|medium|medium|A sleek chin or jaw length bob. Adds width to long faces.|bob,sleek|${H},${WB}
Lob (Long Bob)|women|ORSHL|medium|low|Collarbone-length cut that is flattering on almost every shape.|bob,easy|${H},${ST}
Pixie Cut|women|OH|short|high|Short, textured and bold. Highlights cheekbones and eyes.|short,bold|${H},${ST}
Curtain Bangs|women|ORSHL|long|low|Centre-parted fringe that sweeps to the sides, softening the forehead and jaw.|bangs,soft|${H}
Side-swept Bangs|women|ORHS|medium|low|Diagonal fringe that adds asymmetry and softens a strong jaw.|bangs,asymmetric|${H},${ST}
Beach Waves|women|OSHLR|long|medium|Loose, tousled waves for a relaxed look. Adds width for narrow jaws.|waves,casual|${WB},${ST}
Soft Curls|women|OSHL|long|medium|Defined ringlets with volume at the ends to balance a narrow chin.|curls,volume|${H},${WB}
Shag Cut|women|ORSHL|medium|medium|Choppy layers and a wispy fringe. Plenty of texture and personality.|shag,texture|${H},${ST}
Asymmetrical Bob|women|ROSH|medium|medium|A bob longer on one side to create angles and elongate.|bob,angular|${H},${ST}
Sleek Straight|women|OHSL|long|high|Long, glossy straight hair. Ideal for oval faces, finished with smoothing treatment.|straight,glossy|${WB},${KR}
High Ponytail|women|OSHR|long|low|A lifted ponytail that elongates round faces and shows off a defined jaw.|updo,easy|${ST}
Messy Bun|women|OSHR|long|low|A relaxed top bun adds height to the face.|updo,casual|${ST}
Braided Crown|women|OSR|long|medium|A woven braid around the head. Great for events.|braids,festive|${ST}
Layered Pixie Bob|women|OSH|short|medium|A cropped bob with feathered layers for texture and lift.|short,layers|${H},${ST}
Balayage Long Layers|women|OSHRL|long|high|Hand-painted highlights over long layers for dimension.|colour,balayage|${CL},${HL},${H}
Ombre Waves|women|OSRH|long|high|Dark roots fading into lighter ends with soft waves.|colour,ombre|${CL},${H}
Face-framing Highlights|women|ORSHL|medium|high|Light strands around the face to brighten and contour.|colour,highlights|${HL},${H}
Wavy Shoulder Cut|women|OSH|medium|low|A shoulder-grazing cut with waves, balancing a broad forehead.|waves,medium|${H},${WB}
Textured Lob with Fringe|women|OSL|medium|medium|A slightly choppy lob with a full fringe, shortening long faces.|bob,fringe|${H}
Voluminous Blowout|women|OHSL|long|medium|Bouncy salon blow-dry with body at the roots and ends.|blowout,party|${WB},${ST}
Butterfly Cut|women|ORHSL|long|medium|Short upper layers with long lower layers for airy volume.|layers,volume|${H},${WB}
Sleek Low Bun|women|OS|long|low|Smooth low bun with a centre or side parting. Elegant and polished.|updo,formal|${ST}
Keratin Smooth Long|women|ORSHL|long|medium|Frizz-free straightened length after smoothening.|smooth,treatment|${KR},${H}
Natural Curl Crop|unisex|ROSH|short|medium|Cropped curls that keep shape and volume with minimal effort.|curls,short|${H}
Wolf Cut|unisex|ORSHL|medium|medium|Shaggy layers with a mullet-inspired shape. Modern and edgy.|layers,trend|${H},${ST}
Soft Undercut|unisex|OSHR|short|medium|Short back and sides with a longer, soft top. Easy to style.|undercut,soft|${H}
Mid-length Layers|unisex|ORSHL|medium|low|Simple layers around shoulder length. Easy to carry every day.|layers,easy|${H}
Straight Jaw Bob|unisex|OHL|medium|medium|Straight jaw-length cut with a smooth finish.|bob,minimal|${H}
Textured Fringe Crop|unisex|ORSL|short|low|A short crop with a textured fringe. Minimal upkeep.|crop,fringe|${H}
Long Straight, Middle Part|unisex|OSH|long|medium|Long straight hair parted in the middle for a clean, symmetrical frame.|long,straight|${H},${WB}
Short Curls with Taper|unisex|ROHS|short|low|Curly top with tapered sides and neckline.|curls,taper|${H}
Colour Pop Highlights|unisex|ORSHL|medium|high|Fashion colour streaks over your cut for a standout look.|colour,fun|${HL},${CL}
Hair Spa Refresh|unisex|ORSHL|medium|low|Hair spa and scalp care to keep any style healthy and shiny.|care,spa|${SP}
Classic Scissor Cut|unisex|ORSHL|medium|low|A tailored scissor cut matched to your face and hair type.|classic,custom|${H},${WB}
`.trim().split('\n');

const out = rows.map((r, i) => {
  const [name, aud, sh, len, maint, desc, tags, svc] = r.split('|');
  const shapes = [...new Set(sh.split('').map((c) => S[c]))];
  return {
    id: 'hs-' + String(i + 1).padStart(3, '0'),
    name, audience: aud, faceShapes: shapes, length: len, description: desc,
    tags: tags.split(','), maintenance: maint, imageMediaId: null,
    serviceNames: svc.split(','),
  };
});
require('fs').writeFileSync(process.argv[2], JSON.stringify(out, null, 1) + '\n');
const cnt = {};
for (const s of Object.values(S))
  for (const a of ['men', 'women', 'unisex'])
    cnt[s + '/' + a] = out.filter((h) => h.faceShapes.includes(s) && h.audience === a).length;
console.log(out.length, JSON.stringify(cnt));
