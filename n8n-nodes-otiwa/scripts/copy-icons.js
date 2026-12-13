const fs=require('fs'),path=require('path');
for (const f of ['nodes/OtiWa/otiwa.svg']) { const d=path.join('dist',f); fs.mkdirSync(path.dirname(d),{recursive:true}); fs.copyFileSync(f,d); }
fs.copyFileSync('nodes/OtiWa/otiwa.svg','dist/credentials/otiwa.svg');
