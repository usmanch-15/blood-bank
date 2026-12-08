import test from 'node:test';
import assert from 'node:assert/strict';
import { cancelAppointment, createAppointment } from '../src/workflows.js';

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
    return {
      doc: (id = `new-${++this.nextId}`) => this.doc(`${path}/${id}`),
      where: () => ({ isQuery: true }),
    };
  }

  snapshot(path) {
    const data = this.documents.get(path);
    return { exists: data != null, data: () => data };
  }

  async runTransaction(callback) {
    return callback({
      get: async (reference) => {
        if (reference.isQuery) return { docs: [] };
        const snapshot = this.snapshot(reference.path);
        return { ...snapshot, ref: reference };
      },
      create: (reference, data) => this.documents.set(reference.path, data),
      update: (reference, updates) => {
        const current = this.documents.get(reference.path) || {};
        for (const [key, value] of Object.entries(updates)) {
          if (value?.__firestoreTransform === 'delete') delete current[key];
          else current[key] = value;
        }
        this.documents.set(reference.path, current);
      },
    });
  }
}

const donor = { uid: 'donor-1' };

test('createAppointment persists validated details and reserves the donor slot', async () => {
  const db = new FakeDb({
    'users/donor-1': { status: 'approved', isDonor: true, role: 'donor' },
  });
  const scheduledAt = new Date(Date.now() + 60 * 60_000).toISOString();
  const result = await createAppointment(db, donor, {
    hospitalName: 'City Hospital',
    lat: 30.1,
    lng: 70.2,
    scheduledAt,
    age: 30,
    weightKg: 62.5,
  });
  const appointment = db.documents.get(`donation_appointments/${result.appointmentId}`);
  assert.equal(appointment.status, 'scheduled');
  assert.equal(appointment.hospitalName, 'City Hospital');
  assert.deepEqual(appointment.selfCheck, { age: 30, weightKg: 62.5, declared: true });
  assert.equal(db.documents.get('users/donor-1').activeAppointmentId, result.appointmentId);
});

test('createAppointment rejects invalid self-checks and locations', async () => {
  const db = new FakeDb({
    'users/donor-1': { status: 'approved', isDonor: true, role: 'donor' },
  });
  const base = {
    hospitalName: 'City Hospital',
    lat: 30.1,
    lng: 70.2,
    scheduledAt: new Date(Date.now() + 60 * 60_000).toISOString(),
    age: 30,
    weightKg: 62.5,
  };
  await assert.rejects(
    createAppointment(db, donor, { ...base, age: 17 }),
    { code: 'invalid-argument' },
  );
  await assert.rejects(
    createAppointment(db, donor, { ...base, lat: 0 }),
    { code: 'invalid-argument' },
  );
});

test('cancelAppointment enforces owner and scheduled status, then releases the slot', async () => {
  const db = new FakeDb({
    'users/donor-1': {
      status: 'approved',
      isDonor: true,
      role: 'donor',
      activeAppointmentId: 'appointment-1',
    },
    'users/donor-2': { status: 'approved', isDonor: true, role: 'donor' },
    'donation_appointments/appointment-1': {
      donorId: 'donor-1',
      status: 'scheduled',
    },
  });
  await assert.rejects(
    cancelAppointment(db, { uid: 'donor-2' }, { appointmentId: 'appointment-1' }),
    { code: 'permission-denied' },
  );
  await cancelAppointment(db, donor, { appointmentId: 'appointment-1' });
  assert.equal(
    db.documents.get('donation_appointments/appointment-1').status,
    'cancelled',
  );
  assert.equal('activeAppointmentId' in db.documents.get('users/donor-1'), false);
});

test('admin cancellation releases the actual donor slot', async () => {
  const db = new FakeDb({
    'users/admin-1': { status: 'approved', role: 'admin' },
    'users/donor-1': {
      status: 'approved',
      role: 'donor',
      activeAppointmentId: 'appointment-2',
    },
    'donation_appointments/appointment-2': {
      donorId: 'donor-1',
      status: 'scheduled',
    },
  });
  await cancelAppointment(db, { uid: 'admin-1' }, { appointmentId: 'appointment-2' });
  assert.equal('activeAppointmentId' in db.documents.get('users/donor-1'), false);
  assert.equal('activeAppointmentId' in db.documents.get('users/admin-1'), false);
});
