const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const code=fs.readFileSync(__dirname+'/mobile.js','utf8');
const body=code.slice(code.indexOf('async function load('),code.indexOf('const auto='));
const ctx={console,setTimeout,clearTimeout,Date,JSON,Number,Promise,profile:{},p:{isConnected:true},cut:{value:'2026-12-17'},district:{value:'0'},municipality:{value:''},result:{replaceChildren(){}},stamp:{},refresh:{},lastDay:'2026-12-17',followToday:true,ticket:0,version:0,inflight:false,currentKey:'',lastSuccess:null,epoch:1,lastAttempt:0,active:()=>true,date:()=> '2026-12-17',cached:{},slots:{},calls:[],fail:{},shape:{},el:(tag,text)=>({text,childNodes:[]}),historical:()=>{},field:()=>{},clinical:()=>{},dif:()=>{}};
ctx.reset=()=>{ctx.version++;ctx.cached={};ctx.lastSuccess=null;ctx.slots=Object.fromEntries(['hist','campo','detail','dif'].map(k=>[k,{warnings:[],renders:0,querySelector(){return this.warnings.length?{remove:()=>this.warnings.shift()}:null},prepend(x){this.warnings.unshift(x)},replaceChildren(){this.renders++}}]))};
ctx.rpc=async n=>{ctx.calls.push(n);if(ctx.fail[n])throw Error(ctx.fail[n]);if(n in ctx.shape)return ctx.shape[n];return n.endsWith('solicitudes')?[]:{}};
vm.createContext(ctx);vm.runInContext(body,ctx);
(async()=>{
 await ctx.load();assert.equal(ctx.calls.length,5);assert.equal(ctx.refresh.disabled,false);assert.match(ctx.stamp.textContent,/Datos consultados/);
 ctx.fail.nf_ejecutivo_tablas='Fallo simulado';await ctx.load();assert.match(ctx.slots.campo.warnings[0].text,/Datos anteriores/);assert.match(ctx.slots.detail.warnings[0].text,/Datos anteriores/);assert.match(ctx.slots.dif.warnings[0].text,/Datos anteriores/);assert.match(ctx.stamp.textContent,/3 sección/);
 ctx.fail={};await ctx.load();assert.equal(ctx.slots.campo.warnings.length,0);assert.match(ctx.stamp.textContent,/Datos consultados/);
 ctx.fail.nf_ejecutivo_complementos='Fallo';await ctx.load();assert.match(ctx.stamp.textContent,/2 sección/);assert.equal(ctx.slots.hist.warnings.length,1);assert.equal(ctx.slots.detail.warnings.length,1);
 ctx.fail={};ctx.shape.nf_ejecutivo_dif_solicitudes={};await ctx.load();assert.match(ctx.slots.dif.warnings[0].text,/Respuesta inesperada/);
 ctx.shape={};ctx.cut.value='';ctx.refresh.disabled=true;await ctx.load();assert.equal(ctx.refresh.disabled,false);
 ctx.cut.value='2026-12-17';await ctx.load();assert.match(ctx.stamp.textContent,/Datos consultados/);
 console.log('7 pruebas de regresión del flujo de actualización: OK');
})().catch(e=>{console.error(e);process.exitCode=1});
