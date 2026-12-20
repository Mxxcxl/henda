// Geräteverbindungen und ihre Messwerte gehören genau einer Person auf diesem Gerät.
const DEVICE_VIEWS = new Set(['live', 'stress', 'atmen', 'laufband', 'player']);
export const requiresDeviceData = (view) => DEVICE_VIEWS.has(view);
export function renderForProfile(profile, view, render, unavailable) {
  return !profile?.isThisDevice && requiresDeviceData(view) ? unavailable() : render();
}
