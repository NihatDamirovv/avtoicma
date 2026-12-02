import { createSign } from 'node:crypto';
import { readFileSync } from 'node:fs';

const filename = process.env.FCM_SERVICE_ACCOUNT_FILE;
const service = filename ? JSON.parse(readFileSync(filename, 'utf8')) : null;
let access;
let expires = 0;
let refresh;

const base64url = (object) => Buffer.from(JSON.stringify(object)).toString('base64url');

async function credentials() {
  if (access && expires > Date.now() + 60_000) return access;
  if (!refresh) refresh = (async () => {
    const now = Math.floor(Date.now() / 1000);
    const audience = 'https://oauth2.googleapis.com/token';
    const body = base64url({ alg:'RS256', typ:'JWT' }) + '.' + base64url({
      iss:service.client_email, scope:'https://www.googleapis.com/auth/firebase.messaging',
      aud:audience, iat:now, exp:now + 3600,
    });
    const signature = createSign('RSA-SHA256').update(body).sign(service.private_key,'base64url');
    const response = await fetch(audience, {
      method:'POST', body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion:body+'.'+signature}),
      signal:AbortSignal.timeout(8000),
    });
    if (!response.ok) throw new Error('Firebase authentication failed: ' + response.status);
    const result = await response.json();
    access = result.access_token;
    expires = Date.now() + result.expires_in * 1000;
    return access;
  })().finally(() => { refresh = null; });
  return refresh;
}

export async function sendMeetingPush(tokens, title, body, data, removeToken) {
  if (!service || !tokens.length) return;
  const authorization = 'Bearer ' + await credentials();
  const url = 'https://fcm.googleapis.com/v1/projects/' + encodeURIComponent(service.project_id) + '/messages:send';
  for (let index = 0; index < tokens.length; index += 12) {
    const results = await Promise.allSettled(tokens.slice(index,index+12).map(async ({token}) => {
      const result = await fetch(url, {
        method:'POST', headers:{authorization,'content-type':'application/json'},
        signal:AbortSignal.timeout(8000),
        body:JSON.stringify({message:{token,notification:{title,body},data,
          android:{priority:'high'},apns:{headers:{'apns-priority':'10'},payload:{aps:{sound:'default'}}}}}),
      });
      if (result.ok) return;
      const error = await result.json().catch(() => ({}));
      if (error.error?.details?.some((detail) => detail.errorCode === 'UNREGISTERED')) {
        removeToken(token);
        return;
      }
      throw new Error('Firebase delivery failed: ' + result.status);
    }));
    for (const result of results) if (result.status === 'rejected') console.error(result.reason.message);
  }
}
