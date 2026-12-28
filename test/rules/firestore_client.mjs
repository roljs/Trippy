// Requests to the local Firestore emulator, and documents as the app writes them.
// The `demo-` project id keeps the emulator away from any real project.
import assert from 'node:assert/strict';

export const host = process.env.FIRESTORE_EMULATOR_HOST;
assert.ok(host, 'Run this through `firebase emulators:exec`.');
export const project = 'demo-trippy';
export const root = `projects/${project}/databases/(default)/documents`;
export const api = `http://${host}/v1/${root}`;
export const now = '2026-12-19T12:00:00.000';

// --- Minimal REST client ---

export const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
export const token = (uid) =>
  `${b64({ alg: 'none', typ: 'JWT' })}.${b64({
    iss: `https://securetoken.google.com/${project}`, aud: project, sub: uid,
    user_id: uid, iat: 1, exp: 4102444800,
    firebase: { sign_in_provider: 'password', identities: {} },
  })}.`;

export function enc(v) {
  if (v === null) return { nullValue: null };
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(enc) } };
  switch (typeof v) {
    case 'string': return { stringValue: v };
    case 'boolean': return { booleanValue: v };
    case 'number': return { integerValue: String(v) };
    default: return { mapValue: { fields: fields(v) } };
  }
}
export const fields = (o) =>
  Object.fromEntries(Object.entries(o).map(([k, v]) => [k, enc(v)]));
export function dec(v) {
  if ('arrayValue' in v) return (v.arrayValue.values ?? []).map(dec);
  if ('mapValue' in v) return decFields(v.mapValue.fields);
  if ('integerValue' in v) return Number(v.integerValue);
  return Object.values(v)[0];
}
export const decFields = (f = {}) =>
  Object.fromEntries(Object.entries(f).map(([k, v]) => [k, dec(v)]));
export const q = (k) => `\`${k}\``;
/** Field paths a `set(merge: true)` writes: the leaves of nested maps. */
export const leaves = (o, p = '') => Object.entries(o).flatMap(([k, v]) =>
  v && typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length
    ? leaves(v, `${p}${q(k)}.`) : [`${p}${q(k)}`]);

export const name = (path) => `${root}/${path}`;
export const set = (path, data) => ({ update: { name: name(path), fields: fields(data) } });
export const merge = (path, data) =>
  ({ ...set(path, data), updateMask: { fieldPaths: leaves(data) } });
/** `paths` maps field paths (arrays) to values; undefined deletes the field. */
export function update(path, paths) {
  const data = {};
  const mask = [];
  for (const [keys, value] of paths) {
    mask.push(keys.map(q).join('.'));
    if (value === undefined) continue;
    let at = data;
    for (const k of keys.slice(0, -1)) at = at[k] ??= {};
    at[keys.at(-1)] = value;
  }
  return { ...set(path, data), updateMask: { fieldPaths: mask }, currentDocument: { exists: true } };
}
export const patch = (path, o) => update(path, Object.entries(o).map(([k, v]) => [[k], v]));
export const del = (path) => ({ delete: name(path) });

export async function call(uid, url, init = {}) {
  const headers = { 'content-type': 'application/json' };
  if (uid) headers.authorization = `Bearer ${uid === 'ADMIN' ? 'owner' : token(uid)}`;
  const res = await fetch(url, { ...init, headers });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, text };
}
export const commit = (uid, ...writes) =>
  call(uid, `${api}:commit`, { method: 'POST', body: JSON.stringify({ writes }) });
export const get = (uid, path) => call(uid, `${api}/${path}`);
export const query = (uid, path, filter, limit) => {
  const at = path.split('/');
  const collectionId = at.pop();
  return call(uid, `${api}${at.length ? `/${at.join('/')}` : ''}:runQuery`, {
    method: 'POST',
    body: JSON.stringify({ structuredQuery: {
      from: [{ collectionId }],
      ...(filter && { where: { fieldFilter: {
        field: { fieldPath: filter[0] }, op: filter[1], value: enc(filter[2]) } } }),
      ...(limit && { limit }),
    } }),
  });
};
export const where = {
  mine: (uid) => ['memberUserIds', 'ARRAY_CONTAINS', uid],
  owned: (tripId) => ['ownerTripId', 'EQUAL', tripId],
};

