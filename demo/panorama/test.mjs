import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
const html=fs.readFileSync(new URL('./index.html',import.meta.url),'utf8');
const source=html.split('<script>')[1].split('</script>')[0];
const ctx=vm.createContext({});
vm.runInContext(source.slice(0,source.indexOf('(function ui')),ctx);
const result=vm.runInContext(`(()=>{
const data=fixture(), f={start:'2026-01-01',end:'2027-01-01',d:'',municipio:'',sexo:'',edad:'',afiliacion:'',cl:''};
const a=compute(data,f), ds=[1,2,3,4,5,6].map(d=>compute(data,{...f,d:String(d)}));
return {unique:a.evaluated===180,visits:data.v.length>a.evaluated,districtSum:ds.reduce((s,x)=>s+x.evaluated,0)===a.evaluated,counts:Object.values(a.counts).reduce((s,x)=>s+x,0)===a.evaluated,nullRate:compute(data,{...f,start:'2025-01-01',end:'2026-01-01'}).rate===null,severe:compute(data,{...f,cl:'DAG'}).evaluated===a.counts.DAG,latest:a.rows.every(x=>!data.v.some(y=>y.id===x.id&&y.date>x.visit.date)),filter:compute(data,{...f,sexo:'F',d:'1'}).rows.every(x=>x.sexo==='F'&&x.d===1),refs:a.done<=a.refs};
})()`,ctx);
for(const [name,passed] of Object.entries(result))assert.equal(passed,true,name);
console.log('9/9 pruebas del motor superadas');
