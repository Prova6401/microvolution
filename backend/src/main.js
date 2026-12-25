import { randomBytes } from 'node:crypto';
import { createApp } from './app.js';

const env = process.env;
const production = env.NODE_ENV === 'production';
let serverSecret = env.MV_SERVER_SECRET;
if (!serverSecret) {
  if (production) { console.error('MV_SERVER_SECRET obbligatorio in produzione'); process.exit(1); }
  serverSecret = randomBytes(16).toString('hex');
  console.log('ATTENZIONE: MV_SERVER_SECRET non impostato, nessun game server potrà registrarsi');
}
const log = (...a) => console.log(new Date().toISOString(), '[backend]', ...a);
const app = createApp({ db: env.MV_DB ?? 'data/microvolution.db', serverSecret, corsOrigin: env.MV_CORS_ORIGIN, trustProxy: env.MV_TRUST_PROXY === '1', signupPerHour: Number(env.MV_SIGNUPS_PER_HOUR ?? 10), log });
const port = Number(env.MV_API_PORT ?? 24570);
app.server.listen(port, env.MV_API_HOST ?? '127.0.0.1', () => log(`pronto su ${env.MV_API_HOST ?? '127.0.0.1'}:${port}`));
let closing = false;
const stop = async () => { if (closing) return; closing = true; log('arresto controllato'); await app.close(); process.exit(0); };
process.on('SIGINT', stop);
process.on('SIGTERM', stop);
