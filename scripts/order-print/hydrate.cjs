// Bundle the actual component for controlled browser layout effects; no new dependencies.
const fs=require('node:fs');
const path=require('node:path');
const {build}=require('esbuild');
module.exports=async function clientView(root) {
 const result=await build({absWorkingDir:root,stdin:{contents:`import React from 'react';import {hydrateRoot} from 'react-dom/client';import View from './src/components/print/OrderPrintView';hydrateRoot(document.getElementById('fixture-root'),React.createElement(View,window.orderFixture));requestAnimationFrame(()=>requestAnimationFrame(()=>window.fixtureHydrated=true));`,resolveDir:root,loader:'tsx'},bundle:true,jsx:"automatic",write:false,format:'iife',platform:'browser',define:{'process.env.NODE_ENV':'"production"'},plugins:[{name:'css-module-identities',setup(build){build.onLoad({filter:/\.module\.css$/},args=>{const names=[...fs.readFileSync(args.path,'utf8').matchAll(/\.([A-Za-z_][\w-]*)/g)].map(x=>x[1]);return {contents:'export default '+JSON.stringify(Object.fromEntries(names.map(n=>[n,n]))),loader:'js'};});}}]});
 return result.outputFiles[0].text;
};
