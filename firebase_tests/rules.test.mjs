import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, getDoc, getDocs, deleteDoc, serverTimestamp, writeBatch, Timestamp, deleteField,
  collection, collectionGroup, query, where, orderBy } from 'firebase/firestore';
import { ref, uploadBytes } from 'firebase/storage';
import fs from 'fs';
// Paths are resolved from the repo root (run from there).
const root = process.argv[2] ?? new URL('..', import.meta.url).pathname;
const env = await initializeTestEnvironment({
  projectId: 'demo-bloodconnect',
  firestore: { rules: fs.readFileSync(root + '/firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
  storage: { rules: fs.readFileSync(root + '/storage.rules', 'utf8'), host: '127.0.0.1', port: 9199 },
});
let pass = 0, fail = 0;
async function t(name, p) { try { await p; pass++; console.log('ok  ', name); } catch (e) { fail++; console.log('FAIL', name, e.message.split('\n')[0]); } }
const newUser = (uid, extra = {}) => ({ uid, email: uid + '@x.com', name: 'N', bloodGroup: 'O+', role: 'user', isDonor: true, isReceiver: false,
  isAvailable: true, shareLocation: false, approxLat: null, approxLng: null, city: null, profileImageUrl: null, lastDonationDate: null,
  totalDonations: 0, rewardPoints: 0, accountStatus: 'active', verificationStatus: 'unverified', notificationPrefs: { a: true },
  createdAt: serverTimestamp(), lastLoginAt: serverTimestamp(), ...extra });
const alice = env.authenticatedContext('alice', { phone_number: '+923001234567' }).firestore();
const bob = env.authenticatedContext('bob').firestore();
const admin = env.authenticatedContext('admin').firestore();
const anon = env.unauthenticatedContext().firestore();

await t('user create ok', assertSucceeds(setDoc(doc(alice, 'users/alice'), newUser('alice'))));
await t('user create admin role denied', assertFails(setDoc(doc(bob, 'users/bob'), newUser('bob', { role: 'admin' }))));
await t('user create points denied', assertFails(setDoc(doc(bob, 'users/bob'), newUser('bob', { rewardPoints: 10 }))));
await t('user create phone field denied', assertFails(setDoc(doc(bob, 'users/bob'), newUser('bob', { phoneNumber: '1' }))));
await t('user create other uid denied', assertFails(setDoc(doc(bob, 'users/carol'), newUser('carol'))));
await t('bob create ok', assertSucceeds(setDoc(doc(bob, 'users/bob'), newUser('bob'))));
await env.withSecurityRulesDisabled(async (c) => { await setDoc(doc(c.firestore(), 'users/admin'), { ...newUser('admin'), role: 'admin', createdAt: Timestamp.now(), lastLoginAt: Timestamp.now() });
  await setDoc(doc(c.firestore(), 'users/legacy'), { name: 'L', email: 'l', role: 'donor', phoneNumber: '0300', rewardPoints: 0 }); });
await t('user update name ok', assertSucceeds(updateDoc(doc(alice, 'users/alice'), { name: 'A2', approxLat: 31.52, lastLoginAt: serverTimestamp() })));
await t('user update role denied', assertFails(updateDoc(doc(alice, 'users/alice'), { role: 'admin' })));
await t('user update points denied', assertFails(updateDoc(doc(alice, 'users/alice'), { rewardPoints: 999 })));
await t('user update lastDonationDate denied', assertFails(updateDoc(doc(alice, 'users/alice'), { lastDonationDate: Timestamp.now() })));
await t('user update others denied', assertFails(updateDoc(doc(bob, 'users/alice'), { name: 'x' })));
await t('user update bad group denied', assertFails(updateDoc(doc(alice, 'users/alice'), { bloodGroup: 'Z' })));
const legacyCtx = env.authenticatedContext('legacy').firestore();
await t('legacy update name ok', assertSucceeds(updateDoc(doc(legacyCtx, 'users/legacy'), { name: 'L2' })));
await t('legacy remove phone ok', assertSucceeds(updateDoc(doc(legacyCtx, 'users/legacy'), { phoneNumber: deleteField() })));
await t('users read signed in ok', assertSucceeds(getDoc(doc(bob, 'users/alice'))));
await t('users read anon denied', assertFails(getDoc(doc(anon, 'users/alice'))));

await t('contact create ok', assertSucceeds(setDoc(doc(alice, 'users/alice/private/contact'), { phone: '+923001234567', cnic: '3520212345671', phoneVerified: false })));
await t('contact bad phone denied', assertFails(setDoc(doc(bob, 'users/bob/private/contact'), { phone: '03001234567', phoneVerified: false })));
await t('contact verify with token ok', assertSucceeds(setDoc(doc(alice, 'users/alice/private/contact'), { phoneVerified: true }, { merge: true })));
await t('contact verify without token denied', assertFails(setDoc(doc(bob, 'users/bob/private/contact'), { phone: '+923001111111', phoneVerified: true })));
await t('contact read other denied', assertFails(getDoc(doc(bob, 'users/alice/private/contact'))));
await t('contact read admin ok', assertSucceeds(getDoc(doc(admin, 'users/alice/private/contact'))));

const future = Timestamp.fromMillis(Date.now() + 86400000);
const req = (extra = {}) => ({ requesterId: 'alice', requesterName: 'A', patientName: 'P', patientAge: 30, patientGender: 'Male', bloodGroup: 'A+',
  urgency: 'normal', unitsNeeded: 2, unitsFulfilled: 0, hospitalName: 'H', hospitalAddress: 'addr', hospitalLat: 31.5, hospitalLng: 74.3,
  requiredBy: future, status: 'pending', reviewStatus: 'not_required', isSos: false, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...extra });
// v4: requests are created only by the createBloodRequest callable (rate
// limited 20/hour; validation tested in functions integration tests).
{
  const b = writeBatch(alice); b.set(doc(alice, 'blood_requests/r1'), req()); b.set(doc(alice, 'blood_requests/r1/private/details'), { requesterId: 'alice', contactPhone: '+923001234567' });
  await t('client request + details batch denied (server-only create)', assertFails(b.commit()));
}
await t('client valid request create denied', assertFails(setDoc(doc(alice, 'blood_requests/r1'), req())));
await t('client details create denied', assertFails(setDoc(doc(alice, 'blood_requests/r9/private/details'), { requesterId: 'alice', contactPhone: '+923001234567' })));
// Seed what the callable would have written.
await env.withSecurityRulesDisabled(async (c) => { const f = c.firestore(); const ts = Timestamp.now();
  await setDoc(doc(f, 'blood_requests/r1'), req({ createdAt: ts, updatedAt: ts }));
  await setDoc(doc(f, 'blood_requests/r1/private/details'), { requesterId: 'alice', contactPhone: '+923001234567' });
  await setDoc(doc(f, 'blood_requests/r2'), req({ urgency: 'critical', reviewStatus: 'pending_review', createdAt: ts, updatedAt: ts })); });
await t('retry set same id denied (handled by callable)', assertFails(setDoc(doc(alice, 'blood_requests/r1'), req())));
await t('critical w/o review denied', assertFails(setDoc(doc(alice, 'blood_requests/r2'), req({ urgency: 'critical' }))));
await t('critical with pending_review client create denied', assertFails(setDoc(doc(alice, 'blood_requests/r5'), req({ urgency: 'critical', reviewStatus: 'pending_review' }))));
await t('status accepted at create denied', assertFails(setDoc(doc(alice, 'blood_requests/r3'), req({ status: 'accepted' }))));
await t('units 11 denied', assertFails(setDoc(doc(alice, 'blood_requests/r3'), req({ unitsNeeded: 11 }))));
await t('unitsFulfilled 1 denied', assertFails(setDoc(doc(alice, 'blood_requests/r3'), req({ unitsFulfilled: 1 }))));
await t('isSos true denied', assertFails(setDoc(doc(alice, 'blood_requests/r3'), req({ isSos: true }))));
await t('extra field denied', assertFails(setDoc(doc(alice, 'blood_requests/r3'), req({ contactPhone: 'x' }))));
await t('other requesterId denied', assertFails(setDoc(doc(bob, 'blood_requests/r3'), req())));
await t('no lat/lng client create denied', assertFails(setDoc(doc(alice, 'blood_requests/r4'), (() => { const r = req(); delete r.hospitalLat; delete r.hospitalLng; return r; })())));
await t('details read by bob denied', assertFails(getDoc(doc(bob, 'blood_requests/r1/private/details'))));
await t('details read by owner ok', assertSucceeds(getDoc(doc(alice, 'blood_requests/r1/private/details'))));
await env.withSecurityRulesDisabled(async (c) => { await setDoc(doc(c.firestore(), 'blood_requests/r1/commitments/bob'), { status: 'accepted' }); });
await t('details read by committed donor ok', assertSucceeds(getDoc(doc(bob, 'blood_requests/r1/private/details'))));
await t('bob read request ok', assertSucceeds(getDoc(doc(bob, 'blood_requests/r1'))));
await t('bob read own commitment ok', assertSucceeds(getDoc(doc(bob, 'blood_requests/r1/commitments/bob'))));
await t('bob write commitment denied', assertFails(setDoc(doc(bob, 'blood_requests/r2/commitments/bob'), { status: 'accepted' })));
await t('owner fulfil denied', assertFails(updateDoc(doc(alice, 'blood_requests/r1'), { status: 'fulfilled', updatedAt: serverTimestamp() })));
await t('non-owner cancel denied', assertFails(updateDoc(doc(bob, 'blood_requests/r1'), { status: 'cancelled', updatedAt: serverTimestamp() })));
await t('owner cancel ok', assertSucceeds(updateDoc(doc(alice, 'blood_requests/r1'), { status: 'cancelled', updatedAt: serverTimestamp() })));
await t('owner re-cancel denied', assertFails(updateDoc(doc(alice, 'blood_requests/r1'), { status: 'cancelled', updatedAt: serverTimestamp() })));

await env.withSecurityRulesDisabled(async (c) => { const f = c.firestore();
  await setDoc(doc(f, 'donations/r1_bob'), { donorId: 'bob', requesterId: 'alice', status: 'completed' });
  await setDoc(doc(f, 'notifications/n1'), { userId: 'bob', title: 't', read: false }); });
await t('donation create denied', assertFails(setDoc(doc(bob, 'donations/r2_bob'), { donorId: 'bob' })));
await t('donation read donor ok', assertSucceeds(getDoc(doc(bob, 'donations/r1_bob'))));
await t('donation read requester ok', assertSucceeds(getDoc(doc(alice, 'donations/r1_bob'))));
await t('donation read admin ok', assertSucceeds(getDoc(doc(admin, 'donations/r1_bob'))));
const carol = env.authenticatedContext('carol').firestore();
await t('donation read other denied', assertFails(getDoc(doc(carol, 'donations/r1_bob'))));
await t('notif read owner ok', assertSucceeds(getDoc(doc(bob, 'notifications/n1'))));
await t('notif read other denied', assertFails(getDoc(doc(alice, 'notifications/n1'))));
await t('notif mark read ok', assertSucceeds(updateDoc(doc(bob, 'notifications/n1'), { read: true })));
await t('notif change title denied', assertFails(updateDoc(doc(bob, 'notifications/n1'), { title: 'x' })));
await t('notif create denied', assertFails(setDoc(doc(bob, 'notifications/n2'), { userId: 'bob' })));
await t('misuse report ok', assertSucceeds(setDoc(doc(bob, 'misuse_reports/m1'), { reporterId: 'bob', reportType: 'fraud', title: '', description: 'd', status: 'pending', createdAt: serverTimestamp() })));
await t('misuse report resolved denied', assertFails(setDoc(doc(bob, 'misuse_reports/m2'), { reporterId: 'bob', reportType: 'fraud', description: 'd', status: 'resolved', createdAt: serverTimestamp() })));

// ---------------------------------------------------------- v2 (functions) rules
await t('client set activeCommitmentRequestId denied', assertFails(updateDoc(doc(bob, 'users/bob'), { activeCommitmentRequestId: 'r1' })));
await env.withSecurityRulesDisabled(async (c) => { const f = c.firestore(); const now = Timestamp.now();
  await setDoc(doc(f, 'blood_requests/r1/commitments/bob'), { donorId: 'bob', requestId: 'r1', requesterId: 'alice', donorName: 'B', donorBloodGroup: 'O+', status: 'accepted', updatedAt: now });
  await setDoc(doc(f, 'blood_requests/r1/invites/bob'), { donorId: 'bob', requestId: 'r1', requesterId: 'alice', requesterName: 'A', status: 'pending', createdAt: now });
  await setDoc(doc(f, 'blood_requests/r1/declines/bob'), { donorId: 'bob', createdAt: now });
  await setDoc(doc(f, 'blood_requests/r1/notReadyDonors/carol'), { donorId: 'carol', createdAt: now });
  await setDoc(doc(f, 'blood_requests/r1/events/e1'), { type: 'accepted', actorId: 'bob', createdAt: now });
  await setDoc(doc(f, 'sosRequests/s1'), { requesterId: 'alice', requestId: 'r1', lat: 31.5, lng: 74.3, bloodGroup: 'A+', status: 'active', radiusStepKm: 5, notifiedDonorIds: ['bob'], createdAt: now });
  await setDoc(doc(f, 'rate_limits/alice_sos'), { timestamps: [] });
  await setDoc(doc(f, 'audit_logs/a1'), { action: 'x', actorId: 'admin' }); });
await t('requester lists commitments ok', assertSucceeds(getDocs(collection(alice, 'blood_requests/r1/commitments'))));
await t('stranger lists commitments denied', assertFails(getDocs(collection(carol, 'blood_requests/r1/commitments'))));
await t('donor reads own commitment ok', assertSucceeds(getDoc(doc(bob, 'blood_requests/r1/commitments/bob'))));
await t('stranger reads commitment denied', assertFails(getDoc(doc(carol, 'blood_requests/r1/commitments/bob'))));
await t('cg commitments own donorId ok', assertSucceeds(getDocs(query(collectionGroup(bob, 'commitments'), where('donorId', '==', 'bob'), orderBy('updatedAt', 'desc')))));
await t('cg commitments other donorId denied', assertFails(getDocs(query(collectionGroup(carol, 'commitments'), where('donorId', '==', 'bob')))));
await t('cg invites own donorId ok', assertSucceeds(getDocs(query(collectionGroup(bob, 'invites'), where('donorId', '==', 'bob'), where('status', '==', 'pending'), orderBy('createdAt', 'desc')))));
await t('cg invites other donorId denied', assertFails(getDocs(query(collectionGroup(carol, 'invites'), where('donorId', '==', 'bob')))));
await t('invite read donor ok', assertSucceeds(getDoc(doc(bob, 'blood_requests/r1/invites/bob'))));
await t('invite read requester ok', assertSucceeds(getDoc(doc(alice, 'blood_requests/r1/invites/bob'))));
await t('invite read stranger denied', assertFails(getDoc(doc(carol, 'blood_requests/r1/invites/bob'))));
await t('invite write denied', assertFails(setDoc(doc(bob, 'blood_requests/r1/invites/bob'), { donorId: 'bob', status: 'accepted' })));
await t('decline client write denied', assertFails(setDoc(doc(bob, 'blood_requests/r1/declines/bob'), { donorId: 'bob' })));
await t('decline read self ok', assertSucceeds(getDoc(doc(bob, 'blood_requests/r1/declines/bob'))));
await t('decline read requester denied', assertFails(getDoc(doc(alice, 'blood_requests/r1/declines/bob'))));
await t('notReady client write denied', assertFails(setDoc(doc(alice, 'blood_requests/r1/notReadyDonors/bob'), { donorId: 'bob' })));
await t('notReady read requester ok', assertSucceeds(getDoc(doc(alice, 'blood_requests/r1/notReadyDonors/carol'))));
await t('events client write denied', assertFails(setDoc(doc(alice, 'blood_requests/r1/events/e2'), { type: 'x' })));
await t('events read requester ok', assertSucceeds(getDoc(doc(alice, 'blood_requests/r1/events/e1'))));
await t('events read donor denied', assertFails(getDoc(doc(bob, 'blood_requests/r1/events/e1'))));
await t('sos read owner ok', assertSucceeds(getDoc(doc(alice, 'sosRequests/s1'))));
await t('sos read notified donor ok', assertSucceeds(getDoc(doc(bob, 'sosRequests/s1'))));
await t('sos read admin ok', assertSucceeds(getDoc(doc(admin, 'sosRequests/s1'))));
await t('sos read stranger denied', assertFails(getDoc(doc(carol, 'sosRequests/s1'))));
await t('sos client create denied', assertFails(setDoc(doc(alice, 'sosRequests/s2'), { requesterId: 'alice', status: 'active' })));
await t('sos owner update denied', assertFails(updateDoc(doc(alice, 'sosRequests/s1'), { status: 'resolved' })));
await t('rate_limits read denied', assertFails(getDoc(doc(alice, 'rate_limits/alice_sos'))));
await t('rate_limits write denied', assertFails(setDoc(doc(alice, 'rate_limits/alice_sos'), { timestamps: [] })));
await t('audit_logs read admin ok', assertSucceeds(getDoc(doc(admin, 'audit_logs/a1'))));
await t('audit_logs read user denied', assertFails(getDoc(doc(alice, 'audit_logs/a1'))));
await t('audit_logs write admin denied', assertFails(setDoc(doc(admin, 'audit_logs/a2'), { action: 'x' })));
await t('device write own ok', assertSucceeds(setDoc(doc(bob, 'devices/bob'), { tokens: ['tok1'], updatedAt: serverTimestamp() })));
await t('device read own ok', assertSucceeds(getDoc(doc(bob, 'devices/bob'))));
await t('device extra key denied', assertFails(setDoc(doc(bob, 'devices/bob'), { tokens: ['t'], platform: 'android' })));
await t('device tokens not list denied', assertFails(setDoc(doc(bob, 'devices/bob'), { tokens: 'tok' })));
await t('device write other denied', assertFails(setDoc(doc(alice, 'devices/bob'), { tokens: [] })));
await t('device read other denied', assertFails(getDoc(doc(alice, 'devices/bob'))));
await t('device delete own ok', assertSucceeds(deleteDoc(doc(bob, 'devices/bob'))));

const st = env.authenticatedContext('alice').storage();
await t('storage own image ok', assertSucceeds(uploadBytes(ref(st, 'users/alice/profile/p.jpg'), new Uint8Array([1,2,3]), { contentType: 'image/jpeg' })));
await t('storage other uid denied', assertFails(uploadBytes(ref(st, 'users/bob/profile/p.jpg'), new Uint8Array([1]), { contentType: 'image/jpeg' })));
await t('storage non-image denied', assertFails(uploadBytes(ref(st, 'users/alice/profile/p.pdf'), new Uint8Array([1]), { contentType: 'application/pdf' })));
await t('storage >5MB denied', assertFails(uploadBytes(ref(st, 'users/alice/profile/big.jpg'), new Uint8Array(5 * 1024 * 1024 + 1), { contentType: 'image/jpeg' })));
await t('storage other path denied', assertFails(uploadBytes(ref(st, 'certificates/x.jpg'), new Uint8Array([1]), { contentType: 'image/jpeg' })));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
