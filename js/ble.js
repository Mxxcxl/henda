// Live-Puls über Web Bluetooth (Standard Heart Rate Service 0x180D).
// Der Fitbit Air sendet ihn, wenn in der Google-Health-App unter
// Verbindungen → Fitbit Air „Herzfrequenz teilen“ eingeschaltet ist.
// Safari auf dem iPhone kann kein Web Bluetooth – dort braucht es einen
// Browser wie „Bluefy“. Chrome auf Android, Mac und Windows kann es.

import { parseHeartRate, isPlausible } from './core.js';

export const bluetoothAvailable = () => typeof navigator !== 'undefined' && 'bluetooth' in navigator;

export class HeartRateLink extends EventTarget {
  constructor() {
    super();
    this.device = null;
    this.characteristic = null;
    this.state = 'idle'; // idle | choosing | connecting | connected | reconnecting | error
    this.error = '';
    this.wantConnected = false;
    this.retries = 0;
    this.onValue = this.onValue.bind(this);
    this.onDisconnect = this.onDisconnect.bind(this);
  }

  setState(state, error = '') {
    this.state = state;
    this.error = error;
    this.dispatchEvent(new CustomEvent('state', { detail: { state, error } }));
  }

  get name() {
    return this.device?.name || 'Pulssensor';
  }

  /** Muss direkt aus einem Tippen heraus aufgerufen werden (Browser-Regel). */
  async choose() {
    if (!bluetoothAvailable()) {
      this.setState('error', 'Dieser Browser kann kein Bluetooth. Auf dem iPhone: Bluefy verwenden.');
      return;
    }
    this.setState('choosing');
    try {
      this.device = await navigator.bluetooth.requestDevice({
        filters: [{ services: ['heart_rate'] }],
        optionalServices: ['battery_service'],
      });
    } catch (e) {
      this.setState('idle', e && e.name === 'NotFoundError' ? '' : String(e?.message || e));
      return;
    }
    this.device.addEventListener('gattserverdisconnected', this.onDisconnect);
    this.wantConnected = true;
    this.retries = 0;
    await this.connect();
  }

  async connect() {
    if (!this.device) return;
    this.setState(this.retries ? 'reconnecting' : 'connecting');
    try {
      const server = await this.device.gatt.connect();
      const service = await server.getPrimaryService('heart_rate');
      this.characteristic = await service.getCharacteristic('heart_rate_measurement');
      this.characteristic.addEventListener('characteristicvaluechanged', this.onValue);
      await this.characteristic.startNotifications();
      this.retries = 0;
      this.setState('connected');
    } catch (e) {
      this.scheduleRetry(String(e?.message || e));
    }
  }

  scheduleRetry(message) {
    if (!this.wantConnected) {
      this.setState('idle');
      return;
    }
    this.retries += 1;
    if (this.retries > 6) {
      this.setState('error', `Verbindung verloren: ${message}`);
      return;
    }
    this.setState('reconnecting', message);
    setTimeout(() => this.wantConnected && this.connect(), Math.min(30000, 1500 * 2 ** (this.retries - 1)));
  }

  onDisconnect() {
    if (this.characteristic) this.characteristic.removeEventListener('characteristicvaluechanged', this.onValue);
    this.characteristic = null;
    this.scheduleRetry('Sensor getrennt');
  }

  onValue(event) {
    const view = event.target.value;
    const bytes = new Uint8Array(view.buffer, view.byteOffset, view.byteLength);
    const m = parseHeartRate(bytes);
    if (!isPlausible(m)) return;
    this.dispatchEvent(new CustomEvent('measurement', { detail: { ...m, t: Date.now() } }));
  }

  disconnect() {
    this.wantConnected = false;
    try {
      if (this.characteristic) this.characteristic.removeEventListener('characteristicvaluechanged', this.onValue);
      if (this.device?.gatt?.connected) this.device.gatt.disconnect();
    } catch {
      // egal: Gerät ist schon weg
    }
    this.characteristic = null;
    this.setState('idle');
  }
}