export async function ok(promise) {
  const r = await promise;
  assert.equal(r.status, 200, r.text.slice(0, 600));
  return r.body;
}
/** Only a permission error counts: a malformed request must not look safe. */
export async function denied(promise) {
  const r = await promise;
  assert.equal(r.status, 403, `expected a denial, got ${r.status}: ${r.text.slice(0, 300)}`);
}
export const admin = (...writes) => ok(commit('ADMIN', ...writes));
export async function read(path) {
  const r = await get('ADMIN', path);
  return r.status === 404 ? null : decFields(r.body.fields);
}

// --- Documents, shaped like the Dart models' toMap() ---

export const trip = (id, ownerId, others = {}) => ({
  id, title: `Trip ${id}`, destination: 'Lisbon',
  startDate: '2027-05-02T00:00:00.000', endDate: '2027-05-08T00:00:00.000',
  ownerId, inviteCode: `TRP-${id}`, defaultInviteRole: 'editor',
  members: { [ownerId]: 'owner', ...others },
  memberIds: [ownerId, ...Object.keys(others)],
  dayLocations: {}, links: [], attachments: [], createdAt: now, updatedAt: now,
});
export const linkFields = (groupId, members) => ({
  groupId, groupPartyName: 'Party', groupPartyColor: '#2563EB',
  groupDefaultVisibility: 'shared', groupMemberUserIds: members,
});
export const party = (t) => ({
  tripId: t.id, displayName: `Party ${t.id}`, colorHex: '#2563EB',
  memberIds: t.memberIds, defaultVisibility: 'shared', joinedAt: now,
});
export function groupDoc(ownerUserId, trips = [], extra = {}) {
  return {
    id: 'g', title: 'Lisbon 2027', destination: 'Lisbon',
    startDate: '2027-05-01T00:00:00.000', endDate: '2027-05-10T00:00:00.000',
    inviteCode: 'GRP-G001', createdByUserId: ownerUserId, ownerUserId, status: 'active',
    memberUserIds: [...new Set([ownerUserId, ...trips.flatMap((t) => t.memberIds)])],
    partyTrips: Object.fromEntries(trips.map((t) => [t.id, party(t)])),
    createdAt: now, updatedAt: now, ...extra,
  };
}
export const invite = (g) => ({
  inviteCode: g.inviteCode, groupId: g.id, title: g.title, destination: g.destination,
  startDate: g.startDate, endDate: g.endDate, hostPartyName: 'Host',
  partyCount: Object.keys(g.partyTrips).length, updatedAt: now, status: 'active',
});
export const stay = (id, tripId, extra = {}) => ({
  id, tripId, type: 'rental', name: 'Alfama House',
  checkInDate: '2027-05-02T00:00:00.000', checkOutDate: '2027-05-05T00:00:00.000',
  links: [], attachments: [], linkedActivityIds: [], isVisibleToGroup: true, ...extra,
});
export const activity = (id, tripId, extra = {}) => ({
  id, tripId, date: '2027-05-03T00:00:00.000', startTime: '10:00', title: 'Tram 28',
  category: 'attraction', bookingStatus: 'planned', isCompleted: false,
  links: [], attachments: [], isVisibleToGroup: true, ...extra,
});
export const flight = (id, tripId, extra = {}) => ({
  id, tripId, airline: 'TAP', flightNumber: 'TP1', departureAirport: 'JFK',
  arrivalAirport: 'LIS', departureTime: '2027-05-01T20:00:00.000',
  arrivalTime: '2027-05-02T08:00:00.000', isOvernight: true, isNightStay: false,
  isMainArrival: true, isMainDeparture: false, links: [], attachments: [],
  linkedActivityIds: [], isVisibleToGroup: true, ...extra,
});
export const items = { stays: stay, activities: activity, flights: flight };
export const itemType = { stays: 'stay', activities: 'activity', flights: 'flight' };
export const asGroupItem = (tripId) => ({
  groupId: 'g', ownerTripId: tripId, ownerPartyName: 'Party', promotedAt: now,
});
export const details = (kind, itemId, tripId, shared = false) => ({
  partyTripId: tripId, partyDisplayName: 'Party', groupId: 'g',
  itemType: itemType[kind], itemId, isSharedWithGroup: shared, seat: '1A',
  links: [], attachments: [], updatedAt: now,
});
