const fs=require('fs'),path=require('path');
const src='nodes/OtiWa/otiwa.png';
for (const d of ['dist/nodes/OtiWa/otiwa.png','dist/credentials/otiwa.png']) { fs.mkdirSync(path.dirname(d),{recursive:true}); fs.copyFileSync(src,d); }
