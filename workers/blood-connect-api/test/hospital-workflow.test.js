import test from 'node:test';
import assert from 'node:assert/strict';
import {
  manageBloodDrive,
  manageHospital,
  suggestHospital,
} from '../src/workflows.js';

class FakeDb {
  constructor(initial = {}) {
    this.documents = new Map(Object.entries(initial));
    this.nextId = 0;
  }

  doc(path) {
    return {
      id: path.split('/').at(-1),
      path,
      get: async () => this.snapshot(path),
    };
  }

  collection(path) {
    return { doc: (id = `generated-${++this.nextId}`) => this.doc(`${path}/${id}`) };
  }

  snapshot(path) {
    const data = this.documents.get(path);
    return { exists: data != null, data: () => data };
  }

  async runTransaction(callback) {
    return callback({
      get: async (reference) => ({
        ...this.snapshot(reference.path),
        ref: reference,
      }),
      create: (reference, data) => this.documents.set(reference.path, data),
      set: (reference, data) => this.documents.set(reference.path, data),
      update: (reference, updates) => this.documents.set(reference.path, {
        ...this.documents.get(reference.path),
        ...updates,
      }),
      delete: (reference) => this.documents.delete(reference.path),
    });
  }
}

const admin = { uid: 'admin-user' };
const activeAdmin = { status: 'approved', role: 'admin' };

test('only active admins can create hospitals and writes are audited', async () => {
  const db = new FakeDb({ 'users/admin-user': activeAdmin });
  const result = await manageHospital(db, admin, {
    action: 'create',
    hospital: {
      name: 'City Hospital',
      city: 'Lahore',
      address: 'Main Road',
      lat: 31.5,
      lng: 74.3,
      verified: true,
    },
  });
  const hospital = db.documents.get(`hospitals/${result.hospitalId}`);
  assert.equal(hospital.latitude, 31.5);
  assert.equal(hospital.longitude, 74.3);
  assert.equal(hospital.nameLower, 'city hospital');
  assert.equal([...db.documents.keys()].filter((path) => path.startsWith('audit_logs/')).length, 1);
  await assert.rejects(
    manageHospital(db, { uid: 'donor-user' }, {
      action: 'create',
      hospital: {
        name: 'Another Hospital',
        city: 'Lahore',
        address: '',
        lat: 31.5,
        lng: 74.3,
      },
    }),
    { code: 'permission-denied' },
  );
  await assert.rejects(
    manageHospital(db, admin, {
      action: 'create',
      hospital: { name: 'bad' },
    }),
    { code: 'invalid-argument' },
  );
});

test('hospital suggestion submission is active-user-only and rate limited', async () => {
  const db = new FakeDb({
    'users/donor-user': { status: 'approved', role: 'donor' },
    'users/new-user': { status: 'pending', role: 'donor' },
  });
  const payload = {
    name: 'Community Hospital',
    address: 'Main Road',
    city: 'Lahore',
    lat: 31.5,
    lng: 74.3,
  };
  const result = await suggestHospital(db, { uid: 'donor-user' }, payload);
  assert.equal(
    db.documents.get(`hospital_suggestions/${result.suggestionId}`).status,
    'pending',
  );
  await assert.rejects(
    suggestHospital(db, { uid: 'new-user' }, payload),
    { code: 'permission-denied' },
  );
  const timestamps = Array(10).fill(Date.now());
  db.documents.set('rate_limits/hospital_suggestion_donor-user', { timestamps });
  await assert.rejects(
    suggestHospital(db, { uid: 'donor-user' }, payload),
    { code: 'resource-exhausted' },
  );
});

test('blood drive operations require admin and store validated dates', async () => {
  const db = new FakeDb({ 'users/admin-user': activeAdmin });
  const now = Date.now();
  const result = await manageBloodDrive(db, admin, {
    action: 'create',
    drive: {
      title: 'Community donation drive',
      location: 'Lahore',
      latitude: 31.5,
      longitude: 74.3,
      startDate: new Date(now + 60 * 60_000).toISOString(),
      endDate: new Date(now + 2 * 60 * 60_000).toISOString(),
      bloodGroupsNeeded: ['A+', 'O-'],
    },
  });
  const drive = db.documents.get(`blood_drives/${result.driveId}`);
  assert.equal(drive.title, 'Community donation drive');
  assert.equal(typeof drive.startDate.toMillis, 'function');
  await assert.rejects(
    manageBloodDrive(db, { uid: 'donor-user' }, {
      action: 'delete',
      driveId: result.driveId,
    }),
    { code: 'permission-denied' },
  );
});
