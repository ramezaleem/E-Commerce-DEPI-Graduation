import { Injectable } from '@angular/core';
import { BehaviorSubject } from 'rxjs';
import { ApiService } from './api.service';
import { productImage } from './product-images';
export interface OrderItem { id: string; name: string; price: number; image: string; quantity: number; }
export interface Order { id: string; date: string; items: OrderItem[]; total: number; status: string; }
interface OrderSummary { orderId: string; createdAtUtc: string; total: number; status: string; }
interface OrderPage { items: OrderSummary[]; }
interface OrderDetails extends OrderSummary { items: { productId: string; productName: string; unitPrice: number; quantity: number }[]; }
@Injectable({ providedIn: 'root' })
export class OrderService {
  private readonly orders = new BehaviorSubject<Order[]>([]);
  readonly orders$ = this.orders.asObservable();
  constructor(private api: ApiService) { this.refresh(); }
  refresh(): void {
    if (!localStorage.getItem('accessToken')) return;
    this.api.get<OrderPage>('/orders', { page: 1, pageSize: 100 }).subscribe({ next: page => {
      const summaries = page.items;
      if (!summaries.length) { this.orders.next([]); return; }
      Promise.all(summaries.map(s => new Promise<Order>(resolve => this.api.get<OrderDetails>(`/orders/${s.orderId}`).subscribe({
        next: d => resolve({ id: d.orderId, date: d.createdAtUtc, total: d.total, status: d.status, items: d.items.map(i => ({ id: i.productId, name: i.productName, price: i.unitPrice, quantity: i.quantity, image: productImage({ name: i.productName }) })) }),
        error: () => resolve({ id: s.orderId, date: s.createdAtUtc, total: s.total, status: s.status, items: [] })
      })))).then(result => this.orders.next(result));
    }, error: e => console.error('Could not load orders', e) });
  }
  getOrders(): Order[] { return this.orders.value; }
  cancelOrder(id: string): void { this.api.post(`/orders/${id}/cancel`, {}).subscribe({ next: () => this.refresh(), error: e => console.error('Could not cancel order', e) }); }
  returnOrder(_id: string): void { console.error('Select order items and a return reason to submit a return request.'); }
}
