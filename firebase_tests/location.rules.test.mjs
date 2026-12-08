import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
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

const user = (uid, extra = {}) => ({
  uid,
  name: uid,
  role: 'donor',
  isDonor: true,
  status: 'approved',
  createdAt: Timestamp.now(),
  ...extra,
});
const commitment = (status = 'agreed', travelStatus = 'on_the_way') => ({
  status,
  travelStatus,
});
const request = (status = 'accepted', commitments = {}) => ({
  requesterId: 'req',
  status,
  bloodGroup: 'A+',
  commitments,
});

await environment.withSecurityRulesDisabled(async (context) => {
  const firestore = context.firestore();
  for (const uid of [
    'req',
    'don',
    'eve',
    'acc',
    'arr',
    'idle',
    'wd',
    'sus',
    'fresh',
  ]) {
    await setDoc(
      doc(firestore, `users/${uid}`),
      user(uid, uid === 'sus' ? { status: 'suspended' } : {}),
    );
  }
  await setDoc(
    doc(firestore, 'users/req'),
    user('req', { role: 'receiver', isDonor: false }),
  );
  await setDoc(
    doc(firestore, 'users/admin'),
    user('admin', { role: 'admin', isDonor: false }),
  );
  await setDoc(
    doc(firestore, 'blood_requests/r1'),
    request('accepted', {
      don: commitment(),
      sus: commitment(),
      fresh: commitment(),
      acc: commitment('accepted'),
      arr: commitment('agreed', 'arrived'),
      idle: commitment('agreed', 'none'),
      wd: commitment('withdrawn'),
    }),
  );
  await setDoc(
    doc(firestore, 'blood_requests/r2'),
    request('fulfilled', { don: commitment('awaiting_confirmation') }),
  );
  await setDoc(
    doc(firestore, 'blood_requests/r3'),
    request('pending', { don: commitment('awaiting_confirmation') }),
  );
  await setDoc(doc(firestore, 'live_locations/r1_wd'), {
    requestId: 'r1',
    donorId: 'wd',
    requesterId: 'req',
    lat: 31.5,
    lng: 74.3,
    updatedAt: Timestamp.now(),
    active: true,
  });
});

const context = (uid) => environment.authenticatedContext(uid).firestore();
const [
  requester,
  donor,
  stranger,
  admin,
  suspended,
  accepted,
  arrived,
  idle,
  withdrawn,
  fresh,
] = [
  'req',
  'don',
  'eve',
  'admin',
  'sus',
  'acc',
  'arr',
  'idle',
  'wd',
  'fresh',
].map(context);
const anonymous = environment.unauthenticatedContext().firestore();
const position = (donorId, extra = {}) => ({
  requestId: 'r1',
  donorId,
  requesterId: 'req',
  lat: 31.52,
  lng: 74.35,
  accuracy: 12.5,
  heading: 90,
  speed: 8.2,
  updatedAt: serverTimestamp(),
  active: true,
  ...extra,
});

