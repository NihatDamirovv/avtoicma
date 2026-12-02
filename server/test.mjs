import assert from 'node:assert/strict';
import { mkdtemp, rm, stat } from 'node:fs/promises';
import { once } from 'node:events';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { createApp } from './main.mjs';

test('accounts, clubs, media, stories, discussions, meetings and directory',async (t)=>{
  const data=await mkdtemp(join(tmpdir(),'avto-test-'));
  let server=createApp(data);
  async function start() { server.listen(0,'127.0.0.1'); await once(server,'listening'); return 'http://127.0.0.1:'+server.address().port; }
  let base=await start();
  t.after(async()=>{server.close(); await once(server,'close');await rm(data,{recursive:true,force:true});});
  async function req(method,path,{token,body,type,status=200,range}={}) {
    const headers={...(token?{authorization:'Bearer '+token}:{}),...(range?{range}:{}),
      ...(body?{'content-type':type??'application/json'}:{})};
    const result=await fetch(base+path,{method,headers,body:body===undefined?undefined:type?body:JSON.stringify(body)});
    const raw=Buffer.from(await result.arrayBuffer());
    const json=result.headers.get('content-type')?.startsWith('application/json')?JSON.parse(raw):raw;
    assert.equal(result.status,status,method+' '+path+': '+JSON.stringify(Buffer.isBuffer(json)?json.length:json));
    return json;
  }
  const registration = async (firstName,lastName) => {
    const result=await req('POST','/auth/register',{body:{firstName,lastName,password:'secret-password'}});
    assert.equal(result.user.name,firstName+' '+lastName);
    return result;
  };
  const admin=await registration('Əli','Məmmədov');
  const member=await registration('Aysel','Həsənova');
  const stranger=await registration('Orxan','Quliyev');
  const owner=admin.token, inside=member.token, outside=stranger.token;
  await req('POST','/auth/login',{body:{firstName:'əli',lastName:'məmmədov',password:'secret-password'}});
  await req('POST','/auth/login',{body:{firstName:'əli',lastName:'məmmədov',password:'wrong-password'},status:401});
  await req('GET','/me',{status:401});

  const club=await req('POST','/clubs',{token:owner,body:{name:'Elantra Club AZ',city:'Bakı',model:'Hyundai Elantra'}});
  assert.equal(club.role,'admin');
  await req('GET','/clubs/'+club.id+'/messages',{token:outside,status:403});
  await req('POST','/clubs/'+club.id+'/join',{token:inside});
  const hello=await req('POST','/clubs/'+club.id+'/messages',{token:inside,body:{body:'Salam!',location:{lat:40.37,lng:49.85}}});
  const chat=await req('GET','/clubs/'+club.id+'/messages',{token:owner});
  assert.equal(chat[0].id,hello.id);
  assert.equal(chat[0].lat,40.37);
  const streamAbort = new AbortController();
  t.after(()=>streamAbort.abort());
  const events=await fetch(base+'/events',{headers:{authorization:'Bearer '+inside},signal:streamAbort.signal});
  assert.equal(events.status,200);
  const reader=events.body.getReader();
  assert.match(Buffer.from((await reader.read()).value).toString(),/active/);
  const quote=await req('POST','/clubs/'+club.id+'/messages',{token:owner,body:{body:'Xoş gəldin!',reply:hello.id}});
  const event=Buffer.from((await reader.read()).value).toString();
  assert(event.includes('/clubs/'+club.id+'/messages'));
  const refreshed=await req('GET','/clubs/'+club.id+'/messages',{token:inside});
  assert.equal(refreshed.at(-1).replyBody,'Salam!');
  await req('DELETE','/clubs/'+club.id+'/messages/'+quote.id,{token:inside,status:404});
  await req('DELETE','/clubs/'+club.id+'/messages/'+quote.id,{token:owner});
  assert.equal((await req('GET','/clubs/'+club.id+'/messages',{token:inside})).length,1);
  await reader.cancel();
  await req('GET','/events',{status:401});
  await req('POST','/devices',{token:inside,body:{token:'test-device'}});


  const meeting={title:'Bulvar görüşü',venue:'Dənizkənarı bulvar',location:{lat:40.37,lng:49.85},scheduled:Date.now()+3600000};
  await req('POST','/clubs/'+club.id+'/meetings',{token:inside,body:meeting,status:403});
  await req('POST','/clubs/'+club.id+'/meetings',{token:owner,body:meeting});
  assert.equal((await req('GET','/notifications',{token:inside})).length,1);
  assert.equal((await req('GET','/notifications',{token:outside})).length,0);
  await req('POST','/notifications/read',{token:inside});
  assert.equal((await req('GET','/notifications',{token:inside}))[0].read,1);

  const jpeg=Buffer.concat([Buffer.from([255,216,255,225]),Buffer.alloc(80,1)]);
  await req('POST','/media',{token:owner,type:'image/jpeg',body:Buffer.alloc(1000001),status:413});
  await req('POST','/media',{token:owner,type:'video/mp4',body:Buffer.alloc(20000001),status:413});
  await req('POST','/media',{token:owner,type:'image/jpeg',body:Buffer.alloc(25),status:422});
  const media=await req('POST','/media',{token:owner,type:'image/jpeg',body:jpeg});
  await req('GET','/media/'+media.id,{token:outside,status:404});
  await req('POST','/clubs/'+club.id+'/messages',{token:owner,body:{media:media.id}});
  await req('GET','/media/'+media.id,{token:outside,status:404});
  assert.deepEqual(await req('GET','/media/'+media.id,{token:inside,range:'bytes=0-15',status:206}),jpeg.subarray(0,16));
  const storyMedia=await req('POST','/media',{token:owner,type:'image/jpeg',body:jpeg});
  const story=await req('POST','/stories',{token:owner,body:{media:storyMedia.id,caption:'Axşam',area:'Ağ Şəhər'}});
  assert.equal((await req('GET','/stories',{token:outside}))[0].area,'Ağ Şəhər');
  await req('POST','/dm/'+admin.user.id,{token:inside,body:{body:'Mən də Ağ Şəhərdəyəm.',story:story.id}});
  const direct=await req('GET','/dm/'+member.user.id,{token:owner});
  assert.equal(direct[0].story,story.id);
  assert.equal((await req('GET','/dm',{token:owner}))[0].name,'Aysel Həsənova');
  assert.equal((await req('GET','/dm',{token:outside})).length,0);

  const item=await req('POST','/posts',{token:owner,body:{title:'Soyuq mühərrikdə titrəmə',body:'Səbəb nə ola bilər?',kind:'issue'}});
  const clubOnly=await req('POST','/posts',{token:owner,body:{title:'Üzvlərə xəbər',body:'Klub mesajı',kind:'club',club:club.id}});
  await req('GET','/posts/'+clubOnly.id,{token:outside,status:403});
  await req('POST','/posts/'+item.id+'/comments',{token:inside,body:{body:'Mühərrik dayağını yoxlat.'}});
  await req('POST','/posts/'+item.id+'/like',{token:inside});
  assert.equal((await req('GET','/posts/'+item.id,{token:inside})).liked,1);
  assert.equal((await req('GET','/posts/'+item.id+'/comments',{token:inside})).length,1);
  await req('PATCH','/me',{token:owner,body:{name:'Əli M.',bio:'Klub admini',car:'Elantra',city:'Bakı',avatar:storyMedia.id}});

  await req('POST','/listings',{token:owner,body:{kind:'part',title:'Sol fara',city:'Bakı',category:'İşıq sistemi',model:'Elantra',note:'İşlənmiş',price:14500}});
  await req('POST','/listings',{token:inside,body:{kind:'mechanic',title:'Avtoelektrik',city:'Xətai',category:'Elektrik',note:'Diaqnostika'}});
  assert.equal((await req('GET','/listings?kind=part&category='+encodeURIComponent('İşıq sistemi'),{token:inside})).length,1);
  assert.equal((await req('GET','/listings?kind=mechanic&q=X',{token:outside})).length,1);
  assert((await stat(join(data,'media',media.id))).isFile());

  server.close(); await once(server,'close');
  server=createApp(data); base=await start();
  assert.equal((await req('GET','/me',{token:owner})).bio,'Klub admini');
  assert.equal((await req('GET','/clubs/'+club.id+'/meetings',{token:inside}))[0].title,'Bulvar görüşü');
  await req('DELETE','/clubs/'+club.id+'/join',{token:inside});
  await req('GET','/media/'+media.id,{token:inside,status:404});
  assert.equal((await req('GET','/notifications',{token:inside})).length,0);
  await req('POST','/users/'+member.user.id+'/block',{token:owner});
  await req('POST','/dm/'+member.user.id,{token:owner,body:{body:'Test'},status:404});
  await req('DELETE','/stories/'+story.id,{token:owner});
  assert.equal((await req('GET','/stories',{token:outside})).length,0);
  await req('POST','/auth/logout',{token:owner,body:{}});
  await req('GET','/me',{token:owner,status:401});
});
