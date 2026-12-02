import { DatabaseSync } from 'node:sqlite';
import { resolve } from 'node:path';

const database = new DatabaseSync(resolve(process.env.DATA_DIR || './data','community.sqlite'),{readOnly:true});
const entries = database.prepare(
  'SELECT r.id,r.kind,r.target,r.reason,r.created,u.name AS author FROM reports r JOIN users u ON u.id=r.user ORDER BY r.id DESC LIMIT 200'
).all();
console.table(entries.map(({created,...report})=>({...report,created:new Date(created).toISOString()})));
database.close();
