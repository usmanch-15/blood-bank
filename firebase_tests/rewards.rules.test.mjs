import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  setDoc,
  Timestamp,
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

let passed = 0;
let failed = 0;

async function test(name, operation) {
  try {
    await operation;
    passed++;
    console.log(`PASS ${name}`);
  } catch (error) {
    failed++;
    console.error(`FAIL ${name}: ${error.message.split('\n')[0]}`);
  }
}

await environment.withSecurityRulesDisabled(async (context) => {
  const db = context.firestore();
  for (const [uid, role, status] of [
    ['donor', 'donor', 'approved'],
    ['other', 'donor', 'approved'],
    ['admin', 'admin', 'approved'],
    ['suspended', 'donor', 'suspended'],
  ]) {
    await setDoc(doc(db, `users/${uid}`), {
      uid,
      role,
      status,
      createdAt: Timestamp.now(),
    });
  }
  await setDoc(doc(db, 'reward_items/item-1'), {
    title: 'Meal voucher',
    costPoints: 100,
    active: true,
  });
  await setDoc(doc(db, 'redemptions/donor-order'), {
    userId: 'donor',
    status: 'pending',
    createdAt: Timestamp.now(),
  });
  await setDoc(doc(db, 'redemptions/other-order'), {
    userId: 'other',
    status: 'pending',
    createdAt: Timestamp.now(),
  });
});

await test('active users can read the rewards catalog but cannot modify it', async () => {
  const db = environment.authenticatedContext('donor').firestore();
  await assertSucceeds(getDoc(doc(db, 'reward_items/item-1')));
  await assertFails(setDoc(doc(db, 'reward_items/item-1'), { active: false }));
});

await test('donors can only read their own redemptions', async () => {
  const db = environment.authenticatedContext('donor').firestore();
  await assertSucceeds(getDoc(doc(db, 'redemptions/donor-order')));
  await assertFails(getDoc(doc(db, 'redemptions/other-order')));
  await assertFails(setDoc(doc(db, 'redemptions/new-order'), { userId: 'donor' }));
});

await test('admins can read redemptions but cannot bypass Worker writes', async () => {
  const db = environment.authenticatedContext('admin').firestore();
  await assertSucceeds(getDoc(doc(db, 'redemptions/other-order')));
  await assertFails(setDoc(doc(db, 'redemptions/other-order'), { status: 'fulfilled' }));
});

await test('inactive users cannot read rewards or redemption records', async () => {
  const db = environment.authenticatedContext('suspended').firestore();
  await assertFails(getDoc(doc(db, 'reward_items/item-1')));
  await assertFails(getDoc(doc(db, 'redemptions/donor-order')));
});

await environment.cleanup();
console.log(`Reward rules tests: ${passed} passed, ${failed} failed.`);
if (failed > 0) process.exitCode = 1;
