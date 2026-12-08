import { FirestoreTimestamp } from './firestore_rest.js';

const DAY_MS = 86_400_000;
const PHONE_RE = /^\+?[0-9][0-9 -]{5,18}[0-9]$/;
const ID_RE = /^[A-Za-z0-9_-]{1,128}$/;
const BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

function failInput(message) {
  const error = new Error(message);
  error.code = 'invalid-argument';
  throw error;
}

function text(value, label, min, max) {
  if (value == null && min === 0) return '';
  if (typeof value !== 'string') failInput(`${label} is required.`);
  const result = value.trim();
  if (result.length < min) failInput(`${label} is required.`);
  if (result.length > max) failInput(`${label} is too long (max ${max}).`);
  return result;
}

function coordinate(value) {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    failInput('Pick a valid location on the map.');
  }
  return value;
}

function pakistanCoordinates(latitude, longitude) {
  if (latitude < 23.5 || latitude > 37.1 || longitude < 60.8 || longitude > 77.9) {
    failInput('Choose a location inside Pakistan.');
  }
}

function phone(value) {
  const result = text(value, 'Phone', 0, 20);
  if (result && !PHONE_RE.test(result)) failInput('Enter a valid phone number.');
  return result || null;
}

function exactFields(value, allowed, label) {
  if (value == null || typeof value !== 'object' || Array.isArray(value)) {
    failInput(`Invalid ${label}.`);
  }
  const extra = Object.keys(value).find((key) => !allowed.includes(key));
  if (extra) failInput(`Unexpected field: ${extra}.`);
}

export function validateHospital(value) {
  const fields = ['name', 'nameUr', 'city', 'address', 'lat', 'lng', 'phone', 'verified'];
  exactFields(value, fields, 'hospital');
  const name = text(value.name, 'Hospital name', 2, 120);
  const latitude = coordinate(value.lat);
  const longitude = coordinate(value.lng);
  pakistanCoordinates(latitude, longitude);
  return {
    name,
    nameUr: text(value.nameUr, 'Urdu name', 0, 120) || null,
    nameLower: name.toLowerCase().replace(/\s+/g, ' '),
    city: text(value.city, 'City', 2, 60),
    address: text(value.address, 'Address', 0, 300),
    lat: latitude,
    lng: longitude,
    latitude,
    longitude,
    phone: phone(value.phone),
    verified: value.verified === true,
  };
}

export function validateSuggestion(value) {
  const fields = ['name', 'address', 'city', 'lat', 'lng'];
  exactFields(value, fields, 'hospital suggestion');
  const latitude = coordinate(value.lat);
  const longitude = coordinate(value.lng);
  pakistanCoordinates(latitude, longitude);
  return {
    name: text(value.name, 'Hospital name', 2, 120),
    address: text(value.address, 'Address', 0, 300),
    city: text(value.city, 'City', 0, 60),
    lat: latitude,
    lng: longitude,
  };
}

function epoch(value, label) {
  const result = typeof value === 'number'
    ? value
    : typeof value === 'string'
      ? Date.parse(value)
      : NaN;
  if (!Number.isFinite(result)) failInput(`${label} is required.`);
  return result;
}

export function validateBloodDrive(value, currentTime = Date.now()) {
  const fields = [
    'title', 'description', 'organizerName', 'organizerPhone', 'location',
    'latitude', 'longitude', 'hospitalId', 'startDate', 'endDate',
    'bloodGroupsNeeded', 'targetDonations', 'currentDonations',
  ];
  exactFields(value, fields, 'blood drive');
  const startMs = epoch(value.startDate, 'Start time');
  const endMs = epoch(value.endDate, 'End time');
  if (endMs <= startMs) failInput('The drive must end after it starts.');
  if (endMs - startMs > 14 * DAY_MS) failInput('A drive can last at most 14 days.');
  if (endMs < currentTime) failInput('The drive has already ended.');
  if (startMs > currentTime + 366 * DAY_MS) failInput('The drive must start within a year.');

  const bloodGroups = value.bloodGroupsNeeded ?? [];
  if (!Array.isArray(bloodGroups)
      || bloodGroups.some((group) => !BLOOD_GROUPS.includes(group))) {
    failInput('Choose valid blood groups.');
  }
  const targetDonations = value.targetDonations ?? 100;
  const currentDonations = value.currentDonations ?? 0;
  if (!Number.isInteger(targetDonations) || targetDonations < 1 || targetDonations > 100_000) {
    failInput('Target must be a whole number from 1 to 100000.');
  }
  if (!Number.isInteger(currentDonations) || currentDonations < 0 || currentDonations > 100_000) {
    failInput('Donations so far must be a whole number.');
  }
  const hospitalId = value.hospitalId == null ? null : value.hospitalId;
  if (hospitalId != null && (typeof hospitalId !== 'string' || !ID_RE.test(hospitalId))) {
    failInput('Invalid hospital.');
  }
  const latitude = coordinate(value.latitude);
  const longitude = coordinate(value.longitude);
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    failInput('Pick a valid location on the map.');
  }
  return {
    title: text(value.title, 'Title', 3, 120),
    description: text(value.description, 'Description', 0, 1000),
    organizerName: text(value.organizerName, 'Organiser', 0, 120) || null,
    organizerPhone: phone(value.organizerPhone),
    location: text(value.location, 'Location', 2, 300),
    latitude,
    longitude,
    hospitalId,
    startDate: FirestoreTimestamp.fromMillis(startMs),
    endDate: FirestoreTimestamp.fromMillis(endMs),
    bloodGroupsNeeded: [...new Set(bloodGroups)],
    targetDonations,
    currentDonations,
  };
}
