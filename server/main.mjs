import { createServer as listen } from 'node:http';
import { createHash, randomBytes, randomUUID, scrypt, timingSafeEqual } from 'node:crypto';
import { createReadStream, mkdirSync, readFileSync, renameSync, rmSync } from 'node:fs';
import { open } from 'node:fs/promises';
import { resolve, join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { promisify } from 'node:util';
import { DatabaseSync } from 'node:sqlite';
import { sendMeetingPush } from './push.mjs';

const day = 86_400_000;
const derive = promisify(scrypt);
const authHash = (value) => createHash('sha256').update(value).digest('hex');
class Failure extends Error {
  constructor(code, message) { super(message); this.code = code; }
}
function requireThat(test, code, message) {
  if (!test) throw new Failure(code, message);
}
function text(value, max, required = false) {
  const result = typeof value === 'string' ? value.trim().normalize('NFC') : '';
  requireThat(result.length <= max && (!required || result.length > 0),400,'Məlumatları düzgün doldur.');
  return result;
}
function coordinates(value) {
  const {lat,lng} = value ?? {};
  requireThat(typeof lat === 'number' && Math.abs(lat) <= 90 &&
    typeof lng === 'number' && Math.abs(lng) <= 180,400,'Xəritə nöqtəsi düzgün deyil.');
  return {lat,lng};
}
function limit(value, initial = 100) {
  const parsed = Number(value);
  return Number.isSafeInteger(parsed) && parsed > 0 ? Math.min(parsed,initial) : initial;
}
const formats = new Map([
  ['image/jpeg',1_000_000],['image/png',1_000_000],['image/webp',1_000_000],
  ['video/mp4',20_000_000],['video/quicktime',20_000_000],
  ['audio/mp4',10_000_000],['audio/aac',10_000_000],
]);
function matches(type, bytes) {
  if (type === 'image/jpeg') return bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255;
  if (type === 'image/png') return bytes.subarray(0,8).equals(Buffer.from([137,80,78,71,13,10,26,10]));
  if (type === 'image/webp') return bytes.toString('ascii',0,4) === 'RIFF' && bytes.toString('ascii',8,12) === 'WEBP';
  if (type === 'audio/aac') return bytes[0] === 255 && (bytes[1] & 246) === 240;
  return bytes.toString('ascii',4,8) === 'ftyp';
}
async function readJson(req) {
  const buffer = [];
  let size = 0;
  for await (const chunk of req.iterator({ destroyOnReturn:false })) {
    size += chunk.length;
    requireThat(size <= 64_000,413,'Sorğunun ölçüsü həddi keçir.');
    buffer.push(chunk);
  }
  if (!size) return {};
  try {
    const data = JSON.parse(Buffer.concat(buffer).toString('utf8'));
    if (data && typeof data === 'object' && !Array.isArray(data)) return data;
  } catch {}
  throw new Failure(400,'Sorğu məlumatı düzgün deyil.');
}
function output(res, status, data) {
  res.writeHead(status,{'content-type':'application/json; charset=utf-8','cache-control':'no-store','x-content-type-options':'nosniff'});
  res.end(JSON.stringify(data));
}

export function createApp(folder) {
  mkdirSync(folder,{recursive:true});
  const mediaFolder = join(folder,'media');
  mkdirSync(mediaFolder,{recursive:true});
  const db = new DatabaseSync(join(folder,'community.sqlite'));
  db.exec(readFileSync(new URL('./schema.sql',import.meta.url),'utf8'));
  if (!db.prepare('PRAGMA table_info(messages)').all().some(({name}) => name === 'reply')) {
    db.exec('ALTER TABLE messages ADD COLUMN reply INTEGER REFERENCES messages(id) ON DELETE SET NULL');
  }
  if (!db.prepare('PRAGMA table_info(devices)').all().some(({name}) => name === 'session')) {
    db.exec('ALTER TABLE devices ADD COLUMN session TEXT REFERENCES sessions(token) ON DELETE CASCADE');
  }
  const get = (sql,...bindings) => db.prepare(sql).get(...bindings);
  const all = (sql,...bindings) => db.prepare(sql).all(...bindings);
  const run = (sql,...bindings) => db.prepare(sql).run(...bindings);
  function transaction(work) {
    db.exec('BEGIN IMMEDIATE');
    try { const result = work(); db.exec('COMMIT'); return result; }
    catch (error) { db.exec('ROLLBACK'); throw error; }
  }

  const userColumns = 'u.id,u.name,u.bio,u.car,u.city,u.avatar';
  const user = (id) => get('SELECT '+userColumns+' FROM users u WHERE u.id=?',id);
  const member = (club,id) => get('SELECT role FROM members WHERE club=? AND user=?',club,id);
  const blocked = (a,b) => !!get('SELECT 1 FROM blocks WHERE (user=? AND blocked=?) OR (user=? AND blocked=?)',a,b,b,a);
  function requireMember(club,id) {
    const has = member(club,id);
    requireThat(has,403,'Klubun üzvü olmalısan.');
    return has;
  }
  function ownedMedia(value,id,kind) {
    if (!value) return null;
    const media = get('SELECT id,type FROM media WHERE id=? AND owner=?',text(value,42),id);
    requireThat(media && (!kind || media.type.startsWith(kind+'/')),422,'Fayl tapılmadı və ya uyğun deyil.');
    return media.id;
  }
  function post(id,viewer) {
    const data = get('SELECT * FROM posts WHERE id=?',id);
    requireThat(data && !blocked(data.author,viewer),404,'Paylaşım tapılmadı.');
    if (data.club) requireMember(data.club,viewer);
    return data;
  }
  function peer(id,viewer) {
    requireThat(id !== viewer && user(id) && !blocked(id,viewer),404,'İstifadəçi əlçatan deyil.');
  }

  const subscribers = new Map();
  function emit(id, event) {
    for (const client of subscribers.get(id) ?? []) {
      if (client.res.writableLength < 16_384) {
        client.res.write('data: '+JSON.stringify(event)+'\n\n');
      } else {
        client.res.destroy();
      }
    }
  }
  function chatEvent(id,club,recipient) {
    if (club) {
      for (const member of all('SELECT user FROM members WHERE club=?',club)) {
        if (!blocked(member.user,id)) emit(member.user,{kind:'chat',path:'/clubs/'+club+'/messages'});
      }
    } else {
      emit(id,{kind:'chat',path:'/dm/'+recipient});
      emit(recipient,{kind:'chat',path:'/dm/'+id});
    }
  }
  const routes = [];
  function route(method, pattern, callback, anonymous = false) {
    routes.push({method,pattern:new RegExp('^'+pattern.replaceAll(/:([a-z]+)/g,'(?<$1>[^/]+)')+'$'),callback,anonymous});
  }
  const visitors = new Map();
  function rateLimit(key, n, period) {
    const now = Date.now();
    const previous = visitors.get(key);
    const entry = previous?.until > now ? previous : {count:0,until:now+period};
    requireThat(++entry.count <= n,429,'Çox sayda sorğu göndərildi. Bir qədər gözlə.');
    visitors.set(key,entry);
  }
  function clean() {
    const now = Date.now();
    for (const [key,bucket] of visitors) if (bucket.until <= now) visitors.delete(key);
    run('DELETE FROM sessions WHERE expires<=?',now);
    run('DELETE FROM stories WHERE expires<=?',now);
    for (const row of all('SELECT id FROM media m WHERE created<? AND NOT EXISTS(SELECT 1 FROM users WHERE avatar=m.id) AND NOT EXISTS(SELECT 1 FROM posts WHERE media=m.id) AND NOT EXISTS(SELECT 1 FROM messages WHERE media=m.id) AND NOT EXISTS(SELECT 1 FROM stories WHERE media=m.id) AND NOT EXISTS(SELECT 1 FROM listings WHERE media=m.id)',now-day)) {
      run('DELETE FROM media WHERE id=?',row.id);
      rmSync(join(mediaFolder,row.id),{force:true});
    }
  }
  clean();
  const timer = setInterval(clean,60*60_000);
  timer.unref();

  async function authenticate(req, registration) {
    rateLimit('auth:'+req.socket.remoteAddress,30,5*60_000);
    const data = await readJson(req);
    const first = text(data.firstName,45,true);
    const last = text(data.lastName,45,true);
    const name = (first+' '+last).replace(/\s+/g,' ');
    const login = name.toLocaleLowerCase('az');
    const password = typeof data.password === 'string' ? data.password : '';
    requireThat(password.length >= 8 && password.length <= 128,400,'Şifrə ən azı 8 simvol olmalıdır.');
    const candidate = get('SELECT id,password FROM users WHERE login=?',login);
    let id;
    if (registration) {
      requireThat(!candidate,409,'Bu ad və soyadla hesab var.');
      const salt = randomBytes(16).toString('hex');
      const hash = (await derive(password,salt,64)).toString('hex');
      id = randomUUID();
      requireThat(run('INSERT OR IGNORE INTO users(id,login,name,password) VALUES(?,?,?,?)',id,login,name,salt+':'+hash).changes,409,'Bu ad və soyadla hesab var.');
    } else {
      const [salt,hash] = (candidate?.password ?? '0'.repeat(32)+':'+ '0'.repeat(128)).split(':');
      const key = await derive(password,salt,64);
      requireThat(timingSafeEqual(key,Buffer.from(hash,'hex')) && candidate,401,'Ad, soyad və ya şifrə yanlışdır.');
      id = candidate.id;
    }
    const token = randomBytes(32).toString('base64url');
    run('INSERT INTO sessions VALUES(?,?,?)',authHash(token),id,Date.now()+30*day);
    return {token,user:user(id)};
  }

  route('GET','/health',() => ({status:'ok'}),true);
  route('GET','/events',({id,token,res}) => {
    const clients = subscribers.get(id) ?? new Set();
    requireThat(clients.size < 6,429,'Canlı bağlantı həddi dolub.');
    const connection = {res,token};
    clients.add(connection);
    subscribers.set(id,clients);
    res.writeHead(200,{'content-type':'text/event-stream','cache-control':'no-store','x-accel-buffering':'no'});
    res.write(': active\n\n');
    const heartbeat = setInterval(() => res.write(': beat\n\n'),18000);
    const finish = setTimeout(() => res.end(),90000);
    heartbeat.unref(); finish.unref();
    res.on('close',() => {
      clearInterval(heartbeat); clearTimeout(finish);
      clients.delete(connection);
      if (!clients.size) subscribers.delete(id);
    });
  });
  route('POST','/auth/register',({req}) => authenticate(req,true),true);
  route('POST','/auth/login',({req}) => authenticate(req,false),true);
  route('POST','/auth/logout',async ({id,token,req}) => {
    const {device} = await readJson(req);
    if (typeof device === 'string') run('DELETE FROM devices WHERE user=? AND token=?',id,device);
    run('DELETE FROM sessions WHERE token=?',token);
    for (const client of subscribers.get(id) ?? []) if (client.token === token) client.res.end();
    return {};
  });
  route('GET','/me',({id}) => user(id));
  route('PATCH','/me',async ({id,req}) => {
    const data = await readJson(req);
    const old = user(id);
    const updatedAvatar = Object.hasOwn(data,'avatar') ? ownedMedia(data.avatar,id,'image') : old.avatar;
    run('UPDATE users SET name=?,bio=?,car=?,city=?,avatar=? WHERE id=?',text(data.name,80,true),text(data.bio,400),text(data.car,80),text(data.city,60),updatedAvatar,id);
    return user(id);
  });
  route('GET','/users/:user',({id,params}) => {
    if (params.user !== id) peer(params.user,id);
    return user(params.user);
  });
  route('POST','/users/:user/block',({id,params}) => {
    requireThat(user(params.user) && params.user !== id,404,'İstifadəçi tapılmadı.');
    run('INSERT OR IGNORE INTO blocks VALUES(?,?)',id,params.user);
    return {};
  });
  route('POST','/reports',async ({id,req}) => {
    rateLimit('report:'+id,20,day);
    const data = await readJson(req);
    const kind = text(data.kind,24,true);
    requireThat(['post','story','message','listing','user'].includes(kind),400,'Şikayət növü uyğun deyil.');
    run('INSERT INTO reports(user,kind,target,reason,created) VALUES(?,?,?,?,?)',id,kind,text(data.target,64,true),text(data.reason,500,true),Date.now());
    return {};
  });

  route('GET','/clubs',({id,url}) => {
    const query = '%'+text(url.searchParams.get('q'),80)+'%';
    return all('SELECT c.*,m.role,(SELECT count(*) FROM members mm WHERE mm.club=c.id) AS members FROM clubs c LEFT JOIN members m ON c.id=m.club AND m.user=? WHERE (c.name LIKE ? OR c.model LIKE ? OR c.city LIKE ?) ORDER BY m.role IS NULL,c.created DESC LIMIT 150',id,query,query,query);
  });
  route('POST','/clubs',async ({id,req}) => {
    const data = await readJson(req);
    rateLimit('clubs:'+id,15,day);
    const club = randomUUID();
    transaction(() => {
      run('INSERT INTO clubs VALUES(?,?,?,?,?,?,?)',club,text(data.name,85,true),text(data.model,80,true),text(data.city,60),text(data.description,500),id,Date.now());
      run("INSERT INTO members VALUES(?,?,'admin')",club,id);
    });
    return get("SELECT *,'admin' AS role,1 AS members FROM clubs WHERE id=?",club);
  });
  route('GET','/clubs/:club/members',({id,params}) => {
    requireMember(params.club,id);
    return all('SELECT '+userColumns+',m.role FROM members m JOIN users u ON u.id=m.user WHERE m.club=? ORDER BY m.role,u.name LIMIT 250',params.club)
      .filter((person) => !blocked(person.id,id));
  });
  route('POST','/clubs/:club/join',({id,params}) => {
    requireThat(get('SELECT 1 FROM clubs WHERE id=?',params.club),404,'Klub tapılmadı.');
    run("INSERT OR IGNORE INTO members VALUES(?,?,'member')",params.club,id);
    return {};
  });
  route('DELETE','/clubs/:club/join',({id,params}) => {
    requireThat(requireMember(params.club,id).role !== 'admin',409,'Klubun yaradıcısı qrupdan çıxa bilməz.');
    transaction(() => {
      run('DELETE FROM members WHERE club=? AND user=?',params.club,id);
      run('DELETE FROM notifications WHERE club=? AND user=?',params.club,id);
    });
    return {};
  });

  const postFields = 'p.*,u.name AS authorName,u.avatar,u.car,c.name AS clubName,(SELECT count(*) FROM comments v WHERE v.post=p.id) AS replies,(SELECT count(*) FROM likes v WHERE v.post=p.id) AS likes,EXISTS(SELECT 1 FROM likes v WHERE v.post=p.id AND v.user=?) AS liked';
  route('GET','/posts',({id,url}) => {
    const clause = [];
    const values = [];
    for (const [field,column] of [['kind','kind'],['club','club'],['author','author']]) {
      const value = url.searchParams.get(field);
      if (value) { clause.push('p.'+column+'=?'); values.push(text(value,60)); }
    }
    return all('SELECT '+postFields+' FROM posts p JOIN users u ON u.id=p.author LEFT JOIN clubs c ON c.id=p.club WHERE (p.club IS NULL OR EXISTS(SELECT 1 FROM members WHERE club=p.club AND user=?)) AND NOT EXISTS(SELECT 1 FROM blocks WHERE (user=? AND blocked=p.author) OR (user=p.author AND blocked=?))'+(clause.length?' AND '+clause.join(' AND '):'')+' ORDER BY p.id DESC LIMIT ?',id,id,id,id,...values,limit(url.searchParams.get('limit')));
  });
  route('POST','/posts',async ({id,req}) => {
    const data = await readJson(req);
    const kind = text(data.kind,20,true);
    requireThat(['issue','general','club'].includes(kind),400,'Paylaşım növünü seç.');
    const club = kind === 'club' ? text(data.club,42,true) : null;
    if (club) requireMember(club,id);
    const result = run('INSERT INTO posts(author,title,body,kind,club,media,created) VALUES(?,?,?,?,?,?,?)',id,text(data.title,125,true),text(data.body,5000,true),kind,club,ownedMedia(data.media,id,'image'),Date.now());
    return {id:Number(result.lastInsertRowid)};
  });
  route('GET','/posts/:post',({id,params}) => {
    post(params.post,id);
    return get('SELECT '+postFields+' FROM posts p JOIN users u ON u.id=p.author LEFT JOIN clubs c ON c.id=p.club WHERE p.id=?',id,params.post);
  });
  route('DELETE','/posts/:post',({id,params}) => {
    const entry = post(params.post,id);
    requireThat(entry.author === id || (entry.club && member(entry.club,id)?.role === 'admin'),403,'Paylaşımı silmək icazən yoxdur.');
    run('DELETE FROM posts WHERE id=?',params.post);
    return {};
  });
  route('POST','/posts/:post/like',({id,params}) => {
    post(params.post,id);
    transaction(() => {
      if (!run('DELETE FROM likes WHERE post=? AND user=?',params.post,id).changes) run('INSERT INTO likes VALUES(?,?)',params.post,id);
    });
    return {};
  });
  route('GET','/posts/:post/comments',({id,params}) => {
    post(params.post,id);
    return all('SELECT c.*,u.name AS authorName,u.avatar FROM comments c JOIN users u ON u.id=c.author WHERE c.post=? AND NOT EXISTS(SELECT 1 FROM blocks WHERE (user=? AND blocked=c.author) OR (user=c.author AND blocked=?)) ORDER BY c.id ASC LIMIT 250',params.post,id,id);
  });
  route('POST','/posts/:post/comments',async ({id,params,req}) => {
    post(params.post,id);
    const data = await readJson(req);
    run('INSERT INTO comments(post,author,body,created) VALUES(?,?,?,?)',params.post,id,text(data.body,1300,true),Date.now());
    return {};
  });

  route('GET','/stories',({id}) => all('SELECT s.*,m.type,u.name AS authorName,u.avatar FROM stories s JOIN users u ON u.id=s.author JOIN media m	ON m.id=s.media WHERE s.expires>? AND NOT EXISTS(SELECT 1 FROM blocks WHERE (user=? AND blocked=s.author) OR (user=s.author AND blocked=?)) ORDER BY s.id IS NULL,s.created DESC LIMIT 100',Date.now(),id,id));
  route('POST','/stories',async ({id,req}) => {
    const data = await readJson(req);
    const media = ownedMedia(data.media,id);
    requireThat(media && !get('SELECT type FROM media WHERE id=?',media).type.startsWith('audio/'),422,'Hekayə üçün foto və ya video seç.');
    const story = randomUUID();
    const now = Date.now();
    run('INSERT INTO stories VALUES(?,?,?,?,?,?,?)',story,id,text(data.caption,300),text(data.area,80),media,now,now+day);
    return {id:story};
  });
  route('DELETE','/stories/:story',({id,params}) => {
    run('DELETE FROM stories WHERE id=? AND author=?',params.story,id);
    return {};
  });

  function messages(where, args, viewer, url) {
    const raw = Number(url.searchParams.get('before'));
    const before = Number.isSafeInteger(raw) && raw > 0 ? raw : Number.MAX_SAFE_INTEGER;
    return all('SELECT m.*,u.name AS authorName,u.avatar,f.type, r.body AS replyBody, ru.name AS replyName FROM messages m JOIN users u ON u.id=m.author LEFT JOIN media f ON f.id=m.media LEFT JOIN messages r ON r.id=m.reply AND NOT EXISTS(SELECT 1 FROM blocks WHERE (user=? AND blocked=r.author) OR (user=r.author AND blocked=?)) LEFT JOIN users ru ON ru.id=r.author WHERE '+where+' AND m.id<? AND NOT EXISTS(SELECT 1 FROM blocks WHERE (user=? AND blocked=m.author) OR (user=m.author AND blocked=?)) ORDER BY m.id DESC LIMIT 70',viewer,viewer,...args,before,viewer,viewer).reverse();
  }
  async function send(req,id,club,recipient) {
    const data = await readJson(req);
    if (club) requireMember(club,id);
    else peer(recipient,id);
    const body = text(data.body,3500);
    const media = ownedMedia(data.media,id);
    const spot = data.location ? coordinates(data.location) : null;
    const story = data.story ? text(data.story,42,true) : null;
    requireThat(body || media || spot,400,'Mesaj boşdur.');
    if (story) requireThat(recipient && get('SELECT 1 FROM stories WHERE id=? AND author=? AND expires>?',story,recipient,Date.now()),404,'Hekayənin vaxtı bitib.');
    const quote = data.reply ?? null;
    if (quote !== null) {
      const entry = Number.isSafeInteger(quote) ? get('SELECT * FROM messages WHERE id=?',quote) : null;
      requireThat(entry && !blocked(id,entry.author) && (club ? entry.club===club : !entry.club && ((entry.author===id && entry.recipient===recipient) || (entry.author===recipient && entry.recipient===id))),404,'Cavab verilən mesaj tapılmadı.');
    }
    const result = run('INSERT INTO messages(author,club,recipient,body,media,lat,lng,story,reply,created) VALUES(?,?,?,?,?,?,?,?,?,?)',id,club,recipient,body,media,spot?.lat??null,spot?.lng??null,story,quote,Date.now());
    chatEvent(id,club,recipient);
    return {id:Number(result.lastInsertRowid)};
  }
  route('GET','/clubs/:club/messages',({id,params,url}) => {
    requireMember(params.club,id);
    return messages('m.club=?',[params.club],id,url);
  });
  route('POST','/clubs/:club/messages',({id,params,req}) => {
    requireMember(params.club,id);
    return send(req,id,params.club,null);
  });
  route('DELETE','/clubs/:club/messages/:message',({id,params}) => {
    const membership = requireMember(params.club,id);
    const row = get('SELECT author FROM messages WHERE id=? AND club=?',params.message,params.club);
    requireThat(row && (row.author===id || membership.role==='admin'),404,'Mesaj tapılmadı.');
    run('DELETE FROM messages WHERE id=?',params.message);
    chatEvent(row.author,params.club,null);
    return {};
  });
  route('GET','/dm',({id}) => all('SELECT '+userColumns+',MAX(m.created) AS updated FROM messages m JOIN users u ON u.id=CASE WHEN m.author=? THEN m.recipient ELSE m.author END WHERE m.club IS NULL AND (m.author=? OR m.recipient=?) AND NOT EXISTS(SELECT 1 FROM blocks WHERE (user=? AND blocked=u.id) OR (user=u.id AND blocked=?)) GROUP BY u.id ORDER BY updated DESC LIMIT 150',id,id,id,id,id));
  route('GET','/dm/:user',({id,params,url}) => {
    peer(params.user,id);
    return messages('m.club IS NULL AND ((m.author=? AND m.recipient=?) OR (m.author=? AND m.recipient=?))',[id,params.user,params.user,id],id,url);
  });
  route('POST','/dm/:user',({id,params,req}) => {
    peer(params.user,id);
    return send(req,id,null,params.user);
  });

  route('DELETE','/dm/:user/:message',({id,params}) => {
    peer(params.user,id);
    requireThat(run('DELETE FROM messages WHERE id=? AND club IS NULL AND author=? AND recipient=?',params.message,id,params.user).changes,404,'Mesaj tapılmadı.');
    chatEvent(id,null,params.user);
    return {};
  });
  route('GET','/clubs/:club/meetings',({id,params}) => {
    requireMember(params.club,id);
    return all('SELECT * FROM meetings WHERE club=? AND scheduled>? ORDER BY scheduled ASC LIMIT 50',params.club,Date.now()-30*day);
  });
  route('POST','/clubs/:club/meetings',async ({id,params,req}) => {
    requireThat(requireMember(params.club,id).role === 'admin',403,'Görüşü yalnız klub admini yarada bilər.');
    const data = await readJson(req);
    const {lat,lng} = coordinates(data.location);
    const when = data.scheduled;
    const now = Date.now();
    requireThat(Number.isSafeInteger(when) && when > now && when < now+366*day,400,'Görüş üçün gələcək tarix seç.');
    const title = text(data.title,100,true), venue = text(data.venue,150,true);
    const meeting = randomUUID();
    const club = get('SELECT name FROM clubs WHERE id=?',params.club);
    const message = title+' · '+new Intl.DateTimeFormat('az',{timeZone:'Asia/Baku',dateStyle:'medium',timeStyle:'short'}).format(when)+' · '+venue;
    transaction(() => {
      run('INSERT INTO meetings VALUES(?,?,?,?,?,?,?,?)',meeting,params.club,title,venue,lat,lng,when,now);
      run('INSERT INTO notifications(user,club,meeting,title,body,created) SELECT user,club,?,?,?,? FROM members WHERE club=?',meeting,club.name,message,now,params.club);
    });
    for (const receiver of all('SELECT user FROM members WHERE club=?',params.club)) {
      emit(receiver.user,{kind:'notification',club:params.club,meeting});
    }
    const devices = all('SELECT d.token FROM devices d JOIN members m ON m.user=d.user JOIN sessions s ON s.token=d.session AND s.user=d.user WHERE m.club=? AND s.expires>?',params.club,now);
    void sendMeetingPush(devices,club.name,message,{club:params.club,meeting},(token) => run('DELETE FROM devices WHERE token=?',token))
      .catch((error) => console.error(error.message));
    return {id:meeting};
  });
  route('GET','/notifications',({id}) => all('SELECT * FROM notifications WHERE user=? ORDER BY id DESC LIMIT 100',id));
  route('POST','/notifications/read',({id}) => {
    run('UPDATE notifications SET read=1 WHERE user=?',id);
    return {};
  });
  route('POST','/devices',async ({id,token,req}) => {
    const data = await readJson(req);
    run('INSERT INTO devices(token,user,updated,session) VALUES(?,?,?,?) ON CONFLICT(token) DO UPDATE SET user=excluded.user,updated=excluded.updated,session=excluded.session',text(data.token,4096,true),id,Date.now(),token);
    return {};
  });

  route('GET','/listings',({id,url}) => {
    const kind = text(url.searchParams.get('kind'),20,true);
    const search = '%'+text(url.searchParams.get('q'),100)+'%';
    const category = text(url.searchParams.get('category'),60);
    return all('SELECT l.*,u.name AS authorName FROM listings l JOIN users u ON u.id=l.author WHERE l.kind=? AND (l.title LIKE ? OR l.model LIKE ? OR l.city LIKE ? OR l.note LIKE ?) AND (?=\x27\x27 OR l.category=?) AND NOT EXISTS(SELECT 1 FROM blocks WHERE (user=? AND blocked=l.author) OR (user=l.author AND blocked=?)) ORDER BY l.id DESC LIMIT 100',
      kind,search,search,search,search,category,category,id,id);
  });
  route('POST','/listings',async ({id,req}) => {
    const data = await readJson(req);
    const kind = text(data.kind,20,true);
    requireThat(['part','mechanic'].includes(kind),400,'Elanın növü düzgün deyil.');
    const price = kind === 'part' ? data.price : null;
    requireThat(price === null || Number.isSafeInteger(price) && price >= 0 && price <= 10_000_000,400,'Qiyməti düzgün yaz.');
    const row = run('INSERT INTO listings(author,kind,title,model,city,category,note,price,media,created) VALUES(?,?,?,?,?,?,?,?,?,?)',
      id,kind,text(data.title,110,true),text(data.model,80),text(data.city,75,true),text(data.category,60,true),text(data.note,1600,true),price,ownedMedia(data.media,id,'image'),Date.now());
    return {id:Number(row.lastInsertRowid)};
  });
  route('DELETE','/listings/:listing',({id,params}) => {
    requireThat(run('DELETE FROM listings WHERE id=? AND author=?',params.listing,id).changes,404,'Elan tapılmadı.');
    return {};
  });

  route('POST','/media',async ({id,req}) => {
    rateLimit('upload:'+id,80,60*60_000);
    const type = String(req.headers['content-type']??'').split(';')[0].toLowerCase();
    const max = formats.get(type);
    requireThat(max,415,'Bu fayl formatı dəstəklənmir.');
    const error = type.startsWith('image/') ? 'Şəkil 1 MB-dan böyükdür.' :
      type.startsWith('video/') ? 'Video 20 MB-dan böyükdür.' : 'Səsli mesaj 10 MB-dan böyükdür.';
    requireThat(Number(req.headers['content-length']??0) <= max,413,error);
    const media = randomUUID();
    const final = join(mediaFolder,media);
    const pending = final+'.tmp';
    const stream = await open(pending,'wx');
    let bytes = 0;
    let prefix = Buffer.alloc(0);
    try {
      for await (const chunk of req.iterator({destroyOnReturn:false})) {
        bytes += chunk.length;
        requireThat(bytes <= max,413,error);
        if (prefix.length < 16) prefix = Buffer.concat([prefix,chunk.subarray(0,16-prefix.length)]);
        await stream.writeFile(chunk);
      }
      requireThat(bytes > 16 && matches(type,prefix),422,'Fayl zədəlidir və ya seçilmiş formata uyğun deyil.');
      await stream.close();
      renameSync(pending,final);
      run('INSERT INTO media VALUES(?,?,?,?,?)',media,id,type,bytes,Date.now());
      return {id:media,type,bytes};
    } catch (error) {
      await stream.close().catch(() => {});
      rmSync(pending,{force:true});
      rmSync(final,{force:true});
      throw error;
    }
  });
  function canReadMedia(media,id) {
    if (media.owner === id) return true;
    if (blocked(media.owner,id)) return false;
    return get('SELECT 1 FROM users WHERE avatar=? UNION ALL SELECT 1 FROM posts p WHERE media=? AND (club IS NULL OR EXISTS(SELECT 1 FROM members v WHERE v.club=p.club AND v.user=?)) UNION ALL SELECT 1 FROM stories WHERE media=? AND expires>? UNION ALL SELECT 1 FROM messages m WHERE media=? AND (recipient=? OR EXISTS(SELECT 1 FROM members v WHERE v.club=m.club AND v.user=?)) UNION ALL SELECT 1 FROM listings WHERE media=? LIMIT 1',media.id,media.id,id,media.id,Date.now(),media.id,id,id,media.id);
  }
  route('GET','/media/:media',({id,params,req,res}) => {
    const media = get('SELECT * FROM media WHERE id=?',params.media);
    requireThat(media && canReadMedia(media,id),404,'Fayl tapılmadı.');
    const headers = {'content-type':media.type,'cache-control':'private, max-age=60','accept-ranges':'bytes','x-content-type-options':'nosniff'};
    const total = media.bytes;
    let start = 0,end = total-1;
    const range = req.headers.range;
    if (range) {
      const requested = /^bytes=(\d*)-(\d*)$/.exec(range);
      if (requested && (requested[1] || requested[2])) {
        if (requested[1]) { start = Number(requested[1]); end = requested[2] ? Math.min(Number(requested[2]),end) : end; }
        else start = Math.max(0,total-Number(requested[2]));
      }
      if (!requested || !(requested[1] || requested[2]) || start > end || start >= total) {
        res.writeHead(416,{...headers,'content-range':'bytes */'+total});res.end();return;
      }
      headers['content-range'] = 'bytes '+start+'-'+end+'/'+total;
    }
    res.writeHead(range?206:200,{...headers,'content-length':end-start+1});
    const data = createReadStream(join(mediaFolder,media.id),{start,end});
    data.on('error',() => res.destroy());
    res.on('close',() => data.destroy());
    data.pipe(res);
  });

  const server = listen({requestTimeout:45_000,headersTimeout:15_000},async (req,res) => {
    try {
      const url = new URL(req.url,'http://localhost');
      for (const route of routes) {
        if (req.method !== route.method) continue;
        const match = route.pattern.exec(url.pathname);
        if (!match) continue;
        let token,id;
        if (!route.anonymous) {
          const raw = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(req.headers.authorization??'')?.[1];
          requireThat(raw,401,'Hesabına daxil ol.');
          token = authHash(raw);
          id = get('SELECT user FROM sessions WHERE token=? AND expires>?',token,Date.now())?.user;
          requireThat(id,401,'Sessiya bitib. Yenidən daxil ol.');
          rateLimit('user:'+id,480,60_000);
        }
        const result = await route.callback({req,res,url,id,token,params:match.groups??{}});
        if (!res.headersSent) output(res,200,result??{});
        return;
      }
      throw new Failure(404,'Səhifə tapılmadı.');
    } catch (error) {
      if (res.headersSent) { res.destroy(); return; }
      if (!(error instanceof Failure)) console.error(error);
      output(res,error instanceof Failure?error.code:500,{error:error instanceof Failure?error.message:'Serverdə xəta baş verdi.'});
      req.resume();
    }
  });
  server.on('close',() => { clearInterval(timer); db.close(); });
  return server;
}

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  const host = process.env.HOST || '127.0.0.1';
  const port = Number(process.env.PORT ?? 8787);
  const app = createApp(resolve(process.env.DATA_DIR || './data'));
  app.listen(port,host,() => console.log('Avtoİcma API listening at http://'+host+':'+port));
  for (const signal of ['SIGINT','SIGTERM']) process.once(signal,() => {
    app.close();
    app.closeAllConnections();
  });
}
