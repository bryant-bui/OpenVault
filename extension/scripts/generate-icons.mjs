/** OpenVault 1A icon generator: royal-blue rounded square, white split O, center dot. */
import fs from "node:fs"; import path from "node:path"; import zlib from "node:zlib";
const SIZES=[16,32,48,128], OUT=path.resolve(import.meta.dirname,"../public/icons");
function crc32(buf){let c=0xffffffff;for(let i=0;i<buf.length;i++){c^=buf[i];for(let k=0;k<8;k++)c=(c>>>1)^(0xedb88320&-(c&1));}return(c^0xffffffff)>>>0;}
function chunk(type,data){const t=Buffer.from(type),l=Buffer.alloc(4);l.writeUInt32BE(data.length);const crc=Buffer.alloc(4);crc.writeUInt32BE(crc32(Buffer.concat([t,data])));return Buffer.concat([l,t,data,crc]);}
function png(size,rgba){const ihdr=Buffer.alloc(13);ihdr.writeUInt32BE(size,0);ihdr.writeUInt32BE(size,4);ihdr[8]=8;ihdr[9]=6;const stride=size*4,raw=Buffer.alloc((stride+1)*size);for(let y=0;y<size;y++)rgba.copy(raw,y*(stride+1)+1,y*stride,(y+1)*stride);return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk("IHDR",ihdr),chunk("IDAT",zlib.deflateSync(raw,{level:9})),chunk("IEND",Buffer.alloc(0))]);}
function sdBox(x,y,b,r){const qx=Math.abs(x)-b+r,qy=Math.abs(y)-b+r;return Math.hypot(Math.max(qx,0),Math.max(qy,0))+Math.min(Math.max(qx,qy),0)-r;}
function render(size,locked=false){const rgba=Buffer.alloc(size*size*4),SS=4;for(let y=0;y<size;y++)for(let x=0;x<size;x++){let R=0,G=0,B=0,A=0;for(let sy=0;sy<SS;sy++)for(let sx=0;sx<SS;sx++){const u=((x+(sx+.5)/SS)/size)*2-1,v=((y+(sy+.5)/SS)/size)*2-1;if(sdBox(u,v,.96,.46)>0)continue;let r=0,g=59,b=195;const ring=Math.abs(Math.hypot(u,v)-.64)<=.15&&Math.abs(u)>.13;const dot=Math.hypot(u,v)<=.08;if(ring||dot){r=g=b=255;}
if(locked&&Math.hypot(u-.58,v-.58)<=.34){r=245;g=158;b=11;const dx=u-.58,dy=v-.58;if(sdBox(dx,dy-.07,.16,.13,.04)<=0||(dy<=-.02&&Math.hypot(dx,dy+.04)>=.07&&Math.hypot(dx,dy+.04)<=.13)){r=g=b=255;}}
R+=r;G+=g;B+=b;A+=255;}const i=(y*size+x)*4,n=SS*SS;if(A){const a=A/n;rgba[i]=Math.min(255,R/n*255/a);rgba[i+1]=Math.min(255,G/n*255/a);rgba[i+2]=Math.min(255,B/n*255/a);rgba[i+3]=a;}}return png(size,rgba);}
fs.mkdirSync(OUT,{recursive:true});for(const s of SIZES){fs.writeFileSync(path.join(OUT,`icon-${s}.png`),render(s));fs.writeFileSync(path.join(OUT,`icon-locked-${s}.png`),render(s,true));}
console.log("Generated OpenVault 1A icons");
