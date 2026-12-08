const TRAVEL_COMMITMENT_STATUSES = ['agreed', 'awaiting_confirmation'];

export function canTravel(commitmentStatus) {
  return TRAVEL_COMMITMENT_STATUSES.includes(commitmentStatus);
}

export function travelTransition(current, next) {
  const status = current === 'on_the_way' || current === 'arrived' ? current : 'none';
  if (status === next) return 'noop';
  if (next === 'on_the_way') return status === 'none' ? 'ok' : 'invalid';
  if (next === 'arrived') return 'ok';
  return 'invalid';
}

export function liveStopReason(commitmentStatus, travelStatus, requestStatus) {
  if (!['pending', 'accepted', 'partially_fulfilled'].includes(requestStatus)) {
    return 'request_closed';
  }
  if (commitmentStatus === 'withdrawn') return 'commitment_withdrawn';
  if (commitmentStatus === 'released') return 'commitment_released';
  if (commitmentStatus === 'completed') return 'commitment_completed';
  if (!canTravel(commitmentStatus)) return 'commitment_inactive';
  if (travelStatus === 'arrived') return 'arrived';
  if (travelStatus !== 'on_the_way') return 'commitment_inactive';
  return null;
}
