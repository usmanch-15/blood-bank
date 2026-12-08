import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  where,
} from 'firebase/firestore';
import fs from 'node:fs';

const root = new URL('..', import.meta.url).pathname;
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080')
  .split(':');
const environment = await initializeTestEnvironment({
  projectId: 'demo-bloodbank',
  firestore: {
    rules: fs.readFileSync(`${root}/firestore.rules`, 'utf8'),
    host,
    port: Number(port),
  },
});

await environment.withSecurityRulesDisabled(async (context) => {
  const db = context.firestore();
  for (const [uid, status] of [
    ['caller', 'approved'],
    ['callee', 'approved'],
    ['stranger', 'approved'],
    ['suspended', 'suspended'],
  ]) {
    await setDoc(doc(db, `users/${uid}`), { uid, status });
  }
  await setDoc(doc(db, 'callSessions/call-1'), {
    callerId: 'caller',
    calleeId: 'callee',
    participantIds: ['caller', 'callee'],
    status: 'ended',
  });
});

const callerDb = environment.authenticatedContext('caller').firestore();
await assertSucceeds(getDoc(doc(callerDb, 'callSessions/call-1')));
const history = await assertSucceeds(getDocs(query(
  collection(callerDb, 'callSessions'),
  where('participantIds', 'array-contains', 'caller'),
)));
if (history.size !== 1) throw new Error('Expected caller to see their call history.');
await assertFails(setDoc(doc(callerDb, 'callSessions/call-2'), {
  callerId: 'caller',
  calleeId: 'callee',
  participantIds: ['caller', 'callee'],
  status: 'ringing',
}));
await assertFails(getDoc(doc(
  environment.authenticatedContext('stranger').firestore(),
  'callSessions/call-1',
)));
await assertFails(getDoc(doc(
  environment.authenticatedContext('suspended').firestore(),
  'callSessions/call-1',
)));

await environment.cleanup();
console.log('Call rules tests: participant reads and server-only writes passed.');
