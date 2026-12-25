// Autenticazione. Password con scrypt, token e segreti salvati solo come hash.
import { randomBytes, scryptSync, timingSafeEqual, createHash } from 'node:crypto';
import { GameError } from './economy.js';
import { code } from './social.js';

const SESSION_MS = 30 * 86400000;
const hash = (s) => createHash('sha256').update(s).digest('hex');
const N = 16384;

function hashPassword(pw) {
  const salt = randomBytes(16);
  return `scrypt$${N}$${salt.toString('base64')}$${scryptSync(pw, salt, 32, { N }).toString('base64')}`;
}
function checkPassword(pw, stored) {
  const [, n, salt, key] = (stored ?? hashDummy).split('$');
  const want = Buffer.from(key, 'base64');
  const got = scryptSync(pw, Buffer.from(salt, 'base64'), want.length, { N: Number(n) });
  return timingSafeEqual(want, got) && !!stored;
}
const hashDummy = hashPassword(randomBytes(12).toString('hex'));   // tempo costante anche se l'account non esiste

export function auth(db, eco, clock = Date.now) {
  const cleanName = (raw) => String(raw ?? '').normalize('NFC').replace(/[^\p{L}\p{N}_ -]/gu, '').trim().slice(0, 16);
  const okPassword = (pw) => { if (typeof pw !== 'string' || pw.length < 8 || pw.length > 128) throw new GameError('ERR_PASSWORD'); return pw; };

  function freeName(base) {
    let name = base || 'Cell';
    for (let i = 0; db.get('SELECT 1 FROM accounts WHERE username_key = ?', name.toLowerCase()); i++) name = `${(base || 'Cell').slice(0, 11)}-${code(i > 5 ? 6 : 4)}`;
    return name;
  }

  function session(account) {
    const token = randomBytes(32).toString('base64url');
    db.run('INSERT INTO sessions VALUES (?,?,?,?)', hash(token), account, clock(), clock() + SESSION_MS);
    return token;
  }

  function createAccount(name, { password = null } = {}) {
    const id = 'a_' + randomBytes(12).toString('hex');
    const username = password ? name : freeName(name);
    db.run('INSERT INTO accounts (id, username, username_key, friend_code, password_hash, guest, created_at) VALUES (?,?,?,?,?,?,?)', id, username, username.toLowerCase(), code(8), password && hashPassword(password), password ? 0 : 1, clock());
    eco.signupGrant(id);
    return id;
  }

  function identify(token) {
    if (typeof token !== 'string' || token.length < 20 || token.length > 100) return null;
    const row = db.get('SELECT account_id, expires_at FROM sessions WHERE token_hash = ?', hash(token));
    return row && row.expires_at > clock() ? row.account_id : null;
  }

  // Un segreto dispositivo corrisponde a un solo account: ripetere la chiamata non crea nuovi bonus.
  function guest(secret, name) {
    return db.tx(() => {
      if (secret !== undefined) {
        const row = typeof secret === 'string' && db.get("SELECT account_id FROM identities WHERE provider = 'device' AND subject = ?", hash(secret));
        if (!row) throw new GameError('ERR_GUEST_SECRET', 401);
        return { token: session(row.account_id), account: row.account_id };
      }
      const id = createAccount(cleanName(name));
      const fresh = randomBytes(24).toString('base64url');
      db.run('INSERT INTO identities VALUES (?,?,?,?)', 'device', hash(fresh), id, clock());
      return { token: session(id), secret: fresh, account: id, created: true };
    });
  }

  function newRecovery(id) {
    const recovery = `${code(5)}-${code(5)}-${code(5)}`;
    db.run("DELETE FROM identities WHERE provider = 'recovery' AND account_id = ?", id);
    db.run('INSERT INTO identities VALUES (?,?,?,?)', 'recovery', hash(id + recovery), id, clock());
    return recovery;
  }

  // Con un ospite autenticato, la registrazione converte lo stesso account: nulla viene perso né duplicato.
  function register(username, password, guestId) {
    const name = cleanName(username);
    if (name.length < 3) throw new GameError('ERR_USERNAME');
    okPassword(password);
    return db.tx(() => {
      const taken = db.get('SELECT id FROM accounts WHERE username_key = ?', name.toLowerCase());
      if (taken && taken.id !== guestId) throw new GameError('ERR_USERNAME_TAKEN', 409);
      let id = guestId;
      if (id) {
        if (!db.get('SELECT guest FROM accounts WHERE id = ?', id).guest) throw new GameError('ERR_ALREADY_REGISTERED', 409);
        db.run('UPDATE accounts SET username = ?, username_key = ?, password_hash = ?, guest = 0 WHERE id = ?', name, name.toLowerCase(), hashPassword(password), id);
      } else id = createAccount(name, { password });
      return { token: session(id), account: id, recovery: newRecovery(id) };
    });
  }

  function login(username, password) {
    const row = db.get('SELECT id, password_hash FROM accounts WHERE username_key = ?', cleanName(username).toLowerCase());
    if (!checkPassword(String(password ?? ''), row?.password_hash)) throw new GameError('ERR_LOGIN', 401);
    return { token: session(row.id), account: row.id };
  }

  function recover(username, recovery, password) {
    okPassword(password);
    return db.tx(() => {
      const row = db.get('SELECT id FROM accounts WHERE username_key = ?', cleanName(username).toLowerCase());
      const ok = row && db.get("SELECT 1 FROM identities WHERE provider = 'recovery' AND subject = ?", hash(row.id + String(recovery ?? '').trim().toUpperCase()));
      if (!ok) throw new GameError('ERR_RECOVERY', 401);
      db.run('UPDATE accounts SET password_hash = ? WHERE id = ?', hashPassword(password), row.id);
      db.run('DELETE FROM sessions WHERE account_id = ?', row.id);
      return { token: session(row.id), account: row.id, recovery: newRecovery(row.id) };
    });
  }

  const logout = (token) => db.run('DELETE FROM sessions WHERE token_hash = ?', hash(token));
  const sweep = () => db.run('DELETE FROM sessions WHERE expires_at < ?', clock());
  function rename(id, raw) {
    const name = cleanName(raw);
    if (name.length < 3) throw new GameError('ERR_USERNAME');
    const taken = db.get('SELECT id FROM accounts WHERE username_key = ?', name.toLowerCase());
    if (taken && taken.id !== id) throw new GameError('ERR_USERNAME_TAKEN', 409);
    db.run('UPDATE accounts SET username = ?, username_key = ? WHERE id = ?', name, name.toLowerCase(), id);
  }
  return { guest, register, login, recover, logout, identify, sweep, rename };
}
