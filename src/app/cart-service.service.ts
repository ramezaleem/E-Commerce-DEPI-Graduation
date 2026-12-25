import { Injectable } from '@angular/core';
import { BehaviorSubject } from 'rxjs';
import { ApiService } from './services/api.service';
import { productImage } from './services/product-images';
import { readLocal, writeLocal } from './services/local-store';
import { environment } from '../environments/environment';
import { Router } from '@angular/router';
import Swal from 'sweetalert2';

interface ApiCartItem { cartItemId: string; productId: string; productName: string; productSlug: string; currentUnitPrice: number; quantity: number; estimatedLineTotal: number; }
interface ApiCart { items: ApiCartItem[]; estimatedSubtotal: number; }
@Injectable({ providedIn: 'root' })
export class CartService {
  private readonly cartItems = new BehaviorSubject<any[]>([]);
  readonly cartItems$ = this.cartItems.asObservable();
  private readonly pending = new Set<string>();
  constructor(private api: ApiService, private router: Router) {
    if (environment.demoMode) this.cartItems.next(readLocal<any[]>('demoCart', []));
    else if (localStorage.getItem('accessToken')) this.refresh();
  }
  private map(cart: ApiCart): any[] { return cart.items.map(i => ({ id: i.cartItemId, quantity: i.quantity, item: { id: i.productId, name: i.productName, slug: i.productSlug, price: i.currentUnitPrice, image: productImage({ name: i.productName, slug: i.productSlug }), category: '' } })); }
  private saveDemo(rows: any[]): void { writeLocal('demoCart', rows); this.cartItems.next(rows); }
  private fail(message: string, error: unknown): void { console.error(message, error); Swal.fire('Cart', message, 'error'); }
  refresh(): void { if (environment.demoMode) return; this.api.get<ApiCart>('/cart').subscribe({ next: cart => this.cartItems.next(this.map(cart)), error: error => console.error('Could not load cart', error) }); }
  getCartItems(): any[] { return this.cartItems.value; }
  addToCart(product: any, quantity = 1): void {
    if (!Number.isInteger(quantity) || quantity < 1) { Swal.fire('Invalid quantity', 'Quantity must be a whole number, 1 or more.', 'warning'); return; }
    if (environment.demoMode) {
      const rows = this.cartItems.value;
      const exists = rows.some(x => x.item.id === product.id);
      this.saveDemo(exists
        ? rows.map(x => x.item.id === product.id ? { ...x, quantity: x.quantity + quantity } : x)
        : [...rows, { id: product.id, quantity, item: { ...product } }]);
      this.added(product);
      return;
    }
    if (!localStorage.getItem('accessToken')) { Swal.fire('Sign in required', 'Please sign in to add products to your cart.', 'info'); this.router.navigate(['/auth/login']); return; }
    if (this.pending.has(product.id)) return;
    this.pending.add(product.id);
    this.api.post<ApiCart>('/cart/items', { productId: product.id, quantity }).subscribe({
      next: cart => { this.pending.delete(product.id); this.cartItems.next(this.map(cart)); this.added(product); },
      error: error => { this.pending.delete(product.id); this.fail('Could not add this item to your cart.', error); }
    });
  }
  private added(product: any): void { Swal.fire({ toast: true, position: 'top-end', icon: 'success', title: `${product.name} added to cart`, timer: 1500, showConfirmButton: false }); }
  updateQuantity(productId: string, _category: string, quantity: number): void {
    const item = this.cartItems.value.find(x => x.item.id === productId);
    if (!item) return;
    if (environment.demoMode) { this.saveDemo(this.cartItems.value.map(x => x.item.id === productId ? { ...x, quantity } : x)); return; }
    this.api.put<ApiCart>(`/cart/items/${item.id}`, { quantity }).subscribe({ next: cart => this.cartItems.next(this.map(cart)), error: error => { this.fail('Could not update the quantity.', error); this.refresh(); } });
  }
  removeItem(productId: string, _category: string): void {
    const item = this.cartItems.value.find(x => x.item.id === productId);
    if (!item) return;
    if (environment.demoMode) { this.saveDemo(this.cartItems.value.filter(x => x.item.id !== productId)); return; }
    this.api.delete<void>(`/cart/items/${item.id}`).subscribe({ next: () => this.refresh(), error: error => this.fail('Could not remove the item.', error) });
  }
  clearCart(): void { if (environment.demoMode) { this.saveDemo([]); return; } this.api.delete<void>('/cart').subscribe({ next: () => this.cartItems.next([]), error: error => this.fail('Could not clear the cart.', error) }); }
  getTotalPrice(): number { return this.cartItems.value.reduce((sum, row) => sum + row.item.price * row.quantity, 0); }
  getCartCount(): number { return this.cartItems.value.reduce((count, row) => count + row.quantity, 0); }
}
