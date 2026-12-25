import { Injectable } from '@angular/core';
import { BehaviorSubject, Observable, of, tap } from 'rxjs';
import { ApiService } from './api.service';
import { readLocal, writeLocal } from './local-store';
import { environment } from '../../environments/environment';
export interface Address { id: string | number; type: string; address: string; phone: string; recipientName?: string; city?: string; postalCode?: string; countryCode?: string; }
export interface PaymentOption { id: string | number; type: string; cardNumber: string; expiry: string; }
export interface UserProfile { firstName: string; lastName: string; email: string; address: string; phoneNumber?: string; currentPassword?: string; newPassword?: string; confirmPassword?: string; addresses?: Address[]; paymentOptions?: PaymentOption[]; }
interface ApiProfile { email: string; displayName?: string; phoneNumber?: string; }
interface ApiAddress { id: string; recipientName: string; phoneNumber: string; addressLine1: string; city: string; postalCode: string; countryCode: string; }
interface ApiPayment { id: string; brand: string; last4: string; expiryMonth: number; expiryYear: number; }
@Injectable({ providedIn: 'root' })
export class ProfileService {
  private readonly profile = new BehaviorSubject<UserProfile>({ firstName: '', lastName: '', email: '', address: '', addresses: [], paymentOptions: [] });
  readonly profile$ = this.profile.asObservable();
  constructor(private api: ApiService) {
    if (environment.demoMode) this.profile.next(readLocal('demoProfile', this.profile.value));
    else this.refresh();
  }
  private saveDemo(changes: Partial<UserProfile>): void { const next = { ...this.profile.value, ...changes }; writeLocal('demoProfile', next); this.profile.next(next); }
  refresh(): void {
    if (environment.demoMode || !localStorage.getItem('accessToken')) return;
    this.api.get<ApiProfile>('/profile').subscribe({ next: p => this.profile.next({ ...this.profile.value, firstName: p.displayName || '', email: p.email, phoneNumber: p.phoneNumber }), error: e => console.error('Could not load profile', e) });
    this.api.get<ApiAddress[]>('/addresses').subscribe({ next: addresses => this.profile.next({ ...this.profile.value, addresses: addresses.map(a => ({ id: a.id, type: 'Address', address: a.addressLine1, phone: a.phoneNumber, recipientName: a.recipientName, city: a.city, postalCode: a.postalCode, countryCode: a.countryCode })) }), error: e => console.error('Could not load addresses', e) });
    this.api.get<ApiPayment[]>('/payment-methods').subscribe({ next: methods => this.profile.next({ ...this.profile.value, paymentOptions: methods.map(p => ({ id: p.id, type: p.brand, cardNumber: `•••• •••• •••• ${p.last4}`, expiry: `${String(p.expiryMonth).padStart(2, '0')}/${p.expiryYear}` })) }), error: e => console.error('Could not load payment methods', e) });
  }
  updateProfile(p: UserProfile): Observable<unknown> {
    if (environment.demoMode) { this.saveDemo(p); return of(null); }
    return this.api.put<ApiProfile>('/profile', { displayName: `${p.firstName} ${p.lastName}`.trim(), phoneNumber: p.phoneNumber || null })
      .pipe(tap(result => this.profile.next({ ...p, email: result.email })));
  }
  getProfile(): UserProfile { return this.profile.value; }
  addAddress(a: Address): void { if (environment.demoMode) { this.saveDemo({ addresses: [...(this.profile.value.addresses || []), a] }); return; } this.api.post<ApiAddress>('/addresses', { recipientName: a.recipientName || this.profile.value.firstName, phoneNumber: a.phone, addressLine1: a.address, city: a.city || '', postalCode: a.postalCode || '', countryCode: a.countryCode || 'EG' }).subscribe({ next: () => this.refresh(), error: e => console.error('Could not create address', e) }); }
  removeAddress(id: string | number): void { if (environment.demoMode) { this.saveDemo({ addresses: (this.profile.value.addresses || []).filter(x => x.id !== id) }); return; } this.api.delete<void>(`/addresses/${id}`).subscribe({ next: () => this.refresh(), error: e => console.error('Could not delete address', e) }); }
  updateAddress(a: Address): void { if (environment.demoMode) { this.saveDemo({ addresses: (this.profile.value.addresses || []).map(x => x.id === a.id ? { ...a } : x) }); return; } this.api.put(`/addresses/${a.id}`, { recipientName: a.recipientName || this.profile.value.firstName, phoneNumber: a.phone, addressLine1: a.address, city: a.city || '', postalCode: a.postalCode || '', countryCode: a.countryCode || 'EG' }).subscribe({ next: () => this.refresh(), error: e => console.error('Could not update address', e) }); }
  addPaymentOption(_payment: PaymentOption): void { console.error('Payment method requires a provider token from the payment gateway.'); }
  removePaymentOption(id: string | number): void { this.api.delete<void>(`/payment-methods/${id}`).subscribe({ error: e => console.error('Could not delete payment method', e) }); }
  updatePaymentOption(_payment: PaymentOption): void { console.error('Payment method changes require a provider token from the payment gateway.'); }
}
