export const CERTIFICATE_PREFIX = 'BLOODBANK-CERT:';

export function parseCertificateCode(raw) {
  if (typeof raw !== 'string') return null;
  let value = raw.trim();
  if (value.toUpperCase().startsWith(CERTIFICATE_PREFIX)) {
    value = value.slice(CERTIFICATE_PREFIX.length).trim();
  }
  return /^[A-Za-z0-9_-]{1,128}$/.test(value) ? value : null;
}

function firstName(value) {
  return typeof value === 'string' ? value.trim().split(/\s+/)[0] || '' : '';
}

export function certificateResult(donation, donationDateIso = null) {
  if (!donation) return { valid: false, reason: 'not_found' };

  if (donation.disputed === true || donation.status === 'disputed') {
    return { valid: false, reason: 'disputed', status: 'disputed' };
  }
  const status = typeof donation.status === 'string' ? donation.status : 'completed';
  if (['cancelled', 'withdrawn', 'released'].includes(status)) {
    return { valid: false, reason: 'cancelled', status };
  }
  if (status !== 'completed' && !donation.completedAt) {
    return { valid: false, reason: 'invalid', status };
  }

  return {
    valid: true,
    status: 'completed',
    bloodGroup: typeof donation.bloodGroup === 'string' ? donation.bloodGroup : '',
    donationDate: donationDateIso,
    hospitalName: typeof donation.hospitalName === 'string' ? donation.hospitalName : '',
    donorFirstName: firstName(donation.donorName),
  };
}