await test(
  'on-the-way donor creates and updates own location',
  assertSucceeds(setDoc(doc(donor, 'live_locations/r1_don'), position('don'))),
);
await test(
  'null optional measurements and awaiting-confirmation commitments are allowed',
  assertSucceeds(
    setDoc(
      doc(donor, 'live_locations/r3_don'),
      position('don', {
        requestId: 'r3',
        accuracy: null,
        heading: null,
        speed: null,
      }),
    ),
  ),
);
await test(
  'another donor cannot write this donor location',
  assertFails(setDoc(doc(stranger, 'live_locations/r1_don'), position('don'))),
);
await test(
  'document ID must match request and caller',
  assertFails(setDoc(doc(donor, 'live_locations/r1_other'), position('don'))),
);
await test(
  'donor ID must match caller',
  assertFails(setDoc(doc(stranger, 'live_locations/r1_eve'), position('don'))),
);
await test(
  'donor without an assignment cannot share',
  assertFails(setDoc(doc(stranger, 'live_locations/r1_eve'), position('eve'))),
);
await test(
  'accepted but not agreed donor cannot share',
  assertFails(setDoc(doc(accepted, 'live_locations/r1_acc'), position('acc'))),
);
await test(
  'arrived donor cannot share',
  assertFails(setDoc(doc(arrived, 'live_locations/r1_arr'), position('arr'))),
);
await test(
  'donor who has not started the trip cannot share',
  assertFails(setDoc(doc(idle, 'live_locations/r1_idle'), position('idle'))),
);
await test(
  'withdrawn donor cannot update position',
  assertFails(setDoc(doc(withdrawn, 'live_locations/r1_wd'), position('wd'))),
);
await test(
  'closed request cannot share',
  assertFails(
    setDoc(
      doc(donor, 'live_locations/r2_don'),
      position('don', { requestId: 'r2' }),
    ),
  ),
);
await test(
  'requester ID must match the request',
  assertFails(
    setDoc(
      doc(donor, 'live_locations/r1_don'),
      position('don', { requesterId: 'eve' }),
    ),
  ),
);
await test(
  'suspended account cannot share',
  assertFails(setDoc(doc(suspended, 'live_locations/r1_sus'), position('sus'))),
);
await test(
  'extra fields are rejected',
  assertFails(
    setDoc(
      doc(donor, 'live_locations/r1_don'),
      position('don', { phone: '+923001234567' }),
    ),
  ),
);
await test(
  'out-of-range latitude is rejected',
  assertFails(
    setDoc(doc(donor, 'live_locations/r1_don'), position('don', { lat: 120 })),
  ),
);
await test(
  'non-numeric longitude is rejected',
  assertFails(
    setDoc(
      doc(donor, 'live_locations/r1_don'),
      position('don', { lng: '74.3' }),
    ),
  ),
);
await test(
  'client timestamp is rejected',
  assertFails(
    setDoc(
      doc(donor, 'live_locations/r1_don'),
      position('don', { updatedAt: Timestamp.now() }),
    ),
  ),
);
await test(
  'active false cannot be used to create a location',
  assertFails(
    setDoc(
      doc(fresh, 'live_locations/r1_fresh'),
      position('fresh', { active: false }),
    ),
  ),
);
await test(
  'missing coordinates are rejected',
  assertFails(
    setDoc(
      doc(donor, 'live_locations/r1_don'),
      (({ lat, ...rest }) => rest)(position('don')),
    ),
  ),
);
await test(
  'anonymous writes are rejected',
  assertFails(
    setDoc(doc(anonymous, 'live_locations/r1_don'), position('don')),
  ),
);

await test(
  'withdrawn donor may still stop sharing',
  assertSucceeds(
    updateDoc(doc(withdrawn, 'live_locations/r1_wd'), {
      active: false,
      updatedAt: serverTimestamp(),
    }),
  ),
);
await test(
  'donor may stop sharing',
  assertSucceeds(
    updateDoc(doc(donor, 'live_locations/r1_don'), {
      active: false,
      updatedAt: serverTimestamp(),
    }),
  ),
);
await test(
  'donor may resume sharing',
  assertSucceeds(setDoc(doc(donor, 'live_locations/r1_don'), position('don'))),
);
await test(
  'requester cannot stop or edit donor location',
  assertFails(
    updateDoc(doc(requester, 'live_locations/r1_don'), {
      active: false,
      updatedAt: serverTimestamp(),
    }),
  ),
);
await test(
  'stop update cannot edit coordinates',
  assertFails(
    updateDoc(doc(donor, 'live_locations/r1_don'), {
      active: false,
      lat: 1,
      updatedAt: serverTimestamp(),
    }),
  ),
);
await test(
  'location deletion is denied',
  assertFails(deleteDoc(doc(donor, 'live_locations/r1_don'))),
);

await test(
  'requester, donor, and administrator can read',
  Promise.all([
    assertSucceeds(getDoc(doc(requester, 'live_locations/r1_don'))),
    assertSucceeds(getDoc(doc(donor, 'live_locations/r1_don'))),
    assertSucceeds(getDoc(doc(admin, 'live_locations/r1_don'))),
  ]),
);
await test(
  'stranger cannot read donor location',
  assertFails(getDoc(doc(stranger, 'live_locations/r1_don'))),
);
await test(
  'other committed donor cannot read donor location',
  assertFails(getDoc(doc(accepted, 'live_locations/r1_don'))),
);
await test(
  'anonymous read is denied',
  assertFails(getDoc(doc(anonymous, 'live_locations/r1_don'))),
);
await test(
  'requester may read a missing location document',
  assertSucceeds(getDoc(doc(requester, 'live_locations/r1_nobody'))),
);

console.log(`\n${passed} passed, ${failed} failed`);
await environment.cleanup();
process.exit(failed === 0 ? 0 : 1);
