import test from 'node:test';
import assert from 'node:assert/strict';
import {
  validateBloodDrive,
  validateHospital,
  validateSuggestion,
} from '../src/hospital_policy.js';

const now = Date.UTC(2026, 0, 1);

test('hospital normalization validates fields and stores both coordinate schemas', () => {
  const hospital = validateHospital({
    name: '  City   Hospital ',
    nameUr: '',
    city: 'Lahore',
    address: 'Main Road',
    lat: 31.5,
    lng: 74.3,
    phone: '+92 300 1234567',
    verified: true,
  });
  assert.equal(hospital.name, 'City   Hospital');
  assert.equal(hospital.nameLower, 'city hospital');
  assert.equal(hospital.latitude, hospital.lat);
  assert.equal(hospital.longitude, hospital.lng);
  assert.equal(hospital.nameUr, null);
});

test('hospital and suggestion validators reject malformed or out-of-area values', () => {
  assert.throws(() => validateHospital({
    name: 'A',
    city: 'Lahore',
    address: '',
    lat: 31.5,
    lng: 74.3,
  }), { code: 'invalid-argument' });
  assert.throws(() => validateHospital({
    name: 'City Hospital',
    city: 'Lahore',
    address: '',
    lat: 0,
    lng: 0,
  }), { code: 'invalid-argument' });
  assert.throws(() => validateSuggestion({
    name: 'City Hospital',
    address: '',
    city: '',
    lat: '31.5',
    lng: 74.3,
  }), { code: 'invalid-argument' });
});

test('blood drives validate their dates, groups, coordinates and donation goals', () => {
  const drive = validateBloodDrive({
    title: 'Community donation drive',
    description: 'Local collection event',
    location: 'Lahore',
    latitude: 31.5,
    longitude: 74.3,
    startDate: new Date(now + DAY_MS).toISOString(),
    endDate: new Date(now + 2 * DAY_MS).toISOString(),
    bloodGroupsNeeded: ['A+', 'O-'],
  }, now);
  assert.equal(drive.targetDonations, 100);
  assert.deepEqual(drive.bloodGroupsNeeded, ['A+', 'O-']);
  assert.throws(() => validateBloodDrive({
    title: 'Community donation drive',
    location: 'Lahore',
    latitude: 31.5,
    longitude: 74.3,
    startDate: new Date(now + DAY_MS).toISOString(),
    endDate: new Date(now + 16 * DAY_MS).toISOString(),
    bloodGroupsNeeded: ['invalid'],
  }, now), { code: 'invalid-argument' });
});

const DAY_MS = 86_400_000;
